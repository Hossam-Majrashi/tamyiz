class BatchRenameRule {
  const BatchRenameRule({
    this.findText = '',
    this.replaceText = '',
    this.prefix = '',
    this.suffix = '',
    this.pattern = '',
    this.startIndex = 1,
    this.arabicNormalizeMatch = false,
    this.lowercase = false,
    this.replaceSpaces = false,
    this.recursive = false,
  });

  final String findText;
  final String replaceText;
  final String prefix;
  final String suffix;
  final String pattern;
  final int startIndex;
  final bool arabicNormalizeMatch;
  final bool lowercase;
  final bool replaceSpaces;
  final bool recursive;

  BatchRenameRule copyWith({
    String? findText,
    String? replaceText,
    String? prefix,
    String? suffix,
    String? pattern,
    int? startIndex,
    bool? arabicNormalizeMatch,
    bool? lowercase,
    bool? replaceSpaces,
    bool? recursive,
  }) {
    return BatchRenameRule(
      findText: findText ?? this.findText,
      replaceText: replaceText ?? this.replaceText,
      prefix: prefix ?? this.prefix,
      suffix: suffix ?? this.suffix,
      pattern: pattern ?? this.pattern,
      startIndex: startIndex ?? this.startIndex,
      arabicNormalizeMatch: arabicNormalizeMatch ?? this.arabicNormalizeMatch,
      lowercase: lowercase ?? this.lowercase,
      replaceSpaces: replaceSpaces ?? this.replaceSpaces,
      recursive: recursive ?? this.recursive,
    );
  }
}

class BatchRenamePreviewEntry {
  const BatchRenamePreviewEntry({
    required this.oldName,
    required this.newName,
    required this.oldPath,
    required this.newPath,
    required this.parentDir,
    required this.resolutionTag,
    required this.changed,
    required this.collision,
  });

  final String oldName;
  final String newName;
  final String oldPath;
  final String newPath;
  final String parentDir;
  final String resolutionTag;
  final bool changed;
  final bool collision;
}

class BatchRenameResult {
  const BatchRenameResult({
    required this.renamedCount,
    required this.skippedCount,
    required this.errors,
    required this.appliedPairs,
  });

  final int renamedCount;
  final int skippedCount;
  final List<String> errors;
  final List<String> appliedPairs;
}
