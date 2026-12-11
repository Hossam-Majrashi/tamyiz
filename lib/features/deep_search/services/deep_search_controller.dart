import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../models/deep_search_models.dart';

final deepSearchProvider =
    NotifierProvider<DeepSearchController, DeepSearchState>(
  DeepSearchController.new,
);

/// Riverpod controller managing folder picking, normalized recursive search, and opening locations.
class DeepSearchController extends Notifier<DeepSearchState> {
  StreamSubscription<DeepSearchProgressEvent>? _searchSub;
  Timer? _debounce;
  int _jobSeq = 0;

  @override
  DeepSearchState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _searchSub?.cancel();
    });
    return const DeepSearchState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  String _nextJobId() {
    _jobSeq++;
    return 'ds_${_jobSeq}_${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<void> pickFolder() async {
    await cancelSearch();
    try {
      final picked = await _engine.pickSearchFolder();
      if (picked == null) return;
      state = state.copyWith(
        folder: picked,
        hits: const [],
        scannedFiles: 0,
        scannedDirs: 0,
        truncated: false,
        hasSearched: false,
        clearError: true,
        clearStatus: true,
      );
      if (state.query.trim().isNotEmpty) {
        await startSearch();
      }
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.deepSearchPickError(e));
    }
  }

  void setQuery(String value) {
    state = state.copyWith(query: value, clearError: true, clearStatus: true);
    _debounce?.cancel();
    if (state.folder == null) return;
    if (value.trim().isEmpty) {
      unawaited(cancelSearch());
      state = state.copyWith(
        hits: const [],
        hasSearched: false,
        scannedFiles: 0,
        scannedDirs: 0,
        truncated: false,
      );
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(startSearch());
    });
  }

  void setFilter(DeepSearchFilter filter) {
    state = state.copyWith(filter: filter);
  }

  Future<void> startSearch() async {
    _debounce?.cancel();
    final folder = state.folder;
    final trimmed = state.query.trim();
    if (folder == null || trimmed.isEmpty) {
      return;
    }

    await cancelSearch();
    final jobId = _nextJobId();
    state = state.copyWith(
      isSearching: true,
      hasSearched: true,
      hits: const [],
      scannedFiles: 0,
      scannedDirs: 0,
      truncated: false,
      activeJobId: jobId,
      clearError: true,
      clearStatus: true,
    );

    final stream = _engine.deepSearchDirectory(
      jobId: jobId,
      rootDir: folder.path,
      query: trimmed,
    );

    _searchSub = stream.listen(
      (event) {
        if (state.activeJobId != jobId) return;
        if (!event.done) {
          state = state.copyWith(
            scannedFiles: event.scannedFiles,
            scannedDirs: event.scannedDirs,
            hits: event.hits,
            truncated: event.truncated,
          );
          return;
        }
        _searchSub = null;
        if (event.error != null) {
          final isCancelled = event.error!.contains('CANCELLED');
          state = state.copyWith(
            isSearching: false,
            clearActiveJobId: true,
            errorMessage: isCancelled ? null : AppStrings.deepSearchFailed(event.error),
            statusMessage: isCancelled ? AppStrings.deepSearchCancelled : null,
          );
          return;
        }
        state = state.copyWith(
          scannedFiles: event.scannedFiles,
          scannedDirs: event.scannedDirs,
          hits: event.hits,
          truncated: event.truncated,
          isSearching: false,
          clearActiveJobId: true,
        );
      },
      onError: (Object err) {
        if (state.activeJobId != jobId) return;
        _searchSub = null;
        state = state.copyWith(
          isSearching: false,
          clearActiveJobId: true,
          errorMessage: AppStrings.deepSearchFailed(err),
        );
      },
    );
  }

  Future<void> cancelSearch() async {
    _debounce?.cancel();
    final jobId = state.activeJobId;
    if (state.isSearching && jobId != null) {
      await _engine.cancelJob(jobId);
    }
    final sub = _searchSub;
    _searchSub = null;
    unawaited(sub?.cancel());
    if (state.isSearching) {
      state = state.copyWith(
        isSearching: false,
        clearActiveJobId: true,
      );
    }
  }

  Future<void> openLocation(DeepSearchHit hit) async {
    final isDir = hit.kind == DeepSearchMatchKind.folder;
    final targetFolder = isDir ? hit.fullPath : hit.parentDir;
    try {
      final opened = await _engine.openFolderLocation(
        targetPath: hit.fullPath,
        parentDir: hit.parentDir,
        isDirectory: isDir,
      );
      if (opened) {
        state = state.copyWith(
          statusMessage: AppStrings.deepSearchOpenedFolder(targetFolder),
          clearError: true,
        );
        return;
      }
      await Clipboard.setData(ClipboardData(text: targetFolder));
      state = state.copyWith(
        statusMessage: AppStrings.copiedToClipboard(targetFolder),
        clearError: true,
      );
    } catch (e) {
      await Clipboard.setData(ClipboardData(text: targetFolder));
      state = state.copyWith(
        statusMessage: AppStrings.deepSearchOpenFolderError(targetFolder, e),
      );
    }
  }
}
