import 'dart:typed_data';

enum CoverFitMode {
  contain,
  fill,
}

enum CoverPendingAction {
  keep,
  delete,
  replace,
}

class PickedMediaFile {
  const PickedMediaFile({
    required this.fileName,
    this.filePath,
    this.bytes,
  });

  final String fileName;
  final String? filePath;
  final Uint8List? bytes;
}

class PickedImageFile {
  const PickedImageFile({
    required this.fileName,
    required this.bytes,
  });

  final String fileName;
  final Uint8List bytes;
}

class InspectedImageResult {
  const InspectedImageResult({
    required this.bytes,
    required this.width,
    required this.height,
    required this.mime,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final String mime;
}

class CoverMediaInfo {
  const CoverMediaInfo({
    required this.fileName,
    this.filePath,
    this.fileBytes,
    required this.formatName,
    required this.isVideo,
    required this.durationMs,
    required this.bitrateKbps,
    required this.videoWidth,
    required this.videoHeight,
    required this.title,
    required this.artist,
    required this.album,
    this.coverBytes,
    required this.coverWidth,
    required this.coverHeight,
    required this.coverMime,
  });

  final String fileName;
  final String? filePath;
  final Uint8List? fileBytes;
  final String formatName;
  final bool isVideo;
  final int durationMs;
  final int bitrateKbps;
  final int videoWidth;
  final int videoHeight;
  final String title;
  final String artist;
  final String album;
  final Uint8List? coverBytes;
  final int coverWidth;
  final int coverHeight;
  final String coverMime;
}

class CoverSaveProgressEvent {
  const CoverSaveProgressEvent({
    required this.progress,
    required this.done,
    this.outputPath,
    this.outputBytes,
    this.error,
  });

  final double progress;
  final bool done;
  final String? outputPath;
  final Uint8List? outputBytes;
  final String? error;
}

class CoverEditorState {
  const CoverEditorState({
    this.media,
    this.title = '',
    this.artist = '',
    this.album = '',
    this.fitMode = CoverFitMode.contain,
    this.coverAction = CoverPendingAction.keep,
    this.pendingCoverBytes,
    this.pendingCoverWidth = 0,
    this.pendingCoverHeight = 0,
    this.pendingCoverMime = '',
    this.frameSliderMs = 0,
    this.capturedFrameBytes,
    this.capturedFrameWidth = 0,
    this.capturedFrameHeight = 0,
    this.isCapturingFrame = false,
    this.isLoadingFile = false,
    this.isSaving = false,
    this.saveProgress = 0,
    this.activeJobId,
    this.errorMessage,
    this.statusMessage,
  });

  final CoverMediaInfo? media;
  final String title;
  final String artist;
  final String album;
  final CoverFitMode fitMode;
  final CoverPendingAction coverAction;
  final Uint8List? pendingCoverBytes;
  final int pendingCoverWidth;
  final int pendingCoverHeight;
  final String pendingCoverMime;
  final double frameSliderMs;
  final Uint8List? capturedFrameBytes;
  final int capturedFrameWidth;
  final int capturedFrameHeight;
  final bool isCapturingFrame;
  final bool isLoadingFile;
  final bool isSaving;
  final double saveProgress;
  final String? activeJobId;
  final String? errorMessage;
  final String? statusMessage;

  Uint8List? get displayCoverBytes => switch (coverAction) {
        CoverPendingAction.keep => media?.coverBytes,
        CoverPendingAction.delete => null,
        CoverPendingAction.replace => pendingCoverBytes,
      };

  int get displayCoverWidth => switch (coverAction) {
        CoverPendingAction.keep => media?.coverWidth ?? 0,
        CoverPendingAction.delete => 0,
        CoverPendingAction.replace => pendingCoverWidth,
      };

  int get displayCoverHeight => switch (coverAction) {
        CoverPendingAction.keep => media?.coverHeight ?? 0,
        CoverPendingAction.delete => 0,
        CoverPendingAction.replace => pendingCoverHeight,
      };

  String get displayCoverMime => switch (coverAction) {
        CoverPendingAction.keep => media?.coverMime ?? 'image/jpeg',
        CoverPendingAction.delete => '',
        CoverPendingAction.replace => pendingCoverMime,
      };

  bool get hasCover =>
      displayCoverBytes != null && displayCoverBytes!.isNotEmpty;

  CoverEditorState copyWith({
    CoverMediaInfo? media,
    bool clearMedia = false,
    String? title,
    String? artist,
    String? album,
    CoverFitMode? fitMode,
    CoverPendingAction? coverAction,
    Uint8List? pendingCoverBytes,
    bool clearPendingCover = false,
    int? pendingCoverWidth,
    int? pendingCoverHeight,
    String? pendingCoverMime,
    double? frameSliderMs,
    Uint8List? capturedFrameBytes,
    bool clearCapturedFrame = false,
    int? capturedFrameWidth,
    int? capturedFrameHeight,
    bool? isCapturingFrame,
    bool? isLoadingFile,
    bool? isSaving,
    double? saveProgress,
    String? activeJobId,
    bool clearActiveJobId = false,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
  }) {
    return CoverEditorState(
      media: clearMedia ? null : (media ?? this.media),
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      fitMode: fitMode ?? this.fitMode,
      coverAction: coverAction ?? this.coverAction,
      pendingCoverBytes: clearPendingCover
          ? null
          : (pendingCoverBytes ?? this.pendingCoverBytes),
      pendingCoverWidth: pendingCoverWidth ?? this.pendingCoverWidth,
      pendingCoverHeight: pendingCoverHeight ?? this.pendingCoverHeight,
      pendingCoverMime: pendingCoverMime ?? this.pendingCoverMime,
      frameSliderMs: frameSliderMs ?? this.frameSliderMs,
      capturedFrameBytes: clearCapturedFrame
          ? null
          : (capturedFrameBytes ?? this.capturedFrameBytes),
      capturedFrameWidth: capturedFrameWidth ?? this.capturedFrameWidth,
      capturedFrameHeight: capturedFrameHeight ?? this.capturedFrameHeight,
      isCapturingFrame: isCapturingFrame ?? this.isCapturingFrame,
      isLoadingFile: isLoadingFile ?? this.isLoadingFile,
      isSaving: isSaving ?? this.isSaving,
      saveProgress: saveProgress ?? this.saveProgress,
      activeJobId:
          clearActiveJobId ? null : (activeJobId ?? this.activeJobId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }
}
