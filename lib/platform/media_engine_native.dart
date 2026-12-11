import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../features/compare/models/compare_models.dart';
import '../features/cover_editor/models/cover_editor_models.dart';
import '../features/deep_search/models/deep_search_models.dart';
import '../features/dual_player/models/dual_player_models.dart';
import '../features/duplicates/models/duplicates_models.dart';
import '../features/laqtat/models/laqtat_models.dart';
import '../src/rust/api/compare.dart' as frb_compare;
import '../src/rust/api/cover_editor.dart' as frb;
import '../src/rust/api/deep_search.dart' as frb_search;
import '../src/rust/api/dual_player.dart' as frb_dual;
import '../src/rust/api/duplicates.dart' as frb_dups;
import '../src/rust/api/laqtat.dart' as frb_laqtat;
import '../src/rust/frb_generated.dart';
import 'media_engine.dart';

MediaEngine createPlatformMediaEngine() => NativeMediaEngine();

class NativeMediaEngine implements MediaEngine {
  Future<void>? _initFuture;

  @override
  Future<void> ensureInitialized() {
    return _initFuture ??= RustLib.init();
  }

  @override
  Future<PickedMediaFile?> pickAudioOrVideoFile() =>
      _pickMediaWithExtensions(MediaEngine.supportedMediaExtensions);

  @override
  Future<PickedMediaFile?> pickVideoFile() =>
      _pickMediaWithExtensions(MediaEngine.supportedVideoExtensions);

