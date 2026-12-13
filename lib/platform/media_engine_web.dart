import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:web/web.dart' as web;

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
import 'media_engine.dart';

MediaEngine createPlatformMediaEngine() => WebMediaEngine();

class WebMediaEngine implements MediaEngine {
  web.Worker? _worker;
  final Map<String, _PendingWorkerCall> _pending = {};
  final Map<String, List<web.File>> _pickedWebFolders = {};
  final Set<String> _cancelledSearchJobs = {};
  final Map<String, _WebDualSession> _webDualSessions = {};
  int _seq = 0;

  @override
  Future<void> ensureInitialized() async {
    if (_worker != null) return;
    final worker = web.Worker('workers/tamyiz_ffmpeg_worker.js'.toJS);
    worker.onmessage = ((web.MessageEvent event) {
      _handleWorkerMessage(event.data);
    }).toJS;
    worker.onerror = ((web.ErrorEvent err) {
      final msg = err.message;
      for (final entry in _pending.values.toList()) {
        entry.completeError(StateError('Worker error: $msg'));
      }
      _pending.clear();
    }).toJS;
    _worker = worker;
  }

  void _handleWorkerMessage(JSAny? raw) {
    if (raw == null) return;
    final obj = raw as JSObject;
    final type = (obj.getProperty('type'.toJS) as JSString?)?.toDart;
    final id = (obj.getProperty('id'.toJS) as JSString?)?.toDart;
    if (id == null) return;
    final call = _pending[id];
    if (call == null) return;

    if (type == 'progress') {
      final p = (obj.getProperty('progress'.toJS) as JSNumber?)?.toDartDouble ?? 0;
      call.onProgress?.call(p);
      return;
    }

    _pending.remove(id);
    if (type == 'error') {
      final err = (obj.getProperty('error'.toJS) as JSString?)?.toDart ?? 'Error';
      call.completeError(StateError(err));
      return;
    }

    if (type == 'result') {
      final data = obj.getProperty('data'.toJS) as JSObject?;
      call.complete(data);
    }
  }

  String _nextId() => 'job_${++_seq}_${DateTime.now().microsecondsSinceEpoch}';

  Future<JSObject?> _postAndWait(
    String id,
    JSObject message, {
    void Function(double progress)? onProgress,
  }) async {
    await ensureInitialized();
    final completer = Completer<JSObject?>();
    _pending[id] = _PendingWorkerCall(completer: completer, onProgress: onProgress);
    _worker!.postMessage(message);
    return completer.future;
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
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return null;
    }
    return PickedMediaFile(
      fileName: file.name,
      bytes: bytes,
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
    if (fileBytes == null || fileBytes.isEmpty) {
      throw ArgumentError('WebMediaEngine requires fileBytes');
    }
    final id = _nextId();
    final msg = JSObject()
      ..setProperty('type'.toJS, 'probe'.toJS)
      ..setProperty('id'.toJS, id.toJS)
      ..setProperty('fileName'.toJS, fileName.toJS)
      ..setProperty('bytes'.toJS, fileBytes.toJS);

    final data = await _postAndWait(id, msg);
    if (data == null) {
      throw StateError('Empty probe result from Web Worker');
    }

    final coverBuf = data.getProperty('coverBytes'.toJS);
    Uint8List? coverBytes;
    int coverW = 0;
    int coverH = 0;
    if (coverBuf != null && !coverBuf.isUndefinedOrNull) {
      coverBytes = (coverBuf as JSArrayBuffer).toDart.asUint8List();
      final dims = await _decodeDimensions(coverBytes);
      coverW = dims.$1;
      coverH = dims.$2;
    }

    return CoverMediaInfo(
      fileName: fileName,
      fileBytes: fileBytes,
      formatName: (data.getProperty('formatName'.toJS) as JSString?)?.toDart ?? 'MEDIA',
      isVideo: (data.getProperty('isVideo'.toJS) as JSBoolean?)?.toDart ?? false,
      durationMs: ((data.getProperty('durationMs'.toJS) as JSNumber?)?.toDartInt) ?? 0,
      bitrateKbps: ((data.getProperty('bitrateKbps'.toJS) as JSNumber?)?.toDartInt) ?? 0,
      videoWidth: ((data.getProperty('videoWidth'.toJS) as JSNumber?)?.toDartInt) ?? 0,
      videoHeight: ((data.getProperty('videoHeight'.toJS) as JSNumber?)?.toDartInt) ?? 0,
      title: (data.getProperty('title'.toJS) as JSString?)?.toDart ?? '',
      artist: (data.getProperty('artist'.toJS) as JSString?)?.toDart ?? '',
      album: (data.getProperty('album'.toJS) as JSString?)?.toDart ?? '',
      coverBytes: coverBytes,
      coverWidth: coverW,
      coverHeight: coverH,
      coverMime: (data.getProperty('coverMime'.toJS) as JSString?)?.toDart ?? '',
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
    if (fileBytes == null || fileBytes.isEmpty) {
      throw ArgumentError('WebMediaEngine requires fileBytes');
    }
    final msg = JSObject()
      ..setProperty('type'.toJS, 'captureFrame'.toJS)
      ..setProperty('id'.toJS, jobId.toJS)
      ..setProperty('fileName'.toJS, fileName.toJS)
      ..setProperty('bytes'.toJS, fileBytes.toJS)
      ..setProperty('timestampMs'.toJS, timestampMs.toJS)
      ..setProperty('maxWidth'.toJS, maxWidth.toJS);

    final data = await _postAndWait(jobId, msg);
    if (data == null) {
      throw StateError('Empty frame capture result');
    }
    final buf = data.getProperty('bytes'.toJS) as JSArrayBuffer;
    final bytes = buf.toDart.asUint8List();
    final dims = await _decodeDimensions(bytes);
    return InspectedImageResult(
      bytes: bytes,
      width: dims.$1,
      height: dims.$2,
      mime: (data.getProperty('mime'.toJS) as JSString?)?.toDart ?? 'image/jpeg',
    );
  }

  @override
  Future<InspectedImageResult> inspectCoverImage(Uint8List bytes) async {
    final dims = await _decodeDimensions(bytes);
    var mime = 'image/jpeg';
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      mime = 'image/png';
    }
    return InspectedImageResult(
      bytes: bytes,
      width: dims.$1,
      height: dims.$2,
      mime: mime,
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
  }) {
    final controller = StreamController<CoverSaveProgressEvent>();
    final inputBytes = media.fileBytes;
    if (inputBytes == null || inputBytes.isEmpty) {
      controller.addError(ArgumentError('WebMediaEngine requires fileBytes'));
      controller.close();
      return controller.stream;
    }

    final actionStr = switch (coverAction) {
      CoverPendingAction.keep => 'keep',
      CoverPendingAction.delete => 'delete',
      CoverPendingAction.replace => 'replace',
    };

    final msg = JSObject()
      ..setProperty('type'.toJS, 'save'.toJS)
      ..setProperty('id'.toJS, jobId.toJS)
      ..setProperty('fileName'.toJS, media.fileName.toJS)
      ..setProperty('bytes'.toJS, inputBytes.toJS)
      ..setProperty('title'.toJS, title.toJS)
      ..setProperty('artist'.toJS, artist.toJS)
      ..setProperty('album'.toJS, album.toJS)
      ..setProperty('coverAction'.toJS, actionStr.toJS)
      ..setProperty('coverMime'.toJS, coverMime.toJS);

    if (coverBytes != null && coverBytes.isNotEmpty) {
      msg.setProperty('coverBytes'.toJS, coverBytes.toJS);
    }

    controller.add(const CoverSaveProgressEvent(progress: 0, done: false));
    _postAndWait(
      jobId,
      msg,
      onProgress: (p) {
        if (!controller.isClosed) {
          controller.add(CoverSaveProgressEvent(progress: p, done: false));
        }
      },
    ).then((data) async {
      if (controller.isClosed) return;
      final buf = data?.getProperty('bytes'.toJS) as JSArrayBuffer?;
      if (buf == null) {
        controller.add(const CoverSaveProgressEvent(
          progress: 0,
          done: true,
          error: 'Empty output from Web Worker',
        ));
        await controller.close();
        return;
      }
      final outBytes = buf.toDart.asUint8List();
      await FilePicker.saveFile(
        fileName: media.fileName,
        bytes: outBytes,
      );
      controller.add(CoverSaveProgressEvent(
        progress: 1.0,
        done: true,
        outputBytes: outBytes,
      ));
      await controller.close();
    }).catchError((Object err) async {
      if (!controller.isClosed) {
        controller.add(CoverSaveProgressEvent(
          progress: 0,
          done: true,
          error: err.toString(),
        ));
        await controller.close();
      }
    });

    return controller.stream;
  }

