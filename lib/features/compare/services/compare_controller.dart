import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/models/cover_editor_models.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../models/compare_models.dart';

final compareProvider = NotifierProvider<CompareController, CompareState>(
  CompareController.new,
);

/// Riverpod controller coordinating video picking, analysis, and visual comparison state.
class CompareController extends Notifier<CompareState> {
  StreamSubscription<CompareProgressEvent>? _analysisSub;
  int _jobSeq = 0;

  @override
  CompareState build() {
    ref.onDispose(() {
      _analysisSub?.cancel();
    });
    return const CompareState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  String _nextJobId() {
    _jobSeq++;
    return 'cmp_${_jobSeq}_${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<void> pickVideoSlot(int slot) async {
    if (state.isAnalyzing) return;
    try {
      final picked = await _engine.pickVideoFile();
      if (picked == null) return;

      final probed = await _engine.probeVideoForCompare(picked);
      if (slot == 1) {
        state = state.copyWith(
          video1: probed,
          clearReport: true,
          clearError: true,
          mobilePage: CompareMobilePage.setup,
        );
      } else {
        state = state.copyWith(
          video2: probed,
          clearReport: true,
          clearError: true,
          mobilePage: CompareMobilePage.setup,
        );
      }
    } catch (e) {
      state = state.copyWith(
        errorMessage: AppStrings.compareVideoReadError(slot, e),
      );
    }
  }

  Future<void> loadPair(PickedMediaFile file1, PickedMediaFile file2) async {
    if (state.isAnalyzing) return;
    try {
      final p1 = await _engine.probeVideoForCompare(file1);
      final p2 = await _engine.probeVideoForCompare(file2);
      state = state.copyWith(
        video1: p1,
        video2: p2,
        clearReport: true,
        clearError: true,
        mobilePage: CompareMobilePage.setup,
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: AppStrings.compareVideoReadError(1, e),
      );
    }
  }

  void setDepth(CompareDepth depth) {
    if (state.isAnalyzing) return;
    state = state.copyWith(depth: depth);
  }

  void setVisualMode(CompareVisualMode mode) {
    state = state.copyWith(visualMode: mode);
  }

  void setMobilePage(CompareMobilePage page) {
    state = state.copyWith(mobilePage: page);
  }

  void selectFrame(int index) {
    final frames = state.report?.frames;
    if (frames == null || frames.isEmpty) return;
    state = state.copyWith(
      selectedFrameIndex: index.clamp(0, frames.length - 1),
    );
  }

  void nextFrame() {
    final frames = state.report?.frames;
    if (frames == null || frames.isEmpty) return;
    final next = (state.selectedFrameIndex + 1).clamp(0, frames.length - 1);
    state = state.copyWith(selectedFrameIndex: next);
  }

  void prevFrame() {
    final frames = state.report?.frames;
    if (frames == null || frames.isEmpty) return;
    final prev = (state.selectedFrameIndex - 1).clamp(0, frames.length - 1);
    state = state.copyWith(selectedFrameIndex: prev);
  }

  void setWipePosition(double fraction) {
    state = state.copyWith(wipePosition: fraction.clamp(0.05, 0.95));
  }

  void toggleAB() {
    state = state.copyWith(showingVideoB: !state.showingVideoB);
  }

  void setShowingVideoB(bool showB) {
    if (state.showingVideoB != showB) {
      state = state.copyWith(showingVideoB: showB);
    }
  }

  void setZoomScale(double scale) {
    state = state.copyWith(zoomScale: scale.clamp(1.0, 8.0));
  }

  Future<void> startComparison() async {
    final v1 = state.video1;
    final v2 = state.video2;
    if (v1 == null || v2 == null || state.isAnalyzing) return;

    await cancelAnalysis();
    final jobId = _nextJobId();
    state = state.copyWith(
      isAnalyzing: true,
      analysisProgress: 0,
      stageLabel: AppStrings.compareStartingStage,
      activeJobId: jobId,
      clearError: true,
    );

    final stream = _engine.analyzeVideoComparison(
      jobId: jobId,
      video1: v1,
      video2: v2,
      sampleCount: state.depth.frameCount,
    );

    _analysisSub = stream.listen(
      (event) {
        if (state.activeJobId != jobId) return;
        if (!event.done) {
          state = state.copyWith(
            analysisProgress: event.progress,
            stageLabel: AppStrings.localizeCompareStage(event.stageLabel),
          );
          return;
        }
        _analysisSub = null;
        if (event.error != null) {
          final isCancelled = event.error!.contains('CANCELLED');
          state = state.copyWith(
            isAnalyzing: false,
            analysisProgress: 0,
            stageLabel: '',
            clearActiveJobId: true,
            errorMessage: isCancelled
                ? null
                : AppStrings.compareAnalysisFailed(event.error),
          );
          return;
        }
        state = state.copyWith(
          report: event.report,
          selectedFrameIndex: 0,
          zoomScale: 1.0,
          isAnalyzing: false,
          analysisProgress: 1.0,
          stageLabel: '',
          clearActiveJobId: true,
          mobilePage: CompareMobilePage.result,
        );
      },
      onError: (Object err) {
        if (state.activeJobId != jobId) return;
        _analysisSub = null;
        state = state.copyWith(
          isAnalyzing: false,
          analysisProgress: 0,
          stageLabel: '',
          clearActiveJobId: true,
          errorMessage: AppStrings.compareAnalysisFailed(err),
        );
      },
    );
  }

  Future<void> cancelAnalysis() async {
    final jobId = state.activeJobId;
    if (state.isAnalyzing && jobId != null) {
      await _engine.cancelJob(jobId);
    }
    final sub = _analysisSub;
    _analysisSub = null;
    unawaited(sub?.cancel());
    if (state.isAnalyzing) {
      state = state.copyWith(
        isAnalyzing: false,
        analysisProgress: 0,
        stageLabel: '',
        clearActiveJobId: true,
      );
    }
  }
}