  Future<PickedMediaFile?> _pickMediaWithExtensions(
    List<String> extensions,
  ) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) {
      return null;
    }
    var path = file.path;
    if (path == null || path.isEmpty) {
      // Android SAF content:// URI without direct filesystem path: stream into app cache.
      final tmpDir = await getTemporaryDirectory();
      final safeName = file.name.replaceAll(RegExp(r'[^\w.\-]'), '_');
      final cachedFile = File(
        '${tmpDir.path}/tamyiz_picked_${DateTime.now().microsecondsSinceEpoch}_$safeName',
      );
      final sink = cachedFile.openWrite();
      try {
        await for (final chunk in file.readAsByteStream()) {
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      path = cachedFile.path;
    }
    return PickedMediaFile(
      fileName: file.name,
      filePath: path,
    );
  }

  @override
  Future<PickedImageFile?> pickCoverImageFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.image,
    );
    if (file == null) {
      return null;
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return null;
    }
    return PickedImageFile(
      fileName: file.name,
      bytes: bytes,
    );
  }

  @override
  Future<CoverMediaInfo> probeMedia({
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
  }) async {
    await ensureInitialized();
    final path = filePath;
    if (path == null || path.isEmpty) {
      throw ArgumentError('NativeMediaEngine requires a valid filePath');
    }
    final info = await frb.probeMediaCover(path: path);
    return CoverMediaInfo(
      fileName: fileName,
      filePath: path,
      formatName: info.formatName,
      isVideo: info.isVideo,
      durationMs: info.durationMs,
      bitrateKbps: info.bitrateKbps,
      videoWidth: info.videoWidth,
      videoHeight: info.videoHeight,
      title: info.title,
      artist: info.artist,
      album: info.album,
      coverBytes: info.coverBytes,
      coverWidth: info.coverWidth,
      coverHeight: info.coverHeight,
      coverMime: info.coverMime,
    );
  }

  @override
  Future<InspectedImageResult> captureVideoFrame({
    required String jobId,
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
    required int timestampMs,
    int maxWidth = 720,
  }) async {
    await ensureInitialized();
    final path = filePath;
    if (path == null || path.isEmpty) {
      throw ArgumentError('NativeMediaEngine requires a valid filePath');
    }
    final payload = await frb.captureVideoFrame(
      jobId: jobId,
      path: path,
      timestampMs: timestampMs,
      maxWidth: maxWidth,
    );
    return InspectedImageResult(
      bytes: payload.bytes,
      width: payload.width,
      height: payload.height,
      mime: payload.mime,
    );
  }

  @override
  Future<InspectedImageResult> inspectCoverImage(Uint8List bytes) async {
    await ensureInitialized();
    final payload = await frb.inspectCoverImage(bytes: bytes);
    return InspectedImageResult(
      bytes: payload.bytes,
      width: payload.width,
      height: payload.height,
      mime: payload.mime,
    );
  }

  @override
  Stream<CoverSaveProgressEvent> saveCoverAndMetadata({
    required String jobId,
    required CoverMediaInfo media,
    required String title,
    required String artist,
    required String album,
    required CoverPendingAction coverAction,
    Uint8List? coverBytes,
    required String coverMime,
  }) async* {
    await ensureInitialized();
    final inputPath = media.filePath;
    if (inputPath == null || inputPath.isEmpty) {
      throw ArgumentError('Missing inputPath for native save');
    }

    final isDesktop =
        Platform.isLinux || Platform.isMacOS || Platform.isWindows;
    final frbAction = switch (coverAction) {
      CoverPendingAction.keep => frb.CoverSaveAction.keep,
      CoverPendingAction.delete => frb.CoverSaveAction.delete,
      CoverPendingAction.replace => frb.CoverSaveAction.replace,
    };

    String outputPath = inputPath;
    var needsSafExport = !isDesktop;

    if (isDesktop) {
      // Verify directory is writable; if not, keep output in temp and export via saveFileFromStream/saveFile.
      final parentDir = File(inputPath).parent;
      final canWrite = await _canWriteInDirectory(parentDir);
      if (!canWrite) {
        needsSafExport = true;
        final tmpDir = await getTemporaryDirectory();
        outputPath =
            '${tmpDir.path}/tamyiz_export_${DateTime.now().microsecondsSinceEpoch}_${media.fileName}';
      }
    } else {
      final tmpDir = await getTemporaryDirectory();
      outputPath =
          '${tmpDir.path}/tamyiz_export_${DateTime.now().microsecondsSinceEpoch}_${media.fileName}';
    }

    final stream = frb.saveCoverAndMetadata(
      jobId: jobId,
      inputPath: inputPath,
      outputPath: outputPath,
      title: title,
      artist: artist,
      album: album,
      coverAction: frbAction,
      coverBytes: coverBytes,
      coverMime: coverMime,
    );

    await for (final event in stream) {
      if (!event.done) {
        yield CoverSaveProgressEvent(
          progress: event.progress,
          done: false,
        );
        continue;
      }

      if (event.error != null) {
        if (needsSafExport) {
          final tmpFile = File(outputPath);
          if (await tmpFile.exists()) {
            await tmpFile.delete();
          }
        }
        yield CoverSaveProgressEvent(
          progress: 0,
          done: true,
          error: event.error,
        );
        return;
      }

      if (needsSafExport) {
        final tmpFile = File(outputPath);
        try {
          Uri? savedUri;
          if (FilePicker.supportsSaveFileFromStream) {
            savedUri = await FilePicker.saveFileFromStream(
              fileName: media.fileName,
              data: tmpFile.openRead().map(Uint8List.fromList),
            );
          } else {
            final outBytes = await tmpFile.readAsBytes();
            savedUri = await FilePicker.saveFile(
              fileName: media.fileName,
              bytes: outBytes,
            );
          }
          if (savedUri == null) {
            yield const CoverSaveProgressEvent(
              progress: 0,
              done: true,
              error: 'CANCELLED',
            );
            return;
          }
          yield CoverSaveProgressEvent(
            progress: 1.0,
            done: true,
            outputPath: savedUri.toString(),
          );
        } finally {
          if (await tmpFile.exists()) {
            await tmpFile.delete();
          }
        }
      } else {
        yield CoverSaveProgressEvent(
          progress: 1.0,
          done: true,
          outputPath: event.outputPath ?? outputPath,
        );
      }
    }
  }

  @override
  Stream<LaqtatExtractProgressEvent> extractLaqtatFrames({
    required String jobId,
    required PickedMediaFile video,
    required int count,
    required bool highQuality,
    required int seed,
  }) async* {
    await ensureInitialized();
    final path = video.filePath;
    if (path == null || path.isEmpty) {
      throw ArgumentError('NativeMediaEngine requires a valid filePath');
    }
    final stream = frb_laqtat.extractLaqtatFrames(
      jobId: jobId,
      path: path,
      count: count,
      highQuality: highQuality,
      seed: seed,
    );
    await for (final event in stream) {
      final res = event.result;
      yield LaqtatExtractProgressEvent(
        progress: event.progress,
        done: event.done,
        error: event.error,
        result: res == null
            ? null
            : LaqtatProjectResult(
                fileName: video.fileName,
                filePath: path,
                durationMs: res.durationMs,
                videoWidth: res.videoWidth,
                videoHeight: res.videoHeight,
                frames: [
                  for (final f in res.frames)
                    LaqtatFrameTile(
                      timestampMs: f.timestampMs,
                      timestampLabel: formatLaqtatTimestamp(f.timestampMs),
                      jpegBytes: f.jpegBytes,
                      width: f.width,
                      height: f.height,
                    ),
                ],
              ),
      );
    }
  }

  @override
  Future<Uint8List> exportLaqtatSheet({
    required List<LaqtatFrameTile> frames,
    required bool isPng,
  }) async {
    await ensureInitialized();
    final tiles = [
      for (final f in frames)
        frb_laqtat.LaqtatTileInput(
          jpegBytes: f.jpegBytes,
          label: f.timestampLabel,
        ),
    ];
    return frb_laqtat.exportLaqtatSheet(tiles: tiles, isPng: isPng);
  }

  @override
  Future<CompareVideoSlot> probeVideoForCompare(PickedMediaFile file) async {
    await ensureInitialized();
    final path = file.filePath;
    if (path == null || path.isEmpty) {
      throw ArgumentError('NativeMediaEngine requires a valid filePath');
    }
    final info = await frb_compare.probeVideoForCompare(path: path);
    return CompareVideoSlot(
      file: file,
      codecName: info.codecName,
      width: info.width,
      height: info.height,
      fps: info.fps,
      bitrateKbps: info.bitrateKbps,
      durationMs: info.durationMs,
      fileSizeBytes: info.fileSizeBytes,
    );
  }

  @override
  Stream<CompareProgressEvent> analyzeVideoComparison({
    required String jobId,
    required CompareVideoSlot video1,
    required CompareVideoSlot video2,
    required int sampleCount,
  }) async* {
    await ensureInitialized();
    final p1 = video1.file.filePath;
    final p2 = video2.file.filePath;
    if (p1 == null || p1.isEmpty || p2 == null || p2.isEmpty) {
      throw ArgumentError('NativeMediaEngine requires file paths for compare');
    }

    final stream = frb_compare.analyzeVideoComparison(
      jobId: jobId,
      path1: p1,
      path2: p2,
      sampleCount: sampleCount,
    );

    await for (final event in stream) {
      final res = event.result;
      yield CompareProgressEvent(
        progress: event.progress,
        stageLabel: event.stageLabel,
        done: event.done,
        error: event.error,
        report: res == null
            ? null
            : CompareReport(
                video1Codec: res.video1.codecName,
                video1Width: res.video1.width,
                video1Height: res.video1.height,
                video1Fps: res.video1.fps,
                video1BitrateKbps: res.video1.bitrateKbps,
                video2Codec: res.video2.codecName,
                video2Width: res.video2.width,
                video2Height: res.video2.height,
                video2Fps: res.video2.fps,
                video2BitrateKbps: res.video2.bitrateKbps,
                winner: res.winner,
                confidenceLabel: res.confidenceLabel,
                winCountVideo1: res.winCountVideo1,
                winCountVideo2: res.winCountVideo2,
                totalFrames: res.totalFrames,
                reasons: res.reasons,
                sharpness1: res.sharpness1,
                sharpness2: res.sharpness2,
                blockiness1: res.blockiness1,
                blockiness2: res.blockiness2,
                effectiveHeight1: res.effectiveHeight1,
                effectiveHeight2: res.effectiveHeight2,
                upscaled1: res.upscaled1,
                upscaled2: res.upscaled2,
                frames: [
                  for (final f in res.frames)
                    CompareFrameItem(
                      timestampMs: f.timestampMs,
                      timestampLabel: formatCompareTimestamp(f.timestampMs),
                      frame1Bytes: f.frame1Bytes,
                      frame2Bytes: f.frame2Bytes,
                      heatmapBytes: f.heatmapBytes,
                      sharpness1: f.sharpness1,
                      sharpness2: f.sharpness2,
                      blockiness1: f.blockiness1,
                      blockiness2: f.blockiness2,
                      winner: f.winner,
                    ),
                ],
              ),
      );
    }
  }

  @override
  Future<bool> saveExportedBytes({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async {
    final savedUri = await FilePicker.saveFile(
      fileName: suggestedFileName,
      bytes: bytes,
    );
    return savedUri != null;
  }

  @override
  Future<PickedSearchFolder?> pickSearchFolder() async {
    final uri = await FilePicker.pickDirectory();
    if (uri == null) {
      return null;
    }
    final selected = uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
    if (selected.trim().isEmpty) {
      return null;
    }
    final normalized = selected.endsWith(Platform.pathSeparator) &&
            selected.length > 1
        ? selected.substring(0, selected.length - 1)
        : selected;
    final parts = normalized.split(RegExp(r'[/\\]'));
    final display = parts.lastWhere(
      (p) => p.isNotEmpty,
      orElse: () => normalized,
    );
    return PickedSearchFolder(path: selected, displayName: display);
  }

  @override
  Stream<DeepSearchProgressEvent> deepSearchDirectory({
    required String jobId,
    required String rootDir,
    required String query,
  }) async* {
    await ensureInitialized();
    final stream = frb_search.deepSearchDirectory(
      jobId: jobId,
      rootDir: rootDir,
      query: query,
    );
    await for (final event in stream) {
      yield DeepSearchProgressEvent(
        scannedFiles: event.scannedFiles,
        scannedDirs: event.scannedDirs,
        truncated: event.truncated,
        done: event.done,
        error: event.error,
        hits: [
          for (final h in event.hits)
            DeepSearchHit(
              kind: DeepSearchMatchKind.fromInt(h.kind),
              name: h.name,
              fullPath: h.fullPath,
              parentDir: h.parentDir,
              relativePath: h.relativePath,
              lineNumber: h.lineNumber,
              snippet: h.snippet,
            ),
        ],
      );
    }
  }

  @override
  Future<bool> openFolderLocation({
    required String targetPath,
    required String parentDir,
    required bool isDirectory,
  }) async {
    final folderToOpen = isDirectory ? targetPath : parentDir;
    try {
      if (Platform.isLinux) {
        await Process.start(
          'xdg-open',
          [folderToOpen],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      if (Platform.isMacOS) {
        await Process.start(
          'open',
          isDirectory ? [targetPath] : ['-R', targetPath],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      if (Platform.isWindows) {
        await Process.start(
          'explorer',
          isDirectory ? [targetPath] : ['/select,$targetPath'],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  @override
  Future<DualPlayerSessionInfo> dualPlayerOpen({
    required String sessionId,
    required PickedMediaFile video1,
    required PickedMediaFile video2,
    required int maxWidth,
  }) async {
    await ensureInitialized();
    final p1 = video1.filePath;
    final p2 = video2.filePath;
    if (p1 == null || p1.isEmpty || p2 == null || p2.isEmpty) {
      throw ArgumentError('NativeMediaEngine requires valid video file paths');
    }
    final info = await frb_dual.dualPlayerOpen(
      sessionId: sessionId,
      path1: p1,
      path2: p2,
      maxWidth: maxWidth,
    );
    return DualPlayerSessionInfo(
      duration1Ms: info.duration1Ms,
      duration2Ms: info.duration2Ms,
      maxDurationMs: info.maxDurationMs,
      srcWidth1: info.srcWidth1,
      srcHeight1: info.srcHeight1,
      fps1: info.fps1,
      srcWidth2: info.srcWidth2,
      srcHeight2: info.srcHeight2,
      fps2: info.fps2,
      initialFrame1: _mapDualFrame(info.initialFrame1),
      initialFrame2: _mapDualFrame(info.initialFrame2),
    );
  }

  @override
  Future<DualFramePairResult> dualPlayerSeek({
    required String sessionId,
    required int targetMs,
  }) async {
    await ensureInitialized();
    final pair = await frb_dual.dualPlayerSeek(
      sessionId: sessionId,
      targetMs: targetMs,
    );
    return DualFramePairResult(
      frame1: _mapDualFrame(pair.frame1),
      frame2: _mapDualFrame(pair.frame2),
    );
  }

  @override
  Future<DualFramePairResult> dualPlayerStepNext({
    required String sessionId,
    required int targetMs,
  }) async {
    await ensureInitialized();
    final pair = await frb_dual.dualPlayerStepNext(
      sessionId: sessionId,
      targetMs: targetMs,
    );
    return DualFramePairResult(
      frame1: _mapDualFrame(pair.frame1),
      frame2: _mapDualFrame(pair.frame2),
    );
  }

  @override
  Future<void> dualPlayerClose(String sessionId) async {
    await ensureInitialized();
    await frb_dual.dualPlayerClose(sessionId: sessionId);
  }

  DualFrameSample _mapDualFrame(frb_dual.DualPlayerFrameData f) {
    return DualFrameSample(
      rgbaBytes: f.rgbaBytes,
      width: f.width,
      height: f.height,
      ptsMs: f.ptsMs,
      eof: f.eof,
    );
  }

  @override
  Stream<DuplicateScanProgressEvent> scanDuplicatesDirectory({
    required String jobId,
    required String rootDir,
  }) async* {
    await ensureInitialized();
    final stream = frb_dups.scanDuplicatesDirectory(
      jobId: jobId,
      rootDir: rootDir,
    );
    await for (final event in stream) {
      yield DuplicateScanProgressEvent(
        scannedFiles: event.scannedFiles,
        candidateFiles: event.candidateFiles,
        hashedFiles: event.hashedFiles,
        totalDuplicateFiles: event.totalDuplicateFiles,
        totalWastedBytes: event.totalWastedBytes,
        done: event.done,
        error: event.error,
        groups: [
          for (final g in event.duplicateGroups)
            DuplicateGroup(
              category: DuplicateCategory.fromInt(g.category),
              sizeBytes: g.sizeBytes,
              wastedBytes: g.wastedBytes,
              sha256Prefix: g.sha256Prefix,
              files: [
                for (final f in g.files)
                  DuplicateFileEntry(
                    name: f.name,
                    fullPath: f.fullPath,
                    parentDir: f.parentDir,
                    relativePath: f.relativePath,
                  ),
              ],
            ),
        ],
      );
    }
  }

  @override
  Future<void> deleteDuplicateFile(String fullPath) async {
    await ensureInitialized();
    await frb_dups.deleteFileAtPath(path: fullPath);
  }

  @override
  Future<void> cancelJob(String jobId) async {
    await ensureInitialized();
    await frb.cancelJob(jobId: jobId);
  }

  Future<bool> _canWriteInDirectory(Directory dir) async {
    final probe = File(
      '${dir.path}/.tamyiz_write_probe_${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await probe.writeAsBytes(const <int>[]);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }
}
