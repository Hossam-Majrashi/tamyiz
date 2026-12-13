enum FolderDiffStatus {
  onlyInA(0),
  onlyInB(1),
  different(2),
  identical(3),
  moved(4);

  const FolderDiffStatus(this.code);
  final int code;

  static FolderDiffStatus fromInt(int v) => switch (v) {
        0 => FolderDiffStatus.onlyInA,
        1 => FolderDiffStatus.onlyInB,
        2 => FolderDiffStatus.different,
        4 => FolderDiffStatus.moved,
        _ => FolderDiffStatus.identical,
      };
}

enum FolderDiffFilter { all, onlyInA, onlyInB, different, moved, identical }

class FolderDiffItemModel {
  const FolderDiffItemModel({
    required this.status,
    required this.relativePath,
    required this.otherRelativePath,
    required this.fullPathA,
    required this.parentDirA,
    required this.fullPathB,
    required this.parentDirB,
    required this.sizeA,
    required this.sizeB,
  });

  final FolderDiffStatus status;
  final String relativePath;
  final String otherRelativePath;
  final String fullPathA;
  final String parentDirA;
  final String fullPathB;
  final String parentDirB;
  final int sizeA;
  final int sizeB;
}

class FolderDiffProgressEvent {
  const FolderDiffProgressEvent({
    required this.scannedA,
    required this.scannedB,
    required this.onlyInACount,
    required this.onlyInBCount,
    required this.differentCount,
    required this.identicalCount,
    required this.movedCount,
    required this.entries,
    required this.done,
    this.error,
  });

  final int scannedA;
  final int scannedB;
  final int onlyInACount;
  final int onlyInBCount;
  final int differentCount;
  final int identicalCount;
  final int movedCount;
  final List<FolderDiffItemModel> entries;
  final bool done;
  final String? error;
}