  @override
  Stream<LaqtatExtractProgressEvent> extractLaqtatFrames({
    required String jobId,
    required PickedMediaFile video,
    required int count,
    required bool highQuality,
    required int seed,
  }) {
    final controller = StreamController<LaqtatExtractProgressEvent>();
    final bytes = video.bytes;
    if (bytes == null || bytes.isEmpty) {
      controller.addError(ArgumentError('WebMediaEngine requires fileBytes'));
      controller.close();
      return controller.stream;
    }

    final msg = JSObject()
      ..setProperty('type'.toJS, 'extractLaqtat'.toJS)
      ..setProperty('id'.toJS, jobId.toJS)
      ..setProperty('fileName'.toJS, video.fileName.toJS)
      ..setProperty('bytes'.toJS, bytes.toJS)
      ..setProperty('count'.toJS, count.toJS)
      ..setProperty('highQuality'.toJS, highQuality.toJS)
      ..setProperty('seed'.toJS, seed.toJS);

    controller.add(const LaqtatExtractProgressEvent(progress: 0, done: false));
    _postAndWait(
      jobId,
      msg,
      onProgress: (p) {
        if (!controller.isClosed) {
          controller.add(LaqtatExtractProgressEvent(progress: p, done: false));
        }
      },
    ).then((data) async {
      if (controller.isClosed || data == null) return;
      final durationMs =
          ((data.getProperty('durationMs'.toJS) as JSNumber?)?.toDartInt) ?? 0;
      final videoWidth =
          ((data.getProperty('videoWidth'.toJS) as JSNumber?)?.toDartInt) ?? 0;
      final videoHeight =
          ((data.getProperty('videoHeight'.toJS) as JSNumber?)?.toDartInt) ?? 0;
      final rawFrames =
          (data.getProperty('frames'.toJS) as JSArray<JSObject>).toDart;

      final frames = <LaqtatFrameTile>[];
      for (final f in rawFrames) {
        final tsMs =
            ((f.getProperty('timestampMs'.toJS) as JSNumber?)?.toDartInt) ?? 0;
        final tileBytes =
            (f.getProperty('bytes'.toJS) as JSArrayBuffer).toDart.asUint8List();
        final dims = await _decodeDimensions(tileBytes);
        frames.add(
          LaqtatFrameTile(
            timestampMs: tsMs,
            timestampLabel: formatLaqtatTimestamp(tsMs),
            jpegBytes: tileBytes,
            width: dims.$1,
            height: dims.$2,
          ),
        );
      }

      controller.add(
        LaqtatExtractProgressEvent(
          progress: 1.0,
          done: true,
          result: LaqtatProjectResult(
            fileName: video.fileName,
            fileBytes: bytes,
            durationMs: durationMs,
            videoWidth: videoWidth,
            videoHeight: videoHeight,
            frames: frames,
          ),
        ),
      );
      await controller.close();
    }).catchError((Object err) async {
      if (!controller.isClosed) {
        controller.add(
          LaqtatExtractProgressEvent(
            progress: 0,
            done: true,
            error: err.toString(),
          ),
        );
        await controller.close();
      }
    });

    return controller.stream;
  }

  @override
  Future<Uint8List> exportLaqtatSheet({
    required List<LaqtatFrameTile> frames,
    required bool isPng,
  }) async {
    if (frames.isEmpty) {
      throw StateError('No frames to export');
    }
    final decoded = <ui.Image>[];
    for (final f in frames) {
      final codec = await ui.instantiateImageCodec(f.jpegBytes);
      final frame = await codec.getNextFrame();
      decoded.add(frame.image);
      codec.dispose();
    }

    try {
      final tileW = decoded.first.width.toDouble();
      final tileH = decoded.first.height.toDouble();
      final cols = frames.length <= 4 ? 2 : 4;
      final rows = (frames.length + cols - 1) ~/ cols;
      final pad = (tileW / 48).clamp(8.0, 28.0);
      final gap = (tileW / 64).clamp(6.0, 20.0);
      final canvasW = (pad * 2 + cols * tileW + (cols - 1) * gap).ceil();
      final canvasH = (pad * 2 + rows * tileH + (rows - 1) * gap).ceil();

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, canvasW.toDouble(), canvasH.toDouble()),
        ui.Paint()..color = const ui.Color(0xFF232627),
      );

