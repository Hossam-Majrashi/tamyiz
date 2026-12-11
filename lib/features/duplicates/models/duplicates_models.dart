import '../../../core/l10n/app_strings.dart';
import '../../deep_search/models/deep_search_models.dart';

enum DuplicateCategory {
  video,
  image,
  file;

  static DuplicateCategory fromInt(int code) => switch (code) {
        0 => DuplicateCategory.video,
        1 => DuplicateCategory.image,
        _ => DuplicateCategory.file,
      };

  String get badgeLabel => switch (this) {
        DuplicateCategory.video => AppStrings.duplicatesKindVideo,
        DuplicateCategory.image => AppStrings.duplicatesKindImage,
        DuplicateCategory.file => AppStrings.duplicatesKindFile,
      };
}

enum DuplicateFilter {
  all,
  videos,
  images,
  files;

  String get label => switch (this) {
        DuplicateFilter.all => AppStrings.duplicatesFilterAll,
        DuplicateFilter.videos => AppStrings.duplicatesFilterVideos,
        DuplicateFilter.images => AppStrings.duplicatesFilterImages,
        DuplicateFilter.files => AppStrings.duplicatesFilterFiles,
      };

  bool matches(DuplicateCategory c) => switch (this) {
        DuplicateFilter.all => true,
        DuplicateFilter.videos => c == DuplicateCategory.video,
        DuplicateFilter.images => c == DuplicateCategory.image,
        DuplicateFilter.files => c == DuplicateCategory.file,
      };
}

class DuplicateFileEntry {
  const DuplicateFileEntry({
    required this.name,
    required this.fullPath,
    required this.parentDir,
    required this.relativePath,
  });

  final String name;
  final String fullPath;
  final String parentDir;
  final String relativePath;
}

class DuplicateGroup {
  const DuplicateGroup({
    required this.category,
    required this.sizeBytes,
    required this.wastedBytes,
    required this.sha256Prefix,
    required this.files,
  });

  final DuplicateCategory category;
  final int sizeBytes;
  final int wastedBytes;
  final String sha256Prefix;
  final List<DuplicateFileEntry> files;
}

class DuplicateScanProgressEvent {
  const DuplicateScanProgressEvent({
    required this.scannedFiles,
    required this.candidateFiles,
    required this.hashedFiles,
    required this.groups,
    required this.totalDuplicateFiles,
    required this.totalWastedBytes,
    required this.done,
    this.error,
  });

  final int scannedFiles;
  final int candidateFiles;
  final int hashedFiles;
  final List<DuplicateGroup> groups;
  final int totalDuplicateFiles;
  final int totalWastedBytes;
  final bool done;
  final String? error;
}

class DuplicatesState {
  const DuplicatesState({
    this.folder,
    this.filter = DuplicateFilter.all,
    this.groups = const [],
    this.scannedFiles = 0,
    this.candidateFiles = 0,
    this.hashedFiles = 0,
    this.totalDuplicateFiles = 0,
    this.totalWastedBytes = 0,
    this.hasScanned = false,
    this.isScanning = false,
    this.activeJobId,
    this.errorMessage,
    this.statusMessage,
  });

  final PickedSearchFolder? folder;
  final DuplicateFilter filter;
  final List<DuplicateGroup> groups;
  final int scannedFiles;
  final int candidateFiles;
  final int hashedFiles;
  final int totalDuplicateFiles;
  final int totalWastedBytes;
  final bool hasScanned;
  final bool isScanning;
  final String? activeJobId;
  final String? errorMessage;
  final String? statusMessage;

  List<DuplicateGroup> get filteredGroups =>
      groups.where((g) => filter.matches(g.category)).toList(growable: false);

  int countFor(DuplicateFilter f) => f == DuplicateFilter.all
      ? groups.length
      : groups.where((g) => f.matches(g.category)).length;

  DuplicatesState copyWith({
    PickedSearchFolder? folder,
    bool clearFolder = false,
    DuplicateFilter? filter,
    List<DuplicateGroup>? groups,
    int? scannedFiles,
    int? candidateFiles,
    int? hashedFiles,
    int? totalDuplicateFiles,
    int? totalWastedBytes,
    bool? hasScanned,
    bool? isScanning,
    String? activeJobId,
    bool clearActiveJobId = false,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
  }) {
    return DuplicatesState(
      folder: clearFolder ? null : (folder ?? this.folder),
      filter: filter ?? this.filter,
      groups: groups ?? this.groups,
      scannedFiles: scannedFiles ?? this.scannedFiles,
      candidateFiles: candidateFiles ?? this.candidateFiles,
      hashedFiles: hashedFiles ?? this.hashedFiles,
      totalDuplicateFiles: totalDuplicateFiles ?? this.totalDuplicateFiles,
      totalWastedBytes: totalWastedBytes ?? this.totalWastedBytes,
      hasScanned: hasScanned ?? this.hasScanned,
      isScanning: isScanning ?? this.isScanning,
      activeJobId:
          clearActiveJobId ? null : (activeJobId ?? this.activeJobId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }
}

String formatByteSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
