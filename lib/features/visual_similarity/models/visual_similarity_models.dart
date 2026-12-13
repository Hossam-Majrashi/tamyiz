enum VisualSimilarityFilter { all, videos, images }

class VisualSimilarEntryModel {
  const VisualSimilarEntryModel({
    required this.name,
    required this.fullPath,
    required this.parentDir,
    required this.relativePath,
    required this.isVideo,
    required this.width,
    required this.height,
    required this.sizeBytes,
    required this.durationMs,
    required this.dhashHex,
  });

  final String name;
  final String fullPath;
  final String parentDir;
  final String relativePath;
  final bool isVideo;
  final int width;
  final int height;
  final int sizeBytes;
  final int durationMs;
  final String dhashHex;
}

class VisualSimilarGroupModel {
  const VisualSimilarGroupModel({
    required this.isVideo,
    required this.similarityPct,
    required this.totalSizeBytes,
    required this.items,
  });

  final bool isVideo;
  final int similarityPct;
  final int totalSizeBytes;
  final List<VisualSimilarEntryModel> items;
}

class VisualSimilarityProgressEvent {
  const VisualSimilarityProgressEvent({
    required this.scannedFiles,
    required this.hashedFiles,
    required this.groups,
    required this.done,
    this.error,
  });

  final int scannedFiles;
  final int hashedFiles;
  final List<VisualSimilarGroupModel> groups;
  final bool done;
  final String? error;
}
