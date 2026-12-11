import 'dart:typed_data';

import '../../../core/l10n/app_strings.dart';
import '../../cover_editor/models/cover_editor_models.dart';

enum LaqtatFrameCount {
  four(4),
  eight(8),
  sixteen(16);

  const LaqtatFrameCount(this.count);
  final int count;
}

enum LaqtatQuality {
  standard,
  high;

  String get label => switch (this) {
        LaqtatQuality.standard => AppStrings.laqtatQualityStandard,
        LaqtatQuality.high => AppStrings.laqtatQualityHigh,
      };
}

class LaqtatFrameTile {
  const LaqtatFrameTile({
    required this.timestampMs,
    required this.timestampLabel,
    required this.jpegBytes,
    required this.width,
    required this.height,
  });

  final int timestampMs;
  final String timestampLabel;
  final Uint8List jpegBytes;
  final int width;
  final int height;
}

class LaqtatProjectResult {
  const LaqtatProjectResult({
    required this.fileName,
    this.filePath,
    this.fileBytes,
    required this.durationMs,
    required this.videoWidth,
    required this.videoHeight,
    required this.frames,
  });

  final String fileName;
  final String? filePath;
  final Uint8List? fileBytes;
  final int durationMs;
  final int videoWidth;
  final int videoHeight;
  final List<LaqtatFrameTile> frames;
}

class LaqtatExtractProgressEvent {
  const LaqtatExtractProgressEvent({
    required this.progress,
    required this.done,
    this.result,
    this.error,
  });

  final double progress;
  final bool done;
  final LaqtatProjectResult? result;
  final String? error;
}

class LaqtatState {
  const LaqtatState({
    this.sourceFile,
    this.project,
    this.frameCount = LaqtatFrameCount.sixteen,
    this.quality = LaqtatQuality.standard,
    this.regenerateSeed = 0,
    this.isExtracting = false,
    this.extractProgress = 0,
    this.isExporting = false,
    this.activeJobId,
    this.errorMessage,
    this.statusMessage,
  });

  final PickedMediaFile? sourceFile;
  final LaqtatProjectResult? project;
  final LaqtatFrameCount frameCount;
  final LaqtatQuality quality;
  final int regenerateSeed;
  final bool isExtracting;
  final double extractProgress;
  final bool isExporting;
  final String? activeJobId;
  final String? errorMessage;
  final String? statusMessage;

  bool get hasProject => sourceFile != null;

  LaqtatState copyWith({
    PickedMediaFile? sourceFile,
    bool clearSourceFile = false,
    LaqtatProjectResult? project,
    bool clearProject = false,
    LaqtatFrameCount? frameCount,
    LaqtatQuality? quality,
    int? regenerateSeed,
    bool? isExtracting,
    double? extractProgress,
    bool? isExporting,
    String? activeJobId,
    bool clearActiveJobId = false,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
  }) {
    return LaqtatState(
      sourceFile: clearSourceFile ? null : (sourceFile ?? this.sourceFile),
      project: clearProject ? null : (project ?? this.project),
      frameCount: frameCount ?? this.frameCount,
      quality: quality ?? this.quality,
      regenerateSeed: regenerateSeed ?? this.regenerateSeed,
      isExtracting: isExtracting ?? this.isExtracting,
      extractProgress: extractProgress ?? this.extractProgress,
      isExporting: isExporting ?? this.isExporting,
      activeJobId:
          clearActiveJobId ? null : (activeJobId ?? this.activeJobId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }
}

/// Formats millisecond offsets as `MM:SS.t` (matching Laqtat mockups).
String formatLaqtatTimestamp(int ms) {
  final tenthsTotal = (ms / 100.0).round().clamp(0, 3599999);
  final totalSeconds = tenthsTotal ~/ 10;
  final tenth = tenthsTotal % 10;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss.$tenth';
  }
  return '$mm:$ss.$tenth';
}

/// Formats total duration as `MM:SS` or `H:MM:SS`.
String formatMediaDuration(int ms) {
  final totalSeconds = (ms / 1000).floor().clamp(0, 360000);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss';
  }
  return '$mm:$ss';
}