      final paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
      for (var i = 0; i < decoded.length; i++) {
        final col = i % cols;
        final row = i ~/ cols;
        final x0 = pad + col * (tileW + gap);
        final y0 = pad + row * (tileH + gap);
        final srcRect = ui.Rect.fromLTWH(
          0,
          0,
          decoded[i].width.toDouble(),
          decoded[i].height.toDouble(),
        );
        final dstRect = ui.Rect.fromLTWH(x0, y0, tileW, tileH);
        canvas.drawImageRect(decoded[i], srcRect, dstRect, paint);

        final pb = ui.ParagraphBuilder(
          ui.ParagraphStyle(fontSize: (tileW / 32).clamp(11.0, 22.0)),
        )
          ..pushStyle(ui.TextStyle(color: const ui.Color(0xFFE8E8EA)))
          ..addText(frames[i].timestampLabel);
        final paragraph = pb.build()
          ..layout(ui.ParagraphConstraints(width: tileW));
        final tw = paragraph.maxIntrinsicWidth + 12;
        final th = paragraph.height + 6;
        final bx = x0 + tileW - tw - 8;
        final by = y0 + tileH - th - 8;
        canvas.drawRRect(
          ui.RRect.fromRectAndRadius(
            ui.Rect.fromLTWH(bx, by, tw, th),
            const ui.Radius.circular(4),
          ),
          ui.Paint()..color = const ui.Color(0xD916171A),
        );
        canvas.drawParagraph(paragraph, ui.Offset(bx + 6, by + 3));
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(canvasW, canvasH);
      picture.dispose();

      if (isPng) {
        final bd = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return bd!.buffer.asUint8List();
      }

      final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      final htmlCanvas = web.HTMLCanvasElement()
        ..width = canvasW
        ..height = canvasH;
      final ctx = htmlCanvas.getContext('2d')! as web.CanvasRenderingContext2D;
      final imgData = web.ImageData(
        rgba!.buffer.asUint8ClampedList().toJS,
        canvasW,
        canvasH.toJS,
      );
      ctx.putImageData(imgData, 0, 0);
      final completer = Completer<Uint8List>();
      htmlCanvas.toBlob(
        ((web.Blob? blob) async {
          if (blob == null) {
            completer.completeError(StateError('Failed to encode JPEG'));
            return;
          }
          final ab = await blob.arrayBuffer().toDart;
          completer.complete(ab.toDart.asUint8List());
        }).toJS,
        'image/jpeg',
        0.92.toJS,
      );
      return await completer.future;
    } finally {
      for (final img in decoded) {
        img.dispose();
      }
    }
  }

  @override
  Future<CompareVideoSlot> probeVideoForCompare(PickedMediaFile file) async {
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw ArgumentError('WebMediaEngine requires fileBytes');
    }
    final id = _nextId();
    final msg = JSObject()
      ..setProperty('type'.toJS, 'probeCompareVideo'.toJS)
      ..setProperty('id'.toJS, id.toJS)
      ..setProperty('fileName'.toJS, file.fileName.toJS)
      ..setProperty('bytes'.toJS, bytes.toJS);

    final data = await _postAndWait(id, msg);
    if (data == null) {
      throw StateError('Empty probe result from Web Worker');
    }
    return CompareVideoSlot(
      file: file,
      codecName:
          (data.getProperty('codecName'.toJS) as JSString?)?.toDart ?? 'VIDEO',
      width: ((data.getProperty('width'.toJS) as JSNumber?)?.toDartInt) ?? 0,
      height: ((data.getProperty('height'.toJS) as JSNumber?)?.toDartInt) ?? 0,
      fps: ((data.getProperty('fps'.toJS) as JSNumber?)?.toDartDouble) ?? 0.0,
      bitrateKbps:
          ((data.getProperty('bitrateKbps'.toJS) as JSNumber?)?.toDartInt) ?? 0,
      durationMs:
          ((data.getProperty('durationMs'.toJS) as JSNumber?)?.toDartInt) ?? 0,
      fileSizeBytes:
          ((data.getProperty('fileSizeBytes'.toJS) as JSNumber?)?.toDartInt) ??
              bytes.length,
    );
  }

  @override
  Stream<CompareProgressEvent> analyzeVideoComparison({
    required String jobId,
    required CompareVideoSlot video1,
    required CompareVideoSlot video2,
    required int sampleCount,
  }) {
    final controller = StreamController<CompareProgressEvent>();
    final bytes1 = video1.file.bytes;
    final bytes2 = video2.file.bytes;
    if (bytes1 == null || bytes2 == null) {
      controller.addError(ArgumentError('WebMediaEngine requires fileBytes'));
      controller.close();
      return controller.stream;
    }

    () async {
      try {
        final dur = math.min(
          video1.durationMs > 0 ? video1.durationMs : video2.durationMs,
          video2.durationMs > 0 ? video2.durationMs : video1.durationMs,
        );
        final step = dur > 0 ? dur / (sampleCount + 1) : 0.0;
        final timestamps = List<int>.generate(
          sampleCount,
          (i) => dur > 0
              ? (step * (i + 1)).round().clamp(0, math.max(0, dur - 50))
              : 0,
        );

        controller.add(
          const CompareProgressEvent(
            progress: 0.05,
            stageLabel: 'جاري فحص لقطات الفيديو 1...',
            done: false,
          ),
        );

        final msg1 = JSObject()
          ..setProperty('type'.toJS, 'sampleCompare'.toJS)
          ..setProperty('id'.toJS, '${jobId}_v1'.toJS)
          ..setProperty('fileName'.toJS, video1.file.fileName.toJS)
          ..setProperty('bytes'.toJS, bytes1.toJS)
          ..setProperty(
            'timestampsMs'.toJS,
            [for (final t in timestamps) t.toJS].toJS,
          )
          ..setProperty('previewMaxWidth'.toJS, 1280.toJS);

        final res1 = await _postAndWait(
          '${jobId}_v1',
          msg1,
          onProgress: (p) {
            if (!controller.isClosed) {
              controller.add(
                CompareProgressEvent(
                  progress: 0.05 + p * 0.40,
                  stageLabel: 'جاري فحص لقطات الفيديو 1...',
                  done: false,
                ),
              );
            }
          },
        );

        controller.add(
          const CompareProgressEvent(
            progress: 0.45,
            stageLabel: 'جاري فحص لقطات الفيديو 2...',
            done: false,
          ),
        );

        final msg2 = JSObject()
          ..setProperty('type'.toJS, 'sampleCompare'.toJS)
          ..setProperty('id'.toJS, '${jobId}_v2'.toJS)
          ..setProperty('fileName'.toJS, video2.file.fileName.toJS)
          ..setProperty('bytes'.toJS, bytes2.toJS)
          ..setProperty(
            'timestampsMs'.toJS,
            [for (final t in timestamps) t.toJS].toJS,
          )
          ..setProperty('previewMaxWidth'.toJS, 1280.toJS);

        final res2 = await _postAndWait(
          '${jobId}_v2',
          msg2,
          onProgress: (p) {
            if (!controller.isClosed) {
              controller.add(
                CompareProgressEvent(
                  progress: 0.45 + p * 0.40,
                  stageLabel: 'جاري فحص لقطات الفيديو 2...',
                  done: false,
                ),
              );
            }
          },
        );

        if (controller.isClosed || res1 == null || res2 == null) return;
        controller.add(
          const CompareProgressEvent(
            progress: 0.88,
            stageLabel: 'جاري حساب الحدة والتكتل والدقة الفعلية...',
            done: false,
          ),
        );

        final raw1 =
            (res1.getProperty('samples'.toJS) as JSArray<JSObject>).toDart;
        final raw2 =
            (res2.getProperty('samples'.toJS) as JSArray<JSObject>).toDart;
        final n = math.min(raw1.length, raw2.length);

        final frames = <CompareFrameItem>[];
        double s1Sum = 0, s2Sum = 0, b1Sum = 0, b2Sum = 0, sc1Sum = 0, sc2Sum = 0;
        int wins1 = 0, wins2 = 0;

        for (var i = 0; i < n; i++) {
          final prev1 = (raw1[i].getProperty('previewBytes'.toJS) as JSArrayBuffer)
              .toDart
              .asUint8List();
          final prev2 = (raw2[i].getProperty('previewBytes'.toJS) as JSArrayBuffer)
              .toDart
              .asUint8List();
          final gray1Png =
              (raw1[i].getProperty('grayPngBytes'.toJS) as JSArrayBuffer)
                  .toDart
                  .asUint8List();
          final gray2Png =
              (raw2[i].getProperty('grayPngBytes'.toJS) as JSArrayBuffer)
                  .toDart
                  .asUint8List();

          final luma1 = await _decodeLumaFromPng(gray1Png);
          final luma2 = await _decodeLumaFromPng(gray2Png);
          final m1 = _analyzeLuma(luma1.$1, luma1.$2, luma1.$3);
          final m2 = _analyzeLuma(luma2.$1, luma2.$2, luma2.$3);

          s1Sum += m1.$1;
          s2Sum += m2.$1;
          b1Sum += m1.$2;
          b2Sum += m2.$2;
          sc1Sum += m1.$3;
          sc2Sum += m2.$3;

          final fs1 = (m1.$1 * (luma1.$3 * m1.$3 / 720.0).clamp(0.25, 3.0)) /
              math.max(0.05, m1.$2 - 0.95);
          final fs2 = (m2.$1 * (luma2.$3 * m2.$3 / 720.0).clamp(0.25, 3.0)) /
              math.max(0.05, m2.$2 - 0.95);
          var fw = 0;
          if (fs1 > fs2 * 1.03) {
            fw = 1;
            wins1++;
          } else if (fs2 > fs1 * 1.03) {
            fw = 2;
            wins2++;
          }

          final heatmap = await _buildHeatmapPng(
            luma1.$1,
            luma1.$2,
            luma1.$3,
            luma2.$1,
            luma2.$2,
            luma2.$3,
          );

          frames.add(
            CompareFrameItem(
              timestampMs: timestamps[i],
              timestampLabel: formatCompareTimestamp(timestamps[i]),
              frame1Bytes: prev1,
              frame2Bytes: prev2,
              heatmapBytes: heatmap,
              sharpness1: m1.$1,
              sharpness2: m2.$1,
              blockiness1: m1.$2,
              blockiness2: m2.$2,
              winner: fw,
            ),
          );
        }

        final denom = math.max(1, n);
        final avgS1 = s1Sum / denom;
        final avgS2 = s2Sum / denom;
        final avgB1 = b1Sum / denom;
        final avgB2 = b2Sum / denom;
        final eff1 = _resolveEffectiveHeight(video1.height, sc1Sum / denom);
        final eff2 = _resolveEffectiveHeight(video2.height, sc2Sum / denom);

        final summary = _buildWebVerdict(
          video1,
          video2,
          avgS1,
          avgS2,
          avgB1,
          avgB2,
          eff1.$1,
          eff2.$1,
          eff1.$2,
          eff2.$2,
          wins1,
          wins2,
          n,
        );

        controller.add(
          CompareProgressEvent(
            progress: 1.0,
            stageLabel: 'اكتملت المقارنة',
            done: true,
            report: CompareReport(
              video1Codec: video1.codecName,
              video1Width: video1.width,
              video1Height: video1.height,
              video1Fps: video1.fps,
              video1BitrateKbps: video1.bitrateKbps,
              video2Codec: video2.codecName,
              video2Width: video2.width,
              video2Height: video2.height,
              video2Fps: video2.fps,
              video2BitrateKbps: video2.bitrateKbps,
              winner: summary.$1,
              confidenceLabel: summary.$2,
              winCountVideo1: wins1,
              winCountVideo2: wins2,
              totalFrames: n,
              reasons: summary.$3,
              sharpness1: avgS1,
              sharpness2: avgS2,
              blockiness1: avgB1,
              blockiness2: avgB2,
              effectiveHeight1: eff1.$1,
              effectiveHeight2: eff2.$1,
              upscaled1: eff1.$2,
              upscaled2: eff2.$2,
              frames: frames,
            ),
          ),
        );
        await controller.close();
      } catch (e) {
        if (!controller.isClosed) {
          controller.add(
            CompareProgressEvent(
              progress: 0,
              stageLabel: '',
              done: true,
              error: e.toString(),
            ),
          );
          await controller.close();
        }
      }
    }();

    return controller.stream;
  }

  @override
  Future<bool> saveExportedBytes({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async {
    await FilePicker.saveFile(
      fileName: suggestedFileName,
      bytes: bytes,
    );
    return true;
  }

  @override
  Future<void> cancelJob(String jobId) async {
    _cancelledSearchJobs.add(jobId);
    final worker = _worker;
    if (worker == null) return;
    for (final suffix in ['', '_v1', '_v2']) {
      final msg = JSObject()
        ..setProperty('type'.toJS, 'cancel'.toJS)
        ..setProperty('id'.toJS, '$jobId$suffix'.toJS);
      worker.postMessage(msg);
    }
  }

  Future<(Uint8List, int, int)> _decodeLumaFromPng(Uint8List pngBytes) async {
    final codec = await ui.instantiateImageCodec(pngBytes);
    final frame = await codec.getNextFrame();
    final w = frame.image.width;
    final h = frame.image.height;
    final bd = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    codec.dispose();
    final rgba = bd!.buffer.asUint8List();
    final luma = Uint8List(w * h);
    for (var i = 0; i < luma.length; i++) {
      luma[i] = rgba[i * 4];
    }
    return (luma, w, h);
  }

  (double, double, double) _analyzeLuma(Uint8List luma, int w, int h) {
    if (w < 16 || h < 16) return (0.0, 1.0, 1.0);
    var lapSum = 0;
    var lapCnt = 0;
    for (var y = 1; y < h - 1; y++) {
      final row = y * w;
      for (var x = 1; x < w - 1; x++) {
        final c = luma[row + x];
        final lap = (4 * c -
                luma[row + x - 1] -
                luma[row + x + 1] -
                luma[row - w + x] -
                luma[row + w + x])
            .abs();
        lapSum += lap;
        lapCnt++;
      }
    }
    final sharp = lapCnt > 0 ? (lapSum / lapCnt) * 12.0 : 0.0;

    var bhS = 0, bhC = 0, ihS = 0, ihC = 0;
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 1; x < w; x++) {
        final d = (luma[row + x] - luma[row + x - 1]).abs();
        if (x % 8 == 0) {
          bhS += d;
          bhC++;
        } else {
          ihS += d;
          ihC++;
        }
      }
    }
    var bvS = 0, bvC = 0, ivS = 0, ivC = 0;
    for (var y = 1; y < h; y++) {
      final row = y * w;
      final prev = (y - 1) * w;
      for (var x = 0; x < w; x++) {
        final d = (luma[row + x] - luma[prev + x]).abs();
        if (y % 8 == 0) {
          bvS += d;
          bvC++;
        } else {
          ivS += d;
          ivC++;
        }
      }
    }
    final bh = bhC > 0 ? bhS / bhC : 0.0;
    final ih = ihC > 0 ? math.max(0.5, ihS / ihC) : 1.0;
    final bv = bvC > 0 ? bvS / bvC : 0.0;
    final iv = ivC > 0 ? math.max(0.5, ivS / ivC) : 1.0;
    final blockiness = ((bh / ih) + (bv / iv)) * 0.5;

    var d1Sum = 0.0;
    var d2Sum = 0.0;
    for (var y = 2; y < h - 2; y++) {
      if (y % 8 == 0 || (y + 1) % 8 == 0 || (y - 1) % 8 == 0) continue;
      final row = y * w;
      for (var x = 2; x < w - 2; x++) {
        if (x % 8 == 0 || (x + 1) % 8 == 0 || (x - 1) % 8 == 0) continue;
        final gx2 = (luma[row + x + 2] - luma[row + x - 2]).abs();
        final gy2 = (luma[(y + 2) * w + x] - luma[(y - 2) * w + x]).abs();
        if (gx2 + gy2 > 20) {
          final c = luma[row + x];
          final c1 = (luma[row + x - 1] - 2 * c + luma[row + x + 1]).abs() +
              (luma[(y - 1) * w + x] - 2 * c + luma[(y + 1) * w + x]).abs();
          final c2 = (luma[row + x - 2] - 2 * c + luma[row + x + 2]).abs() +
              (luma[(y - 2) * w + x] - 2 * c + luma[(y + 2) * w + x]).abs();
          d1Sum += c1;
          d2Sum += c2;
        }
      }
    }
    final effScale = d2Sum > 1000.0
        ? math.sqrt((d1Sum / d2Sum) / 0.46).clamp(0.35, 1.0)
        : 1.0;
    return (sharp, blockiness, effScale);
  }

  (int, bool) _resolveEffectiveHeight(int nominalHeight, double avgScale) {
    if (nominalHeight <= 0) return (0, false);
    if (avgScale >= 0.88) return (nominalHeight, false);
    final raw = (nominalHeight * avgScale).round();
    const tiers = [240, 360, 480, 540, 720, 900, 1080, 1440, 2160];
    var bestTier = raw;
    var bestDist = 1 << 30;
    for (final t in tiers) {
      if (t < nominalHeight) {
        final d = (raw - t).abs();
        if (d < bestDist) {
          bestDist = d;
          bestTier = t;
        }
      }
    }
    final chosen = bestDist <= 75 ? bestTier : (raw ~/ 10) * 10;
    return (math.max(144, chosen), chosen < nominalHeight - 40);
  }

  (int, String, List<String>) _buildWebVerdict(
    CompareVideoSlot v1,
    CompareVideoSlot v2,
    double sharp1,
    double sharp2,
    double block1,
    double block2,
    int effH1,
    int effH2,
    bool up1,
    bool up2,
    int wins1,
    int wins2,
    int n,
  ) {
    final sMax = math.max(1.0, math.max(sharp1, sharp2));
    final invB1 = 1.0 / math.max(0.8, block1);
    final invB2 = 1.0 / math.max(0.8, block2);
    final bMax = math.max(invB1, invB2);
    final rMax = math.max(1.0, math.max(effH1, effH2).toDouble());
    final brMax = math.max(1.0, math.max(v1.bitrateKbps, v2.bitrateKbps).toDouble());

    final t1 = 0.35 * (sharp1 / sMax) +
        0.25 * (invB1 / bMax) +
        0.25 * (effH1 / rMax) +
        0.15 * (v1.bitrateKbps / brMax);
    final t2 = 0.35 * (sharp2 / sMax) +
        0.25 * (invB2 / bMax) +
        0.25 * (effH2 / rMax) +
        0.15 * (v2.bitrateKbps / brMax);
    final diff = (t1 - t2).abs();
    final winner =
        (diff < 0.025 && (wins1 - wins2).abs() <= 1) ? 0 : (t1 > t2 ? 1 : 2);
    final winF = winner == 1 ? wins1 : (winner == 2 ? wins2 : math.max(wins1, wins2));
    final winFrac = n > 0 ? winF / n : 0.0;
    final conf = winner == 0
        ? 'نتيجة متقاربة'
        : (diff >= 0.12 || winFrac >= 0.75)
            ? 'ثقة عالية'
            : (diff >= 0.05 || winFrac >= 0.55)
                ? 'ثقة متوسطة'
                : 'فارق بسيط';

    final reasons = <String>[
      if (winner == 2 && up1 && !up2)
        'دقة حقيقية ${effH2}p، والفيديو 1 مكبّر من ~${effH1}p'
      else if (winner == 1 && up2 && !up1)
        'دقة حقيقية ${effH1}p، والفيديو 2 مكبّر من ~${effH2}p'
      else if (effH1 != effH2)
        'الدقة الفعلية للفيديو ${effH2 > effH1 ? 2 : 1} أعلى (${math.max(effH1, effH2)}p مقابل ${math.min(effH1, effH2)}p)'
      else
        'تطابق الدقة الفعلية عند ${effH1}p',
      if (sharp1 > 0.1 && sharp2 > 0.1)
        sharp2 >= sharp1
            ? 'الحدة أعلى بنسبة ${(((sharp2 - sharp1) / sharp1) * 100).round()}% (${sharp2.round()} مقابل ${sharp1.round()})'
            : 'الحدة أعلى بنسبة ${(((sharp1 - sharp2) / sharp2) * 100).round()}% (${sharp1.round()} مقابل ${sharp2.round()})'
      else
        'الحدة متقاربة في اللقطات المفحوصة',
      if ((block1 - block2).abs() >= 0.03)
        block2 < block1
            ? 'تكتل الضغط أقل في الفيديو 2 (${block2.toStringAsFixed(2)} مقابل ${block1.toStringAsFixed(2)})'
            : 'تكتل الضغط أقل في الفيديو 1 (${block1.toStringAsFixed(2)} مقابل ${block2.toStringAsFixed(2)})'
      else
        'معدل البت ${(v1.bitrateKbps / 1000).toStringAsFixed(1)} Mbps مقابل ${(v2.bitrateKbps / 1000).toStringAsFixed(1)} Mbps',
    ];
    return (winner, conf, reasons);
  }

  Future<Uint8List> _buildHeatmapPng(
    Uint8List l1,
    int w1,
    int h1,
    Uint8List l2,
    int w2,
    int h2,
  ) async {
    final tw = math.min(960, math.max(w1, w2));
    final th = math.min(540, math.max(h1, h2));
    final rgba = Uint8List(tw * th * 4);
    for (var y = 0; y < th; y++) {
      final y1 = (y * h1) ~/ th;
      final y2 = (y * h2) ~/ th;
      for (var x = 0; x < tw; x++) {
        final x1 = (x * w1) ~/ tw;
        final x2 = (x * w2) ~/ tw;
        final d = ((l1[y1 * w1 + x1] - l2[y2 * w2 + x2]).abs() * 4).clamp(0, 255);
        final idx = (y * tw + x) * 4;
        final t = d / 255.0;
        if (t < 0.15) {
          rgba[idx] = 28;
          rgba[idx + 1] = 32;
          rgba[idx + 2] = 41;
        } else if (t < 0.45) {
          final u = (t - 0.15) / 0.30;
          rgba[idx] = (28 + u * 83).round();
          rgba[idx + 1] = (32 + u * 136).round();
          rgba[idx + 2] = (41 + u * 214).round();
        } else if (t < 0.75) {
          final u = (t - 0.45) / 0.30;
          rgba[idx] = (111 + u * 144).round();
          rgba[idx + 1] = (168 - u * 6).round();
          rgba[idx + 2] = (255 - u * 179).round();
        } else {
          final u = (t - 0.75) / 0.25;
          rgba[idx] = 255;
          rgba[idx + 1] = (162 - u * 84).round();
          rgba[idx + 2] = 77;
        }
        rgba[idx + 3] = 255;
      }
    }
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      tw,
      th,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    final img = await completer.future;
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return bd!.buffer.asUint8List();
  }

    Future<(int, int)> _decodeDimensions(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final w = frame.image.width;
      final h = frame.image.height;
      frame.image.dispose();
      codec.dispose();
      return (w, h);
    } catch (_) {
      return (0, 0);
    }
  }

  @override
  Future<PickedSearchFolder?> pickSearchFolder() async {
    final completer = Completer<PickedSearchFolder?>();
    final input =
        web.document.createElement('input') as web.HTMLInputElement;
    input.type = 'file';
    input.multiple = true;
    input.setAttribute('webkitdirectory', '');
    input.setAttribute('directory', '');
    input.style.display = 'none';

    void finish(PickedSearchFolder? folder) {
      input.remove();
      if (!completer.isCompleted) {
        completer.complete(folder);
      }
    }

    input.onchange = ((web.Event _) {
      final fileList = input.files;
      if (fileList == null || fileList.length == 0) {
        finish(null);
        return;
      }
      final files = <web.File>[];
      var rootName = 'Folder';
      for (var i = 0; i < fileList.length; i++) {
        final f = fileList.item(i);
        if (f != null) {
          files.add(f);
          if (i == 0 && f.webkitRelativePath.contains('/')) {
            rootName = f.webkitRelativePath.split('/').first;
          }
        }
      }
      final token = 'web-folder://${++_seq}/$rootName';
      _pickedWebFolders[token] = files;
      finish(PickedSearchFolder(path: token, displayName: rootName));
    }).toJS;

    input.oncancel = ((web.Event _) {
      finish(null);
    }).toJS;

    web.document.body?.append(input);
    input.click();
    return completer.future;
  }

  @override
  Stream<DeepSearchProgressEvent> deepSearchDirectory({
    required String jobId,
    required String rootDir,
    required String query,
  }) async* {
    _cancelledSearchJobs.remove(jobId);
    final files = _pickedWebFolders[rootDir] ?? const <web.File>[];
    final normQuery = normalizeDeepSearchText(query.trim());
    if (normQuery.isEmpty) {
      yield const DeepSearchProgressEvent(
        scannedFiles: 0,
        scannedDirs: 0,
        hits: [],
        truncated: false,
        done: true,
      );
      return;
    }

    final seenDirs = <String>{};
    final hits = <DeepSearchHit>[];
    var scannedFiles = 0;
    var truncated = false;

    for (final file in files) {
      if (_cancelledSearchJobs.contains(jobId)) {
        _cancelledSearchJobs.remove(jobId);
        yield DeepSearchProgressEvent(
          scannedFiles: scannedFiles,
          scannedDirs: seenDirs.length,
          hits: List.unmodifiable(hits),
          truncated: truncated,
          done: true,
          error: 'CANCELLED',
        );
        return;
      }

      final rel = file.webkitRelativePath.isNotEmpty
          ? file.webkitRelativePath
          : file.name;
      final parts = rel.split('/');
      if (parts.length > 2) {
        for (var i = 1; i < parts.length - 1; i++) {
          final dirRel = './${parts.sublist(1, i + 1).join('/')}';
          if (seenDirs.add(dirRel)) {
            final dirName = parts[i];
            if (normalizeDeepSearchText(dirName).contains(normQuery)) {
              if (hits.length < 500) {
                hits.add(
                  DeepSearchHit(
                    kind: DeepSearchMatchKind.folder,
                    name: dirName,
                    fullPath: dirRel,
                    parentDir: parts.sublist(0, i).join('/'),
                    relativePath: dirRel,
                    lineNumber: 0,
                    snippet: '',
                  ),
                );
              } else {
                truncated = true;
              }
            }
          }
        }
      }

      scannedFiles++;
      final relDisplay =
          parts.length > 1 ? './${parts.sublist(1).join('/')}' : './${file.name}';
      final parentDisplay =
          parts.length > 1 ? parts.sublist(0, parts.length - 1).join('/') : '/';

      if (normalizeDeepSearchText(file.name).contains(normQuery)) {
        if (hits.length < 500) {
          hits.add(
            DeepSearchHit(
              kind: DeepSearchMatchKind.fileName,
              name: file.name,
              fullPath: relDisplay,
              parentDir: parentDisplay,
              relativePath: relDisplay,
              lineNumber: 0,
              snippet: '',
            ),
          );
        } else {
          truncated = true;
        }
      }

      if (hits.length < 500 && file.size <= 4 * 1024 * 1024) {
        try {
          final ab = await file.arrayBuffer().toDart;
          final bytes = ab.toDart.asUint8List();
          final text = utf8.decode(bytes, allowMalformed: true);
          var perFile = 0;
          var lineNo = 0;
          for (final line in const LineSplitter().convert(text)) {
            lineNo++;
            final trimmed = line.trim();
            if (trimmed.isEmpty) continue;
            if (normalizeDeepSearchText(trimmed).contains(normQuery)) {
              final snippet = trimmed.length <= 140
                  ? trimmed
                  : '${trimmed.substring(0, 140)}...';
              hits.add(
                DeepSearchHit(
                  kind: DeepSearchMatchKind.fileContent,
                  name: file.name,
                  fullPath: relDisplay,
                  parentDir: parentDisplay,
                  relativePath: relDisplay,
                  lineNumber: lineNo,
                  snippet: snippet,
                ),
              );
              perFile++;
              if (perFile >= 3 || hits.length >= 500) break;
            }
          }
        } catch (_) {}
      }

      if (scannedFiles % 20 == 0) {
        yield DeepSearchProgressEvent(
          scannedFiles: scannedFiles,
          scannedDirs: seenDirs.length,
          hits: List.unmodifiable(hits),
          truncated: truncated,
          done: false,
        );
      }
    }

    yield DeepSearchProgressEvent(
      scannedFiles: scannedFiles,
      scannedDirs: seenDirs.length,
      hits: List.unmodifiable(hits),
      truncated: truncated,
      done: true,
    );
  }

  @override
  Future<bool> openFolderLocation({
    required String targetPath,
    required String parentDir,
    required bool isDirectory,
  }) async {
    return false;
  }

  @override
  Future<DualPlayerSessionInfo> dualPlayerOpen({
    required String sessionId,
    required PickedMediaFile video1,
    required PickedMediaFile video2,
    required int maxWidth,
  }) async {
    final b1 = video1.bytes;
    final b2 = video2.bytes;
    if (b1 == null || b2 == null) {
      throw ArgumentError('WebMediaEngine requires video bytes');
    }

    await dualPlayerClose(sessionId);
    final deck1 = await _WebVideoDeck.open(b1, maxWidth);
    final deck2 = await _WebVideoDeck.open(b2, maxWidth);
    final session = _WebDualSession(deck1: deck1, deck2: deck2);
    _webDualSessions[sessionId] = session;

    final f1 = await deck1.captureAtMs(0);
    final f2 = await deck2.captureAtMs(0);

    return DualPlayerSessionInfo(
      duration1Ms: deck1.durationMs,
      duration2Ms: deck2.durationMs,
      maxDurationMs: math.max(deck1.durationMs, deck2.durationMs),
      srcWidth1: deck1.srcWidth,
      srcHeight1: deck1.srcHeight,
      fps1: 30,
      srcWidth2: deck2.srcWidth,
      srcHeight2: deck2.srcHeight,
      fps2: 30,
      initialFrame1: f1,
      initialFrame2: f2,
    );
  }

  @override
  Future<DualFramePairResult> dualPlayerSeek({
    required String sessionId,
    required int targetMs,
  }) async {
    final session = _webDualSessions[sessionId];
    if (session == null) {
      throw StateError('Dual player session not found');
    }
    final results = await Future.wait([
      session.deck1.captureAtMs(targetMs),
      session.deck2.captureAtMs(targetMs),
    ]);
    return DualFramePairResult(frame1: results[0], frame2: results[1]);
  }

  @override
  Future<DualFramePairResult> dualPlayerStepNext({
    required String sessionId,
    required int targetMs,
  }) =>
      dualPlayerSeek(sessionId: sessionId, targetMs: targetMs);

  @override
  Future<void> dualPlayerClose(String sessionId) async {
    final removed = _webDualSessions.remove(sessionId);
    removed?.dispose();
  }

  @override
  Stream<DuplicateScanProgressEvent> scanDuplicatesDirectory({
    required String jobId,
    required String rootDir,
  }) async* {
    _cancelledSearchJobs.remove(jobId);
    final files = _pickedWebFolders[rootDir] ?? const <web.File>[];
    final bySize = <int, List<web.File>>{};
    var scanned = 0;

    for (final f in files) {
      if (_cancelledSearchJobs.contains(jobId)) {
        _cancelledSearchJobs.remove(jobId);
        yield DuplicateScanProgressEvent(
          scannedFiles: scanned,
          candidateFiles: 0,
          hashedFiles: 0,
          groups: const [],
          totalDuplicateFiles: 0,
          totalWastedBytes: 0,
          done: true,
          error: 'CANCELLED',
        );
        return;
      }
      scanned++;
      if (f.size > 0) {
        bySize.putIfAbsent(f.size, () => []).add(f);
      }
    }

    final candidates = bySize.values.where((l) => l.length >= 2).toList();
    final totalCand = candidates.fold<int>(0, (s, l) => s + l.length);
    var hashed = 0;
    final groups = <DuplicateGroup>[];

    for (final bucket in candidates) {
      final byHash = <String, List<web.File>>{};
      for (final f in bucket) {
        if (_cancelledSearchJobs.contains(jobId)) {
          _cancelledSearchJobs.remove(jobId);
          yield DuplicateScanProgressEvent(
            scannedFiles: scanned,
            candidateFiles: totalCand,
            hashedFiles: hashed,
            groups: List.unmodifiable(groups),
            totalDuplicateFiles: groups.fold(0, (s, g) => s + g.files.length - 1),
            totalWastedBytes: groups.fold(0, (s, g) => s + g.wastedBytes),
            done: true,
            error: 'CANCELLED',
          );
          return;
        }
        final ab = await f.arrayBuffer().toDart;
        final digest = (await web.window.crypto.subtle
            .digest('SHA-256'.toJS, ab)
            .toDart) as JSArrayBuffer;
        final digestBytes = digest.toDart.asUint8List();
        final hex = digestBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
        byHash.putIfAbsent(hex, () => []).add(f);
        hashed++;
      }

      for (final entry in byHash.entries) {
        if (entry.value.length < 2) continue;
        final list = entry.value;
        final size = list.first.size;
        groups.add(
          DuplicateGroup(
            category: _classifyWebDupCategory(list.first.name),
            sizeBytes: size,
            wastedBytes: (list.length - 1) * size,
            sha256Prefix: entry.key.substring(0, math.min(12, entry.key.length)),
            files: [
              for (final wf in list)
                DuplicateFileEntry(
                  name: wf.name,
                  fullPath: wf.webkitRelativePath.isNotEmpty
                      ? './${wf.webkitRelativePath}'
                      : './${wf.name}',
                  parentDir: wf.webkitRelativePath.contains('/')
                      ? wf.webkitRelativePath
                          .split('/')
                          .sublist(0, wf.webkitRelativePath.split('/').length - 1)
                          .join('/')
                      : '/',
                  relativePath: wf.webkitRelativePath.isNotEmpty
                      ? './${wf.webkitRelativePath}'
                      : './${wf.name}',
                ),
            ],
          ),
        );
      }
    }

    groups.sort((a, b) => b.wastedBytes.compareTo(a.wastedBytes));
    yield DuplicateScanProgressEvent(
      scannedFiles: scanned,
      candidateFiles: totalCand,
      hashedFiles: hashed,
      groups: List.unmodifiable(groups),
      totalDuplicateFiles: groups.fold(0, (s, g) => s + g.files.length - 1),
      totalWastedBytes: groups.fold(0, (s, g) => s + g.wastedBytes),
      done: true,
    );
  }

  @override
  Future<void> deleteDuplicateFile(String fullPath) async {
    throw UnsupportedError('Browser sandbox does not allow direct deletion');
  }

  @override
  Future<PickedMediaFile?> pickAnyFileForMetadata() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return PickedMediaFile(fileName: file.name, bytes: bytes);
  }

  @override
  Future<ImageCompareData> compareTwoImages({
    required PickedImageFile imageA,
    required PickedImageFile imageB,
  }) async {
    Future<({Uint8List rgba, int w, int h, Uint8List png})> decode(
      Uint8List raw,
    ) async {
      final codec = await ui.instantiateImageCodec(raw);
      final frame = await codec.getNextFrame();
      final w = frame.image.width;
      final h = frame.image.height;
      final rgbaBd = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final pngBd = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return (
        rgba: rgbaBd!.buffer.asUint8List(),
        w: w,
        h: h,
        png: pngBd!.buffer.asUint8List(),
      );
    }

    double lapSharp(Uint8List rgba, int w, int h) {
      if (w < 3 || h < 3) return 0;
      double luma(int x, int y) {
        final i = (y * w + x) * 4;
        return 0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2];
      }

      var sum = 0.0;
      var sumSq = 0.0;
      var n = 0;
      final step = ((w * h) ~/ 50000).clamp(1, 4);
      for (var y = 1; y < h - 1; y += step) {
        for (var x = 1; x < w - 1; x += step) {
          final l = luma(x - 1, y) +
              luma(x + 1, y) +
              luma(x, y - 1) +
              luma(x, y + 1) -
              4.0 * luma(x, y);
          sum += l;
          sumSq += l * l;
          n++;
        }
      }
      if (n == 0) return 0;
      final m = sum / n;
      return math.sqrt(math.max(0.0, (sumSq / n) - m * m));
    }

    final a = await decode(imageA.bytes);
    final b = await decode(imageB.bytes);
    final sa = lapSharp(a.rgba, a.w, a.h);
    final sb = lapSharp(b.rgba, b.w, b.h);
    final cw = math.min(a.w, b.w).clamp(1, 4096);
    final ch = math.min(a.h, b.h).clamp(1, 4096);
    final heat = Uint8List(cw * ch * 4);

    var mse = 0.0;
    var absSum = 0.0;
    var sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0;
    for (var y = 0; y < ch; y++) {
      final ya = (y * a.h) ~/ ch;
      final yb = (y * b.h) ~/ ch;
      for (var x = 0; x < cw; x++) {
        final xa = (x * a.w) ~/ cw;
        final xb = (x * b.w) ~/ cw;
        final ia = (ya * a.w + xa) * 4;
        final ib = (yb * b.w + xb) * 4;
        final dr = (a.rgba[ia] - b.rgba[ib]).abs().toDouble();
        final dg = (a.rgba[ia + 1] - b.rgba[ib + 1]).abs().toDouble();
        final db = (a.rgba[ia + 2] - b.rgba[ib + 2]).abs().toDouble();
        mse += (dr * dr + dg * dg + db * db) / 3.0;
        final md = (dr + dg + db) / 3.0;
        absSum += md;
        final la = 0.299 * a.rgba[ia] + 0.587 * a.rgba[ia + 1] + 0.114 * a.rgba[ia + 2];
        final lb = 0.299 * b.rgba[ib] + 0.587 * b.rgba[ib + 1] + 0.114 * b.rgba[ib + 2];
        sx += la;
        sy += lb;
        sxx += la * la;
        syy += lb * lb;
        sxy += la * lb;
        final amp = (md * 4.5).clamp(0, 255).round();
        final oh = (y * cw + x) * 4;
        heat[oh] = amp;
        heat[oh + 1] = amp > 128 ? 255 - amp : amp ~/ 2;
        heat[oh + 2] = (255 - amp) ~/ 4;
        heat[oh + 3] = 255;
      }
    }
    final n = (cw * ch).toDouble();
    final psnr = (mse / n) <= 0.0001
        ? 99.0
        : 10.0 * math.log((255.0 * 255.0) / (mse / n)) / math.ln10;
    final mx = sx / n, my = sy / n;
    final vx = math.max(0.0, sxx / n - mx * mx);
    final vy = math.max(0.0, syy / n - my * my);
    final cov = sxy / n - mx * my;
    final c1 = math.pow(0.01 * 255.0, 2).toDouble();
    final c2 = math.pow(0.03 * 255.0, 2).toDouble();
    final ssim = (((2.0 * mx * my + c1) * (2.0 * cov + c2)) /
            ((mx * mx + my * my + c1) * (vx + vy + c2)))
        .clamp(0.0, 1.0);

    final cHeat = Completer<ui.Image>();
    ui.decodeImageFromPixels(heat, cw, ch, ui.PixelFormat.rgba8888, cHeat.complete);
    final hi = await cHeat.future;
    final hbd = await hi.toByteData(format: ui.ImageByteFormat.png);
    hi.dispose();

    return ImageCompareData(
      nameA: imageA.fileName,
      nameB: imageB.fileName,
      widthA: a.w,
      heightA: a.h,
      widthB: b.w,
      heightB: b.h,
      sizeABytes: imageA.bytes.length,
      sizeBBytes: imageB.bytes.length,
      psnrDb: psnr,
      ssimApprox: ssim,
      sharpnessA: sa,
      sharpnessB: sb,
      meanPixelDiff: absSum / n,
      pngA: a.png,
      pngB: b.png,
      heatmapPng: hbd!.buffer.asUint8List(),
      summary: psnr >= 90
          ? 'الصورتان متطابقتان بصرياً تقريباً'
          : (sa >= sb
              ? 'الصورة الأولى أعلى حدةً (PSNR ${psnr.toStringAsFixed(1)} dB)'
              : 'الصورة الثانية أعلى حدةً (PSNR ${psnr.toStringAsFixed(1)} dB)'),
    );
  }

  @override
  Stream<LosslessTrimProgressEvent> startLosslessTrim({
    required String jobId,
    required PickedMediaFile video,
    required int startMs,
    required int endMs,
  }) async* {
    await ensureInitialized();
    final bytes = video.bytes;
    if (bytes == null) {
      throw StateError('Missing video bytes on Web');
    }
    final controller = StreamController<LosslessTrimProgressEvent>();
    unawaited(() async {
      try {
        final copy = Uint8List.fromList(bytes);
        final payload = {
          'type': 'losslessTrim',
          'id': jobId,
          'fileName': video.fileName,
          'fileBytes': copy.buffer,
          'startMs': startMs,
          'endMs': endMs,
        }.jsify() as JSObject;
        final res = await _postAndWait(
          jobId,
          payload,
          onProgress: (p) {
            if (!controller.isClosed) {
              controller.add(
                LosslessTrimProgressEvent(
                  progress: p,
                  outputSizeBytes: 0,
                  done: false,
                ),
              );
            }
          },
        );
        final ab = (res?.getProperty('bytes'.toJS) as JSArrayBuffer?);
        final outBytes = ab != null ? ab.toDart.asUint8List() : Uint8List(0);
        await saveExportedBytes(
          suggestedFileName: 'trimmed_${video.fileName}',
          bytes: outBytes,
        );
        if (!controller.isClosed) {
          controller.add(
            LosslessTrimProgressEvent(
              progress: 1.0,
              outputPath: 'trimmed_${video.fileName}',
              outputBytes: outBytes,
              outputSizeBytes: outBytes.length,
              done: true,
            ),
          );
        }
      } catch (e) {
        if (!controller.isClosed) {
          controller.add(
            LosslessTrimProgressEvent(
              progress: 0,
              outputSizeBytes: 0,
              done: true,
              error: e.toString(),
            ),
          );
        }
      } finally {
        await controller.close();
      }
    }());
    yield* controller.stream;
  }

  @override
  Future<MetadataInspectData> inspectFileMetadata(PickedMediaFile file) async {
    final bytes = file.bytes ?? Uint8List(0);
    final tags = <MetadataTagEntry>[];
    if (bytes.length > 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      var i = 2;
      while (i + 4 <= bytes.length) {
        if (bytes[i] != 0xFF) break;
        final m = bytes[i + 1];
        if (m == 0xDA || m == 0xD9) break;
        if (m == 0x00 || (m >= 0xD0 && m <= 0xD8)) {
          i += 2;
          continue;
        }
        final segLen = (bytes[i + 2] << 8) | bytes[i + 3];
        if (segLen < 2 || i + 2 + segLen > bytes.length) break;
        if (m == 0xE1) {
          tags.add(
            MetadataTagEntry(
              scope: 'EXIF APP1',
              key: 'EXIF / XMP Metadata Block',
              value: '${segLen - 2} bytes',
              isSensitive: true,
            ),
          );
        }
        i += 2 + segLen;
      }
    }
    try {
      final info = await probeMedia(
        fileName: file.fileName,
        fileBytes: bytes,
      );
      if (info.title.isNotEmpty) {
        tags.add(MetadataTagEntry(scope: 'Tag', key: 'Title', value: info.title, isSensitive: false));
      }
      if (info.artist.isNotEmpty) {
        tags.add(MetadataTagEntry(scope: 'Tag', key: 'Artist', value: info.artist, isSensitive: true));
      }
      if (info.album.isNotEmpty) {
        tags.add(MetadataTagEntry(scope: 'Tag', key: 'Album', value: info.album, isSensitive: false));
      }
    } catch (_) {}
    final ext = file.fileName.contains('.') ? file.fileName.split('.').last.toLowerCase() : 'file';
    return MetadataInspectData(
      fileName: file.fileName,
      formatName: ext,
      sizeBytes: bytes.length,
      sensitiveCount: tags.where((t) => t.isSensitive).length,
      tags: tags,
      cleanSupported: true,
    );
  }

  @override
  Future<MetadataCleanOutput> stripFileMetadata(PickedMediaFile file) async {
    await ensureInitialized();
    final bytes = file.bytes;
    if (bytes == null) throw StateError('Missing file bytes');
    final copy = Uint8List.fromList(bytes);
    final callId = 'meta_${++_seq}';
    final payload = {
      'type': 'stripMetadata',
      'id': callId,
      'fileName': file.fileName,
      'fileBytes': copy.buffer,
    }.jsify() as JSObject;
    final res = await _postAndWait(
      callId,
      payload,
    );
    final ab = (res?.getProperty('bytes'.toJS) as JSArrayBuffer?);
    final out = ab != null ? ab.toDart.asUint8List() : Uint8List(0);
    await saveExportedBytes(
      suggestedFileName: 'clean_${file.fileName}',
      bytes: out,
    );
    return MetadataCleanOutput(
      outputSizeBytes: out.length,
      outputPath: 'clean_${file.fileName}',
      outputBytes: out,
    );
  }

  @override
  Stream<MediaHealthProgressEvent> scanMediaHealthDirectory({
    required String jobId,
    required String rootDir,
  }) async* {
    final files = _pickedWebFolders[rootDir] ?? const <web.File>[];
    final items = <MediaHealthItemModel>[];
    var healthy = 0, warn = 0, corrupt = 0;
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : '';
      final rel = f.webkitRelativePath.isNotEmpty ? './${f.webkitRelativePath}' : './${f.name}';
      final st = f.size == 0 ? MediaHealthStatus.corrupt : MediaHealthStatus.healthy;
      if (st == MediaHealthStatus.healthy) {
        healthy++;
      } else {
        corrupt++;
      }
      items.add(
        MediaHealthItemModel(
          name: f.name,
          fullPath: rel,
          parentDir: '/',
          relativePath: rel,
          detectedFormat: ext,
          width: 0,
          height: 0,
          durationMs: 0,
          status: st,
          detail: f.size == 0 ? 'ملف فارغ (0 بايت)' : 'OK',
        ),
      );
      if ((i + 1) % 20 == 0) {
        yield MediaHealthProgressEvent(
          scannedFiles: i + 1,
          healthyCount: healthy,
          warningCount: warn,
          corruptCount: corrupt,
          items: List.unmodifiable(items),
          done: false,
        );
      }
    }
    yield MediaHealthProgressEvent(
      scannedFiles: files.length,
      healthyCount: healthy,
      warningCount: warn,
      corruptCount: corrupt,
      items: items,
      done: true,
    );
  }

  @override
  Future<List<BatchRenamePreviewEntry>> previewBatchRename({
    required String rootDir,
    required BatchRenameRule rule,
  }) async {
    final files = _pickedWebFolders[rootDir] ?? const <web.File>[];
    final out = <BatchRenamePreviewEntry>[];
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      final dot = f.name.lastIndexOf('.');
      final stem = dot > 0 ? f.name.substring(0, dot) : f.name;
      final ext = dot > 0 ? f.name.substring(dot + 1) : '';
      final nStr = (rule.startIndex + i).toString().padLeft(3, '0');
      var base = rule.pattern.trim().isEmpty
          ? stem
          : rule.pattern
              .replaceAll('{name}', stem)
              .replaceAll('{n}', nStr)
              .replaceAll('{ext}', ext)
              .replaceAll('_{res}', '')
              .replaceAll('{res}', '');
      if (rule.findText.isNotEmpty) {
        base = base.replaceAll(rule.findText, rule.replaceText);
      }
      base = '${rule.prefix}$base${rule.suffix}';
      if (rule.replaceSpaces) base = base.replaceAll(' ', '_');
      if (rule.lowercase) base = base.toLowerCase();
      final newName = ext.isEmpty ? base : '$base.$ext';
      out.add(
        BatchRenamePreviewEntry(
          oldName: f.name,
          newName: newName,
          oldPath: './${f.name}',
          newPath: './$newName',
          parentDir: '/',
          resolutionTag: '',
          changed: newName != f.name,
          collision: false,
        ),
      );
    }
    return out;
  }

  @override
  Future<BatchRenameResult> applyBatchRename(
    List<BatchRenamePreviewEntry> items,
  ) async {
    throw UnsupportedError('Browser sandbox cannot rename local disk files');
  }

  @override
  Future<int> undoBatchRename(List<String> appliedPairs) async => 0;

  @override
  Stream<VisualSimilarityProgressEvent> scanVisualSimilarity({
    required String jobId,
    required String rootDir,
    int maxHammingBits = 8,
  }) async* {
    final files = _pickedWebFolders[rootDir] ?? const <web.File>[];
    yield VisualSimilarityProgressEvent(
      scannedFiles: files.length,
      hashedFiles: 0,
      groups: const [],
      done: true,
    );
  }

  @override
  Stream<FolderDiffProgressEvent> compareTwoFolders({
    required String jobId,
    required String dirA,
    required String dirB,
  }) async* {
    final fa = _pickedWebFolders[dirA] ?? const <web.File>[];
    final fb = _pickedWebFolders[dirB] ?? const <web.File>[];
    String relPath(web.File f) {
      final r = f.webkitRelativePath;
      if (!r.contains('/')) return f.name;
      return r.substring(r.indexOf('/') + 1);
    }
    final mapA = {for (final f in fa) relPath(f): f};
    final mapB = {for (final f in fb) relPath(f): f};
    final entries = <FolderDiffItemModel>[];
    var onlyA = 0, onlyB = 0, diff = 0, identical = 0;

    for (final e in mapA.entries) {
      final other = mapB[e.key];
      if (other == null) {
        onlyA++;
        entries.add(FolderDiffItemModel(status: FolderDiffStatus.onlyInA, relativePath: e.key, otherRelativePath: '', fullPathA: './${e.key}', parentDirA: '/', fullPathB: '', parentDirB: '', sizeA: e.value.size, sizeB: 0));
      } else if (other.size != e.value.size) {
        diff++;
        entries.add(FolderDiffItemModel(status: FolderDiffStatus.different, relativePath: e.key, otherRelativePath: e.key, fullPathA: './${e.key}', parentDirA: '/', fullPathB: './${e.key}', parentDirB: '/', sizeA: e.value.size, sizeB: other.size));
      } else {
        identical++;
        entries.add(FolderDiffItemModel(status: FolderDiffStatus.identical, relativePath: e.key, otherRelativePath: e.key, fullPathA: './${e.key}', parentDirA: '/', fullPathB: './${e.key}', parentDirB: '/', sizeA: e.value.size, sizeB: other.size));
      }
    }
    for (final e in mapB.entries) {
      if (!mapA.containsKey(e.key)) {
        onlyB++;
        entries.add(FolderDiffItemModel(status: FolderDiffStatus.onlyInB, relativePath: e.key, otherRelativePath: '', fullPathA: '', parentDirA: '', fullPathB: './${e.key}', parentDirB: '/', sizeA: 0, sizeB: e.value.size));
      }
    }
    yield FolderDiffProgressEvent(
      scannedA: fa.length,
      scannedB: fb.length,
      onlyInACount: onlyA,
      onlyInBCount: onlyB,
      differentCount: diff,
      identicalCount: identical,
      movedCount: 0,
      entries: entries,
      done: true,
    );
  }

  @override
  Stream<SpaceAnalyzerProgressEvent> analyzeDirectorySpace({
    required String jobId,
    required String rootDir,
  }) async* {
    final files = _pickedWebFolders[rootDir] ?? const <web.File>[];
    var total = 0, vid = 0, img = 0, aud = 0, doc = 0, other = 0;
    final list = <SpaceFileItemModel>[];
    for (final f in files) {
      final sz = f.size;
      total += sz;
      final dc = _classifyWebDupCategory(f.name);
      final cat = switch (dc) {
        DuplicateCategory.video => SpaceCategory.video,
        DuplicateCategory.image => SpaceCategory.image,
        DuplicateCategory.file => SpaceCategory.other,
      };
      if (cat == SpaceCategory.video) {
        vid += sz;
      } else if (cat == SpaceCategory.image) {
        img += sz;
      } else {
        other += sz;
      }
      final rel = f.webkitRelativePath.isNotEmpty ? './${f.webkitRelativePath}' : './${f.name}';
      list.add(SpaceFileItemModel(name: f.name, fullPath: rel, parentDir: '/', relativePath: rel, category: cat, sizeBytes: sz, sharePct: 0));
    }
    list.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    yield SpaceAnalyzerProgressEvent(
      scannedFiles: files.length,
      totalBytes: total,
      videoBytes: vid,
      imageBytes: img,
      audioBytes: aud,
      docBytes: doc,
      otherBytes: other,
      folders: const [],
      largestFiles: list.take(50).toList(),
      done: true,
    );
  }
}

