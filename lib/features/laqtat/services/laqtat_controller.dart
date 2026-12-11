import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/models/cover_editor_models.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../models/laqtat_models.dart';

final laqtatProvider = NotifierProvider<LaqtatController, LaqtatState>(
  LaqtatController.new,
);

/// Riverpod controller managing Laqtat frame extraction, regeneration, and sheet export.
class LaqtatController extends Notifier<LaqtatState> {
  StreamSubscription<LaqtatExtractProgressEvent>? _extractSub;
  int _jobSeq = 0;

  @override
  LaqtatState build() {
    ref.onDispose(() {
      _extractSub?.cancel();
    });
    return const LaqtatState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  String _nextJobId() {
    _jobSeq++;
    return 'laqtat_${_jobSeq}_${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<void> pickVideo() async {
    if (state.isExporting) return;
    await cancelExtraction();

    try {
      final picked = await _engine.pickVideoFile();
      if (picked == null) return;

      state = state.copyWith(
        sourceFile: picked,
        clearProject: true,
        regenerateSeed: 0,
        clearError: true,
        clearStatus: true,
      );
      await _startExtraction(picked);
    } catch (e) {
      state = state.copyWith(
        isExtracting: false,
        errorMessage: AppStrings.laqtatPickError(e),
      );
    }
  }

  Future<void> setFrameCount(LaqtatFrameCount count) async {
    if (state.frameCount == count || state.isExporting) return;
    state = state.copyWith(frameCount: count, clearStatus: true);
    final video = state.sourceFile;
    if (video != null) {
      await _startExtraction(video);
    }
  }

  Future<void> setQuality(LaqtatQuality quality) async {
    if (state.quality == quality || state.isExporting) return;
    state = state.copyWith(quality: quality, clearStatus: true);
    final video = state.sourceFile;
    if (video != null) {
      await _startExtraction(video);
    }
  }

  Future<void> regenerate() async {
    final video = state.sourceFile;
    if (video == null || state.isExporting) return;
    state = state.copyWith(
      regenerateSeed: state.regenerateSeed + 1,
      clearStatus: true,
    );
    await _startExtraction(video);
  }

  Future<void> clearProject() async {
    await cancelExtraction();
    state = LaqtatState(
      frameCount: state.frameCount,
      quality: state.quality,
    );
  }

  Future<void> cancelExtraction() async {
    final jobId = state.activeJobId;
    if (state.isExtracting && jobId != null) {
      await _engine.cancelJob(jobId);
    }
    final sub = _extractSub;
    _extractSub = null;
    unawaited(sub?.cancel());
    if (state.isExtracting) {
      state = state.copyWith(
        isExtracting: false,
        extractProgress: 0,
        clearActiveJobId: true,
      );
    }
  }

  Future<void> _startExtraction(PickedMediaFile video) async {
    await cancelExtraction();

    final jobId = _nextJobId();
    state = state.copyWith(
      isExtracting: true,
      extractProgress: 0,
      activeJobId: jobId,
      clearError: true,
      clearStatus: true,
    );

    final stream = _engine.extractLaqtatFrames(
      jobId: jobId,
      video: video,
      count: state.frameCount.count,
      highQuality: state.quality == LaqtatQuality.high,
      seed: state.regenerateSeed,
    );

    _extractSub = stream.listen(
      (event) {
        if (state.activeJobId != jobId) return;
        if (!event.done) {
          state = state.copyWith(extractProgress: event.progress);
          return;
        }
        _extractSub = null;
        if (event.error != null) {
          final isCancelled = event.error!.contains('CANCELLED');
          state = state.copyWith(
            isExtracting: false,
            extractProgress: 0,
            clearActiveJobId: true,
            errorMessage: isCancelled
                ? null
                : AppStrings.laqtatExtractError(event.error),
            statusMessage:
                isCancelled ? AppStrings.laqtatExtractCancelled : null,
          );
          return;
        }
        state = state.copyWith(
          project: event.result,
          isExtracting: false,
          extractProgress: 1.0,
          clearActiveJobId: true,
        );
      },
      onError: (Object err) {
        if (state.activeJobId != jobId) return;
        state = state.copyWith(
          isExtracting: false,
          extractProgress: 0,
          clearActiveJobId: true,
          errorMessage: AppStrings.laqtatExtractError(err),
        );
      },
    );
  }

  Future<void> exportSheet({required bool isPng}) async {
    final project = state.project;
    if (project == null ||
        project.frames.isEmpty ||
        state.isExtracting ||
        state.isExporting) {
      return;
    }

    state = state.copyWith(
      isExporting: true,
      clearError: true,
      clearStatus: true,
    );

    try {
      final bytes = await _engine.exportLaqtatSheet(
        frames: project.frames,
        isPng: isPng,
      );
      final dotIdx = project.fileName.lastIndexOf('.');
      final stem =
          dotIdx > 0 ? project.fileName.substring(0, dotIdx) : project.fileName;
      final ext = isPng ? 'png' : 'jpg';
      final saved = await _engine.saveExportedBytes(
        suggestedFileName: '${stem}_laqtat_${project.frames.length}.$ext',
        bytes: bytes,
      );
      state = state.copyWith(
        isExporting: false,
        statusMessage: saved ? AppStrings.laqtatExportedStatus(ext) : null,
      );
    } catch (e) {
      state = state.copyWith(
        isExporting: false,
        errorMessage: AppStrings.laqtatExportError(e),
      );
    }
  }
}
