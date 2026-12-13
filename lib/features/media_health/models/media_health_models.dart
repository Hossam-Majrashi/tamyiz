enum MediaHealthStatus {
  healthy(0),
  warning(1),
  corrupt(2);

  const MediaHealthStatus(this.code);
  final int code;

  static MediaHealthStatus fromInt(int v) => switch (v) {
        0 => MediaHealthStatus.healthy,
        1 => MediaHealthStatus.warning,
        _ => MediaHealthStatus.corrupt,
      };
}

enum MediaHealthFilter { all, issues, healthy }

class MediaHealthItemModel {
  const MediaHealthItemModel({
    required this.name,
    required this.fullPath,
    required this.parentDir,
    required this.relativePath,
    required this.detectedFormat,
    required this.width,
    required this.height,
    required this.durationMs,
    required this.status,
    required this.detail,
  });

  final String name;
  final String fullPath;
  final String parentDir;
  final String relativePath;
  final String detectedFormat;
  final int width;
  final int height;
  final int durationMs;
  final MediaHealthStatus status;
  final String detail;
}

class MediaHealthProgressEvent {
  const MediaHealthProgressEvent({
    required this.scannedFiles,
    required this.healthyCount,
    required this.warningCount,
    required this.corruptCount,
    required this.items,
    required this.done,
    this.error,
  });

  final int scannedFiles;
  final int healthyCount;
  final int warningCount;
  final int corruptCount;
  final List<MediaHealthItemModel> items;
  final bool done;
  final String? error;
}