DuplicateCategory _classifyWebDupCategory(String name) {
  final idx = name.lastIndexOf('.');
  final ext = idx > 0 ? name.substring(idx + 1).toLowerCase() : '';
  const vids = {'mp4', 'mkv', 'mov', 'webm', 'avi', 'm4v', 'flv', 'wmv', 'ts'};
  const imgs = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic', 'avif', 'svg', 'tiff'};
  if (vids.contains(ext)) return DuplicateCategory.video;
  if (imgs.contains(ext)) return DuplicateCategory.image;
  return DuplicateCategory.file;
}

class _WebDualSession {
  _WebDualSession({required this.deck1, required this.deck2});
  final _WebVideoDeck deck1;
  final _WebVideoDeck deck2;
  void dispose() {
    deck1.dispose();
    deck2.dispose();
  }
}

class _WebVideoDeck {
  _WebVideoDeck._(this._video, this._url, this._outW, this._outH, this.durationMs, this.srcWidth, this.srcHeight) {
    _canvas = web.document.createElement('canvas') as web.HTMLCanvasElement;
    _canvas.width = _outW;
    _canvas.height = _outH;
    _ctx = _canvas.getContext('2d') as web.CanvasRenderingContext2D;
  }

  final web.HTMLVideoElement _video;
  final String _url;
  final int _outW;
  final int _outH;
  final int durationMs;
  final int srcWidth;
  final int srcHeight;
  late final web.HTMLCanvasElement _canvas;
  late final web.CanvasRenderingContext2D _ctx;

