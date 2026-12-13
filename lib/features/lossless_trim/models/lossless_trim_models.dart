import 'dart:typed_data';

class LosslessTrimProgressEvent {
  const LosslessTrimProgressEvent({
    required this.progress,
    this.outputPath,
    this.outputBytes,
    required this.outputSizeBytes,
    required this.done,
    this.error,
  });

  final double progress;
  final String? outputPath;
  final Uint8List? outputBytes;
  final int outputSizeBytes;
  final bool done;
  final String? error;
}
