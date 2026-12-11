import '../../../core/l10n/app_strings.dart';

enum DeepSearchMatchKind {
  folder,
  fileName,
  fileContent;

  static DeepSearchMatchKind fromInt(int code) => switch (code) {
        0 => DeepSearchMatchKind.folder,
        1 => DeepSearchMatchKind.fileName,
        _ => DeepSearchMatchKind.fileContent,
      };

  String get badgeLabel => switch (this) {
        DeepSearchMatchKind.folder => AppStrings.deepSearchKindFolder,
        DeepSearchMatchKind.fileName => AppStrings.deepSearchKindFileName,
        DeepSearchMatchKind.fileContent => AppStrings.deepSearchKindContent,
      };
}

enum DeepSearchFilter {
  all,
  folders,
  fileNames,
  contents;

  String get label => switch (this) {
        DeepSearchFilter.all => AppStrings.deepSearchFilterAll,
        DeepSearchFilter.folders => AppStrings.deepSearchFilterFolders,
        DeepSearchFilter.fileNames => AppStrings.deepSearchFilterFileNames,
        DeepSearchFilter.contents => AppStrings.deepSearchFilterContents,
      };

  bool matches(DeepSearchMatchKind kind) => switch (this) {
        DeepSearchFilter.all => true,
        DeepSearchFilter.folders => kind == DeepSearchMatchKind.folder,
        DeepSearchFilter.fileNames => kind == DeepSearchMatchKind.fileName,
        DeepSearchFilter.contents => kind == DeepSearchMatchKind.fileContent,
      };
}

class PickedSearchFolder {
  const PickedSearchFolder({
    required this.path,
    required this.displayName,
  });

  final String path;
  final String displayName;
}

class DeepSearchHit {
  const DeepSearchHit({
    required this.kind,
    required this.name,
    required this.fullPath,
    required this.parentDir,
    required this.relativePath,
    required this.lineNumber,
    required this.snippet,
  });

  final DeepSearchMatchKind kind;
  final String name;
  final String fullPath;
  final String parentDir;
  final String relativePath;
  final int lineNumber;
  final String snippet;
}

class DeepSearchProgressEvent {
  const DeepSearchProgressEvent({
    required this.scannedFiles,
    required this.scannedDirs,
    required this.hits,
    required this.truncated,
    required this.done,
    this.error,
  });

  final int scannedFiles;
  final int scannedDirs;
  final List<DeepSearchHit> hits;
  final bool truncated;
  final bool done;
  final String? error;
}

class DeepSearchState {
  const DeepSearchState({
    this.folder,
    this.query = '',
    this.filter = DeepSearchFilter.all,
    this.hits = const [],
    this.scannedFiles = 0,
    this.scannedDirs = 0,
    this.truncated = false,
    this.hasSearched = false,
    this.isSearching = false,
    this.activeJobId,
    this.errorMessage,
    this.statusMessage,
  });

  final PickedSearchFolder? folder;
  final String query;
  final DeepSearchFilter filter;
  final List<DeepSearchHit> hits;
  final int scannedFiles;
  final int scannedDirs;
  final bool truncated;
  final bool hasSearched;
  final bool isSearching;
  final String? activeJobId;
  final String? errorMessage;
  final String? statusMessage;

  bool get canSearch =>
      folder != null && query.trim().isNotEmpty && !isSearching;

  List<DeepSearchHit> get filteredHits =>
      hits.where((h) => filter.matches(h.kind)).toList(growable: false);

  int countFor(DeepSearchFilter f) =>
      f == DeepSearchFilter.all ? hits.length : hits.where((h) => f.matches(h.kind)).length;

  DeepSearchState copyWith({
    PickedSearchFolder? folder,
    bool clearFolder = false,
    String? query,
    DeepSearchFilter? filter,
    List<DeepSearchHit>? hits,
    int? scannedFiles,
    int? scannedDirs,
    bool? truncated,
    bool? hasSearched,
    bool? isSearching,
    String? activeJobId,
    bool clearActiveJobId = false,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
  }) {
    return DeepSearchState(
      folder: clearFolder ? null : (folder ?? this.folder),
      query: query ?? this.query,
      filter: filter ?? this.filter,
      hits: hits ?? this.hits,
      scannedFiles: scannedFiles ?? this.scannedFiles,
      scannedDirs: scannedDirs ?? this.scannedDirs,
      truncated: truncated ?? this.truncated,
      hasSearched: hasSearched ?? this.hasSearched,
      isSearching: isSearching ?? this.isSearching,
      activeJobId:
          clearActiveJobId ? null : (activeJobId ?? this.activeJobId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }
}

/// Normalizes Arabic and Latin text identically to the Rust engine:
/// strips tashkeel & tatweel, maps أ/إ/آ/ٱ -> ا, ة -> ه, ى -> ي, lowercases.
String normalizeDeepSearchText(String input) {
  final buf = StringBuffer();
  for (final rune in input.runes) {
    if ((rune >= 0x0610 && rune <= 0x061A) ||
        rune == 0x0640 ||
        (rune >= 0x064B && rune <= 0x065F) ||
        rune == 0x0670 ||
        (rune >= 0x06D6 && rune <= 0x06ED)) {
      continue;
    }
    switch (rune) {
      case 0x0623: // أ
      case 0x0625: // إ
      case 0x0622: // آ
      case 0x0671: // ٱ
      case 0x0672: // ٲ
      case 0x0673: // ٳ
      case 0x0675: // ٵ
        buf.writeCharCode(0x0627); // ا
      case 0x0629: // ة
        buf.writeCharCode(0x0647); // ه
      case 0x0649: // ى
        buf.writeCharCode(0x064A); // ي
      default:
        buf.write(String.fromCharCode(rune).toLowerCase());
    }
  }
  return buf.toString();
}
