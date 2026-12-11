import 'dart:typed_data';

import '../features/compare/models/compare_models.dart';
import '../features/cover_editor/models/cover_editor_models.dart';
import '../features/deep_search/models/deep_search_models.dart';
import '../features/dual_player/models/dual_player_models.dart';
import '../features/duplicates/models/duplicates_models.dart';
import '../features/laqtat/models/laqtat_models.dart';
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

  Future<void> cancelJob(String jobId);
}

MediaEngine createMediaEngine() => createPlatformMediaEngine();
