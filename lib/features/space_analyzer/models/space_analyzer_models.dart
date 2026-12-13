enum SpaceCategory {
  video(0),
  image(1),
  audio(2),
  doc(3),
  other(4);

  const SpaceCategory(this.code);
  final int code;

  static SpaceCategory fromInt(int v) => switch (v) {
        0 => SpaceCategory.video,
        1 => SpaceCategory.image,
        2 => SpaceCategory.audio,
        3 => SpaceCategory.doc,
        _ => SpaceCategory.other,
      };
}

class SpaceFolderItemModel {
  const SpaceFolderItemModel({
    required this.name,
    required this.fullPath,
    required this.totalBytes,
    required this.fileCount,
    required this.sharePct,
  });

  final String name;
  final String fullPath;
  final int totalBytes;
  final int fileCount;
  final double sharePct;
}

class SpaceFileItemModel {
  const SpaceFileItemModel({
    required this.name,
    required this.fullPath,
    required this.parentDir,
    required this.relativePath,
    required this.category,
    required this.sizeBytes,
    required this.sharePct,
  });

  final String name;
  final String fullPath;
  final String parentDir;
  final String relativePath;
  final SpaceCategory category;
  final int sizeBytes;
  final double sharePct;
}

class SpaceAnalyzerProgressEvent {
  const SpaceAnalyzerProgressEvent({
    required this.scannedFiles,
    required this.totalBytes,
    required this.videoBytes,
    required this.imageBytes,
    required this.audioBytes,
    required this.docBytes,
    required this.otherBytes,
    required this.folders,
    required this.largestFiles,
    required this.done,
    this.error,
  });

  final int scannedFiles;
  final int totalBytes;
  final int videoBytes;
  final int imageBytes;
  final int audioBytes;
  final int docBytes;
  final int otherBytes;
  final List<SpaceFolderItemModel> folders;
  final List<SpaceFileItemModel> largestFiles;
  final bool done;
  final String? error;
}
