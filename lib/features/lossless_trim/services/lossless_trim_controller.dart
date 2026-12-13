import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/models/cover_editor_models.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../models/lossless_trim_models.dart';

class LosslessTrimState {
  const LosslessTrimState({
    this.video,
    this.durationMs = 0,
    this.startMs = 0,
    this.endMs = 0,
    this.startFramePng,
    this.endFramePng,
    this.progress = 0.0,
    this.isTrimming = false,
    this.outputPath,
    this.outputSizeBytes = 0,
    this.statusMessage,
    this.errorMessage,
  });

  final PickedMediaFile? video;
  final int durationMs;
  final int startMs;
  final int endMs;
  final Uint8List? startFramePng;
  final Uint8List? endFramePng;
  final double progress;
  final bool isTrimming;
  final String? outputPath;
  final int outputSizeBytes;
  final String? statusMessage;
  final String? errorMessage;

  LosslessTrimState copyWith({
    PickedMediaFile? video,
    int? durationMs,
    int? startMs,
    int? endMs,
    Uint8List? startFramePng,
    Uint8List? endFramePng,
    double? progress,
    bool? isTrimming,
    String? outputPath,
    bool clearOutput = false,
    int? outputSizeBytes,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return LosslessTrimState(
      video: video ?? this.video,
      durationMs: durationMs ?? this.durationMs,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      startFramePng: startFramePng ?? this.startFramePng,
      endFramePng: endFramePng ?? this.endFramePng,
      progress: progress ?? this.progress,
      isTrimming: isTrimming ?? this.isTrimming,
      outputPath: clearOutput ? null : (outputPath ?? this.outputPath),
      outputSizeBytes: outputSizeBytes ?? this.outputSizeBytes,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final losslessTrimProvider =
    NotifierProvider<LosslessTrimController, LosslessTrimState>(
  LosslessTrimController.new,
);

class LosslessTrimController extends Notifier<LosslessTrimState> {
  StreamSubscription<LosslessTrimProgressEvent>? _sub;
  String? _activeJobId;
  int _seq = 0;

  @override
  LosslessTrimState build() {
    final engine = ref.read(mediaEngineProvider);
    ref.onDispose(() {
      _sub?.cancel();
      final jid = _activeJobId;
      _activeJobId = null;
      if (jid != null) {
        unawaited(engine.cancelJob(jid));
      }
    });
    return const LosslessTrimState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickVideo() async {
    await cancel();
    try {
      final picked = await _engine.pickVideoFile();
      if (picked == null) return;
      final probed = await _engine.probeMedia(
        fileName: picked.fileName,
        filePath: picked.filePath,
        fileBytes: picked.bytes,
      );
      final dur = probed.durationMs > 0 ? probed.durationMs : 10000;
      const start = 0;
      final end = dur;
      state = LosslessTrimState(
        video: picked,
        durationMs: dur,
        startMs: start,
        endMs: end,
      );
      await _refreshStartPreview(start);
      await _refreshEndPreview(end > 500 ? end - 250 : end);
    } catch (e) {
      state = state.copyWith(
        errorMessage: AppStrings.isEnglish
            ? 'Failed to open video: $e'
            : 'تعذر فتح الفيديو: $e',
      );
    }
  }

  Future<void> setRange(int startMs, int endMs) async {
    final dur = state.durationMs;
    if (dur <= 0) return;
    final s = startMs.clamp(0, dur - 200);
    final e = endMs.clamp(s + 200, dur);
    final startChanged = s != state.startMs;
    final endChanged = e != state.endMs;
    state = state.copyWith(startMs: s, endMs: e, clearError: true);
    if (startChanged) await _refreshStartPreview(s);
    if (endChanged) await _refreshEndPreview(e);
  }

  Future<void> _refreshStartPreview(int ms) async {
    final v = state.video;
    if (v == null) return;
    try {
      final r = await _engine.captureVideoFrame(
        jobId: 'trim_prev_s_${++_seq}',
        fileName: v.fileName,
        filePath: v.filePath,
        fileBytes: v.bytes,
        timestampMs: ms,
        maxWidth: 480,
      );
      state = state.copyWith(startFramePng: r.bytes);
    } catch (_) {}
  }

  Future<void> _refreshEndPreview(int ms) async {
    final v = state.video;
    if (v == null) return;
    try {
      final r = await _engine.captureVideoFrame(
        jobId: 'trim_prev_e_${++_seq}',
        fileName: v.fileName,
        filePath: v.filePath,
        fileBytes: v.bytes,
        timestampMs: ms,
        maxWidth: 480,
      );
      state = state.copyWith(endFramePng: r.bytes);
    } catch (_) {}
  }

  Future<void> trim() async {
    final v = state.video;
    if (v == null || state.endMs <= state.startMs) return;
    await cancel();
    final jid = 'trim_${++_seq}_${DateTime.now().microsecondsSinceEpoch}';
    _activeJobId = jid;
    state = state.copyWith(
      isTrimming: true,
      progress: 0.0,
      clearOutput: true,
      clearStatus: true,
      clearError: true,
    );
    _sub = _engine
        .startLosslessTrim(
          jobId: jid,
          video: v,
          startMs: state.startMs,
          endMs: state.endMs,
        )
        .listen(
      (ev) {
        if (!ev.done) {
          state = state.copyWith(progress: ev.progress);
          return;
        }
        _activeJobId = null;
        if (ev.error != null) {
          state = state.copyWith(isTrimming: false, errorMessage: ev.error);
        } else {
          state = state.copyWith(
            isTrimming: false,
            progress: 1.0,
            outputPath: ev.outputPath,
            outputSizeBytes: ev.outputSizeBytes,
            statusMessage: AppStrings.isEnglish
                ? 'Trimmed clip exported (${ev.outputPath ?? ''})'
                : 'تم تصدير المقطع بنجاح بدون إعادة ترميز (${ev.outputPath ?? ''})',
          );
        }
      },
      onError: (Object err) {
        _activeJobId = null;
        state = state.copyWith(isTrimming: false, errorMessage: '$err');
      },
    );
  }

  Future<void> cancel() async {
    await _sub?.cancel();
    _sub = null;
    final jid = _activeJobId;
    _activeJobId = null;
    if (jid != null) {
      await _engine.cancelJob(jid);
    }
    if (state.isTrimming) {
      state = state.copyWith(isTrimming: false);
    }
  }
}
