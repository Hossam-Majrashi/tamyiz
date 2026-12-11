import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/l10n/app_strings.dart';
import '../../cover_editor/models/cover_editor_models.dart';

enum CompareDepth {
  fast12(12),
  accurate30(30);

  const CompareDepth(this.frameCount);
  final int frameCount;

  String get label => switch (this) {
        CompareDepth.fast12 => AppStrings.compareDepthFast,
        CompareDepth.accurate30 => AppStrings.compareDepthAccurate,
      };
}

enum CompareVisualMode {
  sideBySide,
  wipeSlider,
  abToggle,
  diffHeatmap;

  String get desktopLabel => switch (this) {
        CompareVisualMode.sideBySide => AppStrings.compareModeSideBySide,
        CompareVisualMode.wipeSlider => AppStrings.compareModeWipeSlider,
        CompareVisualMode.abToggle => AppStrings.compareModeAbDesktop,
        CompareVisualMode.diffHeatmap => AppStrings.compareModeHeatmapDesktop,
      };

  String get mobileLabel => switch (this) {
        CompareVisualMode.sideBySide => AppStrings.compareModeSideBySide,
        CompareVisualMode.wipeSlider => AppStrings.compareModeWipeSlider,
        CompareVisualMode.abToggle => AppStrings.compareModeAbMobile,
        CompareVisualMode.diffHeatmap => AppStrings.compareModeHeatmapMobile,
      };
}

enum CompareMobilePage {
  setup,
  result,
  visual,
}

class CompareVideoSlot {
  const CompareVideoSlot({
    required this.file,
    required this.codecName,
    required this.width,
    required this.height,
    required this.fps,
    required this.bitrateKbps,
    required this.durationMs,
    required this.fileSizeBytes,
  });

  final PickedMediaFile file;
  final String codecName;
  final int width;
  final int height;
  final double fps;
  final int bitrateKbps;
  final int durationMs;
  final int fileSizeBytes;

  String get summaryLine {
    final fpsStr = fps > 0 ? '${fps.round()}fps' : '—';
    final durStr = _formatCompareDuration(durationMs);
    final sizeMb = fileSizeBytes > 0
        ? ' · ${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '';
    return '$width×$height · $codecName · $fpsStr · $durStr$sizeMb';
  }
}

class CompareFrameItem {
  const CompareFrameItem({
    required this.timestampMs,
    required this.timestampLabel,
    required this.frame1Bytes,
    required this.frame2Bytes,
    required this.heatmapBytes,
    required this.sharpness1,
    required this.sharpness2,
    required this.blockiness1,
    required this.blockiness2,
    required this.winner,
  });

  final int timestampMs;
  final String timestampLabel;
  final Uint8List frame1Bytes;
  final Uint8List frame2Bytes;
  final Uint8List heatmapBytes;
  final double sharpness1;
  final double sharpness2;
  final double blockiness1;
  final double blockiness2;
  final int winner;
}

class CompareReport {
  const CompareReport({
    required this.video1Codec,
    required this.video1Width,
    required this.video1Height,
    required this.video1Fps,
    required this.video1BitrateKbps,
    required this.video2Codec,
    required this.video2Width,
    required this.video2Height,
    required this.video2Fps,
    required this.video2BitrateKbps,
    required this.winner,
    required this.confidenceLabel,
    required this.winCountVideo1,
    required this.winCountVideo2,
    required this.totalFrames,
    required this.reasons,
    required this.sharpness1,
    required this.sharpness2,
    required this.blockiness1,
    required this.blockiness2,
    required this.effectiveHeight1,
    required this.effectiveHeight2,
    required this.upscaled1,
    required this.upscaled2,
    required this.frames,
  });

  final String video1Codec;
  final int video1Width;
  final int video1Height;
  final double video1Fps;
  final int video1BitrateKbps;

  final String video2Codec;
  final int video2Width;
  final int video2Height;
  final double video2Fps;
  final int video2BitrateKbps;

  /// 1 = video 1 better, 2 = video 2 better, 0 = tie
  final int winner;
  final String confidenceLabel;
  final int winCountVideo1;
  final int winCountVideo2;
  final int totalFrames;
  final List<String> reasons;

  final double sharpness1;
  final double sharpness2;
  final double blockiness1;
  final double blockiness2;
  final int effectiveHeight1;
  final int effectiveHeight2;
  final bool upscaled1;
  final bool upscaled2;

  final List<CompareFrameItem> frames;

  String get verdictTitle => AppStrings.compareVerdictTitle(winner);

  String get confidenceSummary => AppStrings.compareConfidenceText(
        winner: winner,
        arabicFallback: confidenceLabel,
        winCountVideo1: winCountVideo1,
        winCountVideo2: winCountVideo2,
        totalFrames: totalFrames,
      );

