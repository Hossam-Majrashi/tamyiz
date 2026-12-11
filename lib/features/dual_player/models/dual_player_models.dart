import 'dart:typed_data';

import '../../cover_editor/models/cover_editor_models.dart';

class DualFrameSample {
  const DualFrameSample({
    required this.rgbaBytes,
    required this.width,
    required this.height,
    required this.ptsMs,
    required this.eof,
  });

  final Uint8List rgbaBytes;
  final int width;
  final int height;
  final int ptsMs;
  final bool eof;
}

class DualPlayerSessionInfo {
  const DualPlayerSessionInfo({
    required this.duration1Ms,
    required this.duration2Ms,
    required this.maxDurationMs,
    required this.srcWidth1,
    required this.srcHeight1,
    required this.fps1,
    required this.srcWidth2,
    required this.srcHeight2,
    required this.fps2,
    required this.initialFrame1,
    required this.initialFrame2,
  });

  final int duration1Ms;
  final int duration2Ms;
  final int maxDurationMs;
  final int srcWidth1;
  final int srcHeight1;
  final double fps1;
  final int srcWidth2;
  final int srcHeight2;
  final double fps2;
  final DualFrameSample initialFrame1;
  final DualFrameSample initialFrame2;
}

class DualFramePairResult {
  const DualFramePairResult({
    required this.frame1,
    required this.frame2,
  });

  final DualFrameSample frame1;
  final DualFrameSample frame2;
}

class DualPlayerState {
  const DualPlayerState({
    this.video1,
    this.video2,
    this.sessionId,
    this.sessionInfo,
    this.frame1,
    this.frame2,
    this.positionMs = 0,
    this.isPlaying = false,
    this.isOpening = false,
    this.playbackSpeed = 1.0,
    this.errorMessage,
  });

  final PickedMediaFile? video1;
  final PickedMediaFile? video2;
  final String? sessionId;
  final DualPlayerSessionInfo? sessionInfo;
  final DualFrameSample? frame1;
  final DualFrameSample? frame2;
  final int positionMs;
  final bool isPlaying;
  final bool isOpening;
  final double playbackSpeed;
  final String? errorMessage;

  bool get isReady => sessionId != null && sessionInfo != null;
  int get maxDurationMs => sessionInfo?.maxDurationMs ?? 0;

  DualPlayerState copyWith({
    PickedMediaFile? video1,
    bool clearVideo1 = false,
    PickedMediaFile? video2,
    bool clearVideo2 = false,
    String? sessionId,
    bool clearSession = false,
    DualPlayerSessionInfo? sessionInfo,
    DualFrameSample? frame1,
    DualFrameSample? frame2,
    int? positionMs,
    bool? isPlaying,
    bool? isOpening,
    double? playbackSpeed,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DualPlayerState(
      video1: clearVideo1 ? null : (video1 ?? this.video1),
      video2: clearVideo2 ? null : (video2 ?? this.video2),
      sessionId: clearSession ? null : (sessionId ?? this.sessionId),
      sessionInfo: clearSession ? null : (sessionInfo ?? this.sessionInfo),
      frame1: clearSession ? null : (frame1 ?? this.frame1),
      frame2: clearSession ? null : (frame2 ?? this.frame2),
      positionMs: positionMs ?? this.positionMs,
      isPlaying: isPlaying ?? this.isPlaying,
      isOpening: isOpening ?? this.isOpening,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

String formatDualTimestamp(int ms) {
  final totalSecs = (ms / 1000).floor().clamp(0, 359999);
  final hours = totalSecs ~/ 3600;
  final mins = (totalSecs % 3600) ~/ 60;
  final secs = totalSecs % 60;
  if (hours > 0) {
    return '$hours:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
  return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}
