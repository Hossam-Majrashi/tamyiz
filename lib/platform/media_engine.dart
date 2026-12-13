import 'dart:typed_data';

import '../features/batch_rename/models/batch_rename_models.dart';
import '../features/compare/models/compare_models.dart';
import '../features/cover_editor/models/cover_editor_models.dart';
import '../features/deep_search/models/deep_search_models.dart';
import '../features/dual_player/models/dual_player_models.dart';
import '../features/duplicates/models/duplicates_models.dart';
import '../features/folder_diff/models/folder_diff_models.dart';
import '../features/image_compare/models/image_compare_models.dart';
import '../features/laqtat/models/laqtat_models.dart';
import '../features/lossless_trim/models/lossless_trim_models.dart';
import '../features/media_health/models/media_health_models.dart';
import '../features/metadata_cleaner/models/metadata_cleaner_models.dart';
import '../features/space_analyzer/models/space_analyzer_models.dart';
import '../features/visual_similarity/models/visual_similarity_models.dart';
import 'media_engine_stub.dart'
    if (dart.library.io) 'media_engine_native.dart'
    if (dart.library.js_interop) 'media_engine_web.dart';

/// Platform-agnostic interface to Tamyiz's native Rust+FFmpeg / Web Worker engine.
abstract class MediaEngine {
  static const List<String> supportedMediaExtensions = [
    'mp3',
    'm4a',
    'flac',
    'mp4',
    'mkv',
  ];

  static const List<String> supportedVideoExtensions = [
    'mp4',
    'mkv',
    'mov',
    'webm',
    'avi',
  ];

  Future<void> ensureInitialized();

  Future<PickedMediaFile?> pickAudioOrVideoFile();

  Future<PickedMediaFile?> pickVideoFile();

  Future<PickedImageFile?> pickCoverImageFile();

  Future<CoverMediaInfo> probeMedia({
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
  });

  Future<InspectedImageResult> captureVideoFrame({
    required String jobId,
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
    required int timestampMs,
    int maxWidth = 720,
  });

  Future<InspectedImageResult> inspectCoverImage(Uint8List bytes);

  Stream<CoverSaveProgressEvent> saveCoverAndMetadata({
    required String jobId,
    required CoverMediaInfo media,
    required String title,
    required String artist,
    required String album,
    required CoverPendingAction coverAction,
    Uint8List? coverBytes,
    required String coverMime,
  });

  Stream<LaqtatExtractProgressEvent> extractLaqtatFrames({
    required String jobId,
    required PickedMediaFile video,
    required int count,
    required bool highQuality,
    required int seed,
  });

  Future<Uint8List> exportLaqtatSheet({
    required List<LaqtatFrameTile> frames,
    required bool isPng,
  });

  Future<CompareVideoSlot> probeVideoForCompare(PickedMediaFile file);

  Stream<CompareProgressEvent> analyzeVideoComparison({
    required String jobId,
    required CompareVideoSlot video1,
    required CompareVideoSlot video2,
    required int sampleCount,
  });

  Future<bool> saveExportedBytes({
    required String suggestedFileName,
    required Uint8List bytes,
  });

  Future<PickedSearchFolder?> pickSearchFolder();

  Stream<DeepSearchProgressEvent> deepSearchDirectory({
    required String jobId,
    required String rootDir,
    required String query,
  });

  Future<bool> openFolderLocation({
    required String targetPath,
    required String parentDir,
    required bool isDirectory,
  });

  Future<DualPlayerSessionInfo> dualPlayerOpen({
    required String sessionId,
    required PickedMediaFile video1,
    required PickedMediaFile video2,
    required int maxWidth,
  });

  Future<DualFramePairResult> dualPlayerSeek({
    required String sessionId,
    required int targetMs,
  });

  Future<DualFramePairResult> dualPlayerStepNext({
    required String sessionId,
    required int targetMs,
  });

  Future<void> dualPlayerClose(String sessionId);

  Stream<DuplicateScanProgressEvent> scanDuplicatesDirectory({
    required String jobId,
    required String rootDir,
  });

  Future<void> deleteDuplicateFile(String fullPath);

  Future<PickedMediaFile?> pickAnyFileForMetadata();

  Future<ImageCompareData> compareTwoImages({
    required PickedImageFile imageA,
    required PickedImageFile imageB,
  });

  Stream<LosslessTrimProgressEvent> startLosslessTrim({
    required String jobId,
    required PickedMediaFile video,
    required int startMs,
    required int endMs,
  });

  Future<MetadataInspectData> inspectFileMetadata(PickedMediaFile file);

  Future<MetadataCleanOutput> stripFileMetadata(PickedMediaFile file);

  Stream<MediaHealthProgressEvent> scanMediaHealthDirectory({
    required String jobId,
    required String rootDir,
  });

  Future<List<BatchRenamePreviewEntry>> previewBatchRename({
    required String rootDir,
    required BatchRenameRule rule,
  });

  Future<BatchRenameResult> applyBatchRename(
    List<BatchRenamePreviewEntry> items,
  );

  Future<int> undoBatchRename(List<String> appliedPairs);

  Stream<VisualSimilarityProgressEvent> scanVisualSimilarity({
    required String jobId,
    required String rootDir,
    int maxHammingBits = 8,
  });

  Stream<FolderDiffProgressEvent> compareTwoFolders({
    required String jobId,
    required String dirA,
    required String dirB,
  });

  Stream<SpaceAnalyzerProgressEvent> analyzeDirectorySpace({
    required String jobId,
    required String rootDir,
  });

  Future<void> cancelJob(String jobId);
}

MediaEngine createMediaEngine() => createPlatformMediaEngine();