  List<String> get localizedReasons {
    if (!AppStrings.isEnglish) {
      return reasons;
    }

    final list = <String>[];
    if (upscaled1 && !upscaled2) {
      list.add(
        'True ${effectiveHeight2}p resolution; Video 1 is upscaled from ~${effectiveHeight1}p',
      );
    } else if (upscaled2 && !upscaled1) {
      list.add(
        'True ${effectiveHeight1}p resolution; Video 2 is upscaled from ~${effectiveHeight2}p',
      );
    } else if ((effectiveHeight1 - effectiveHeight2).abs() > 20) {
      final higherSlot = effectiveHeight2 > effectiveHeight1 ? 2 : 1;
      final hi = math.max(effectiveHeight1, effectiveHeight2);
      final lo = math.min(effectiveHeight1, effectiveHeight2);
      list.add('Video $higherSlot has higher effective resolution (${hi}p vs ${lo}p)');
    } else {
      final suffix = (upscaled1 && upscaled2)
          ? ' (both upscaled)'
          : ' (native resolution)';
      list.add('Effective resolution matches at ${effectiveHeight1}p$suffix');
    }

    if (sharpness1 > 0 && sharpness2 > 0) {
      if (sharpness2 > sharpness1) {
        final pct = (((sharp2Diff(sharpness1, sharpness2)) / sharpness1) * 100)
            .round();
        list.add(
          pct < 5
              ? 'Video 2 sharpness (${sharpness2.round()}) is slightly above Video 1 (${sharpness1.round()})'
              : 'Sharpness is $pct% higher (${sharpness2.round()} vs ${sharpness1.round()})',
        );
      } else {
        final pct = (((sharp2Diff(sharpness2, sharpness1)) / sharpness2) * 100)
            .round();
        list.add(
          pct < 5
              ? 'Video 1 sharpness (${sharpness1.round()}) is slightly above Video 2 (${sharpness2.round()})'
              : 'Sharpness is $pct% higher (${sharpness1.round()} vs ${sharpness2.round()})',
        );
      }
    } else {
      list.add('Sharpness is closely matched across sampled frames');
    }

    if ((blockiness1 - blockiness2).abs() > 0.03) {
      if (blockiness2 < blockiness1) {
        list.add(
          'Lower compression blocking in Video 2 (${blockiness2.toStringAsFixed(2)} vs ${blockiness1.toStringAsFixed(2)})',
        );
      } else {
        list.add(
          'Lower compression blocking in Video 1 (${blockiness1.toStringAsFixed(2)} vs ${blockiness2.toStringAsFixed(2)})',
        );
      }
    } else {
      list.add(
        'Bitrate ${(video1BitrateKbps / 1000).toStringAsFixed(1)} Mbps vs ${(video2BitrateKbps / 1000).toStringAsFixed(1)} Mbps',
      );
    }

    return list.take(3).toList(growable: false);
  }

  static double sharp2Diff(double lo, double hi) => hi - lo;

  String get effectiveRes1Label =>
      upscaled1 ? '~${effectiveHeight1}p' : '${effectiveHeight1}p';

  String get effectiveRes2Label =>
      upscaled2 ? '~${effectiveHeight2}p' : '${effectiveHeight2}p';
}

class CompareProgressEvent {
  const CompareProgressEvent({
    required this.progress,
    required this.stageLabel,
    required this.done,
    this.report,
    this.error,
  });

  final double progress;
  final String stageLabel;
  final bool done;
  final CompareReport? report;
  final String? error;
}

class CompareState {
  const CompareState({
    this.video1,
    this.video2,
    this.depth = CompareDepth.fast12,
    this.visualMode = CompareVisualMode.wipeSlider,
    this.mobilePage = CompareMobilePage.setup,
    this.report,
    this.selectedFrameIndex = 0,
    this.wipePosition = 0.5,
    this.showingVideoB = false,
    this.zoomScale = 1.0,
    this.isAnalyzing = false,
    this.analysisProgress = 0.0,
    this.stageLabel = '',
    this.activeJobId,
    this.errorMessage,
  });

  final CompareVideoSlot? video1;
  final CompareVideoSlot? video2;
  final CompareDepth depth;
  final CompareVisualMode visualMode;
  final CompareMobilePage mobilePage;
  final CompareReport? report;
  final int selectedFrameIndex;
  final double wipePosition;
  final bool showingVideoB;
  final double zoomScale;
  final bool isAnalyzing;
  final double analysisProgress;
  final String stageLabel;
  final String? activeJobId;
  final String? errorMessage;

  bool get canStart => video1 != null && video2 != null && !isAnalyzing;

  CompareFrameItem? get currentFrame {
    final frames = report?.frames;
    if (frames == null || frames.isEmpty) return null;
    final idx = selectedFrameIndex.clamp(0, frames.length - 1);
    return frames[idx];
  }

  CompareState copyWith({
    CompareVideoSlot? video1,
    bool clearVideo1 = false,
    CompareVideoSlot? video2,
    bool clearVideo2 = false,
    CompareDepth? depth,
    CompareVisualMode? visualMode,
    CompareMobilePage? mobilePage,
    CompareReport? report,
    bool clearReport = false,
    int? selectedFrameIndex,
    double? wipePosition,
    bool? showingVideoB,
    double? zoomScale,
    bool? isAnalyzing,
    double? analysisProgress,
    String? stageLabel,
    String? activeJobId,
    bool clearActiveJobId = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CompareState(
      video1: clearVideo1 ? null : (video1 ?? this.video1),
      video2: clearVideo2 ? null : (video2 ?? this.video2),
      depth: depth ?? this.depth,
      visualMode: visualMode ?? this.visualMode,
      mobilePage: mobilePage ?? this.mobilePage,
      report: clearReport ? null : (report ?? this.report),
      selectedFrameIndex: selectedFrameIndex ?? this.selectedFrameIndex,
      wipePosition: wipePosition ?? this.wipePosition,
      showingVideoB: showingVideoB ?? this.showingVideoB,
      zoomScale: zoomScale ?? this.zoomScale,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
      analysisProgress: analysisProgress ?? this.analysisProgress,
      stageLabel: stageLabel ?? this.stageLabel,
      activeJobId:
          clearActiveJobId ? null : (activeJobId ?? this.activeJobId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

String formatCompareTimestamp(int ms) => _formatCompareDuration(ms);

String _formatCompareDuration(int ms) {
  final totalSeconds = (ms / 1000).floor().clamp(0, 360000);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final mm = minutes.toString().padLeft(2, '0');
    return '$hours:$mm:$ss';
  }
  return '$minutes:$ss';
}