  static Future<_WebVideoDeck> open(Uint8List bytes, int maxWidth) async {
    final blob = web.Blob([bytes.toJS].toJS);
    final url = web.URL.createObjectURL(blob);
    final video = web.document.createElement('video') as web.HTMLVideoElement;
    video.preload = 'auto';
    video.muted = true;
    video.playsInline = true;
    video.src = url;

    final completer = Completer<void>();
    video.onloadedmetadata = ((web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    video.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Failed to load browser video'));
      }
    }).toJS;
    await completer.future;

    final sw = video.videoWidth > 0 ? video.videoWidth : 640;
    final sh = video.videoHeight > 0 ? video.videoHeight : 360;
    var ow = sw;
    var oh = sh;
    if (ow > maxWidth) {
      oh = (sh * (maxWidth / sw)).round();
      ow = maxWidth;
    }
    final durMs = (video.duration.isFinite ? (video.duration * 1000).round() : 0);
    return _WebVideoDeck._(video, url, ow, oh, durMs, sw, sh);
  }

  Future<DualFrameSample> captureAtMs(int targetMs) async {
    final clampedMs = targetMs.clamp(0, durationMs > 0 ? durationMs : 0);
    final targetSec = clampedMs / 1000.0;
    if ((_video.currentTime - targetSec).abs() > 0.01) {
      final completer = Completer<void>();
      _video.onseeked = ((web.Event _) {
        if (!completer.isCompleted) completer.complete();
      }).toJS;
      _video.currentTime = targetSec;
      await completer.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );
    }
    _ctx.drawImage(_video, 0, 0, _outW, _outH);
    final imgData = _ctx.getImageData(0, 0, _outW, _outH);
    final rgba = Uint8List.fromList(imgData.data.toDart);
    return DualFrameSample(
      rgbaBytes: rgba,
      width: _outW,
      height: _outH,
      ptsMs: clampedMs,
      eof: durationMs > 0 && clampedMs >= durationMs,
    );
  }

  void dispose() {
    _video.src = '';
    web.URL.revokeObjectURL(_url);
  }
}

class _PendingWorkerCall {
  _PendingWorkerCall({
    required this.completer,
    this.onProgress,
  });

  final Completer<JSObject?> completer;
  final void Function(double progress)? onProgress;

  void complete(JSObject? data) {
    if (!completer.isCompleted) {
      completer.complete(data);
    }
  }

  void completeError(Object err) {
    if (!completer.isCompleted) {
      completer.completeError(err);
    }
  }
}
