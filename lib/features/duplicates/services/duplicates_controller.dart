import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../models/duplicates_models.dart';

final duplicatesProvider =
    NotifierProvider<DuplicatesController, DuplicatesState>(
  DuplicatesController.new,
);

/// Riverpod controller coordinating SHA-256 duplicate scanning, filtering, and safe deletion.
class DuplicatesController extends Notifier<DuplicatesState> {
  StreamSubscription<DuplicateScanProgressEvent>? _scanSub;
  int _jobSeq = 0;

  @override
  DuplicatesState build() {
    ref.onDispose(() {
      _scanSub?.cancel();
    });
    return const DuplicatesState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  String _nextJobId() {
    _jobSeq++;
    return 'dup_${_jobSeq}_${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<void> pickFolderAndScan() async {
    await cancelScan();
    try {
      final picked = await _engine.pickSearchFolder();
      if (picked == null) return;
      state = state.copyWith(
        folder: picked,
        groups: const [],
        scannedFiles: 0,
        candidateFiles: 0,
        hashedFiles: 0,
        totalDuplicateFiles: 0,
        totalWastedBytes: 0,
        hasScanned: false,
        clearError: true,
        clearStatus: true,
      );
      await rescan();
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.deepSearchPickError(e));
    }
  }

  void setFilter(DuplicateFilter filter) {
    state = state.copyWith(filter: filter);
  }

  Future<void> rescan() async {
    final folder = state.folder;
    if (folder == null) return;

    await cancelScan();
    final jobId = _nextJobId();
    state = state.copyWith(
      isScanning: true,
      hasScanned: true,
      groups: const [],
      scannedFiles: 0,
      candidateFiles: 0,
      hashedFiles: 0,
      totalDuplicateFiles: 0,
      totalWastedBytes: 0,
      activeJobId: jobId,
      clearError: true,
      clearStatus: true,
    );

    final stream = _engine.scanDuplicatesDirectory(
      jobId: jobId,
      rootDir: folder.path,
    );

    _scanSub = stream.listen(
      (event) {
        if (state.activeJobId != jobId) return;
        if (!event.done) {
          state = state.copyWith(
            scannedFiles: event.scannedFiles,
            candidateFiles: event.candidateFiles,
            hashedFiles: event.hashedFiles,
            groups: event.groups,
            totalDuplicateFiles: event.totalDuplicateFiles,
            totalWastedBytes: event.totalWastedBytes,
          );
          return;
        }
        _scanSub = null;
        if (event.error != null) {
          final isCancelled = event.error!.contains('CANCELLED');
          state = state.copyWith(
            isScanning: false,
            clearActiveJobId: true,
            errorMessage: isCancelled ? null : AppStrings.duplicatesScanFailed(event.error),
            statusMessage: isCancelled ? AppStrings.duplicatesCancelled : null,
          );
          return;
        }
        state = state.copyWith(
          scannedFiles: event.scannedFiles,
          candidateFiles: event.candidateFiles,
          hashedFiles: event.hashedFiles,
          groups: event.groups,
          totalDuplicateFiles: event.totalDuplicateFiles,
          totalWastedBytes: event.totalWastedBytes,
          isScanning: false,
          clearActiveJobId: true,
        );
      },
      onError: (Object err) {
        if (state.activeJobId != jobId) return;
        _scanSub = null;
        state = state.copyWith(
          isScanning: false,
          clearActiveJobId: true,
          errorMessage: AppStrings.duplicatesScanFailed(err),
        );
      },
    );
  }

  Future<void> cancelScan() async {
    final jobId = state.activeJobId;
    if (state.isScanning && jobId != null) {
      await _engine.cancelJob(jobId);
    }
    final sub = _scanSub;
    _scanSub = null;
    unawaited(sub?.cancel());
    if (state.isScanning) {
      state = state.copyWith(
        isScanning: false,
        clearActiveJobId: true,
      );
    }
  }

  Future<void> openFileLocation(DuplicateFileEntry file) async {
    try {
      final opened = await _engine.openFolderLocation(
        targetPath: file.fullPath,
        parentDir: file.parentDir,
        isDirectory: false,
      );
      if (opened) {
        state = state.copyWith(
          statusMessage: AppStrings.deepSearchOpenedFolder(file.parentDir),
          clearError: true,
        );
        return;
      }
      await Clipboard.setData(ClipboardData(text: file.parentDir));
      state = state.copyWith(
        statusMessage: AppStrings.copiedToClipboard(file.parentDir),
        clearError: true,
      );
    } catch (e) {
      await Clipboard.setData(ClipboardData(text: file.parentDir));
      state = state.copyWith(
        statusMessage: AppStrings.deepSearchOpenFolderError(file.parentDir, e),
      );
    }
  }

  Future<void> deleteDuplicateEntry(
    DuplicateGroup group,
    DuplicateFileEntry file,
  ) async {
    try {
      await _engine.deleteDuplicateFile(file.fullPath);
      final updatedGroups = <DuplicateGroup>[];
      for (final g in state.groups) {
        if (g.sha256Prefix != group.sha256Prefix || g.sizeBytes != group.sizeBytes) {
          updatedGroups.add(g);
          continue;
        }
        final remaining = g.files
            .where((f) => f.fullPath != file.fullPath)
            .toList(growable: false);
        if (remaining.length >= 2) {
          updatedGroups.add(
            DuplicateGroup(
              category: g.category,
              sizeBytes: g.sizeBytes,
              wastedBytes: (remaining.length - 1) * g.sizeBytes,
              sha256Prefix: g.sha256Prefix,
              files: remaining,
            ),
          );
        }
      }

      state = state.copyWith(
        groups: updatedGroups,
        totalDuplicateFiles: updatedGroups.fold<int>(
          0,
          (sum, g) => sum + g.files.length - 1,
        ),
        totalWastedBytes: updatedGroups.fold<int>(
          0,
          (sum, g) => sum + g.wastedBytes,
        ),
        statusMessage: AppStrings.duplicatesDeletedStatus,
        clearError: true,
      );
    } on UnsupportedError {
      state = state.copyWith(
        errorMessage: AppStrings.duplicatesWebDeleteUnsupported,
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: AppStrings.duplicatesDeleteError(e),
      );
    }
  }
}
