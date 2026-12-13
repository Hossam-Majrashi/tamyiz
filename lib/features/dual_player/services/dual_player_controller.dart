import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/models/cover_editor_models.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../models/dual_player_models.dart';

final dualPlayerProvider =
    NotifierProvider<DualPlayerNotifier, DualPlayerState>(
  DualPlayerNotifier.new,
);

/// Riverpod controller managing synchronized dual-video playback, scrubbing, and Space toggle.
class DualPlayerNotifier extends Notifier<DualPlayerState> {
  int _sessionSeq = 0;
  int _playEpoch = 0;
  String? _activeSessionId;

  @override
  DualPlayerState build() {
    final engine = ref.read(mediaEngineProvider);
    ref.onDispose(() {
      _playEpoch++;
      final sid = _activeSessionId;
      _activeSessionId = null;
      if (sid != null) {
        unawaited(engine.dualPlayerClose(sid));
      }
    });
    return const DualPlayerState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickVideoSlot(int slot, {int maxWidth = 960}) async {
    try {
      final picked = await _engine.pickVideoFile();
      if (picked == null) return;
      pause();
      if (slot == 1) {
        state = state.copyWith(video1: picked, clearError: true);
      } else {
        state = state.copyWith(video2: picked, clearError: true);
      }
      if (state.video1 != null && state.video2 != null) {
        await _openSession(maxWidth: maxWidth);
      }
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.dualPlayerOpenError(e));
    }
  }

  Future<void> loadPair(
    PickedMediaFile video1,
    PickedMediaFile video2, {
    int maxWidth = 960,
  }) async {
    pause();
    state = state.copyWith(video1: video1, video2: video2, clearError: true);
    await _openSession(maxWidth: maxWidth);
  }

  Future<void> _openSession({int maxWidth = 960}) async {
    final v1 = state.video1;
    final v2 = state.video2;
    if (v1 == null || v2 == null) return;

    _playEpoch++;
    final prevSid = _activeSessionId ?? state.sessionId;
    if (prevSid != null) {
      unawaited(_engine.dualPlayerClose(prevSid));
    }

    final sid = 'dual_${++_sessionSeq}_${DateTime.now().microsecondsSinceEpoch}';
    _activeSessionId = sid;
    state = state.copyWith(
      isOpening: true,
      isPlaying: false,
      clearSession: true,
      positionMs: 0,
      clearError: true,
    );

    try {
      final info = await _engine.dualPlayerOpen(
        sessionId: sid,
        video1: v1,
        video2: v2,
        maxWidth: maxWidth,
      );
      state = state.copyWith(
        sessionId: sid,
        sessionInfo: info,
        frame1: info.initialFrame1,
        frame2: info.initialFrame2,
        positionMs: 0,
        isOpening: false,
      );
    } catch (e) {
      state = state.copyWith(
        isOpening: false,
        errorMessage: AppStrings.dualPlayerOpenError(e),
      );
    }
  }

  void togglePlayPause() {
    if (!state.isReady || state.isOpening) return;
    if (state.isPlaying) {
      pause();
    } else {
      unawaited(play());
    }
  }

  Future<void> play() async {
    if (!state.isReady || state.isOpening || state.isPlaying) return;
    final sid = state.sessionId!;
    final maxDur = state.maxDurationMs;

    var startMs = state.positionMs;
    if (maxDur > 0 && startMs >= maxDur - 40) {
      startMs = 0;
      try {
        final resetPair = await _engine.dualPlayerSeek(
          sessionId: sid,
          targetMs: 0,
        );
        state = state.copyWith(
          frame1: resetPair.frame1,
          frame2: resetPair.frame2,
          positionMs: 0,
        );
      } catch (e) {
        state = state.copyWith(errorMessage: AppStrings.dualPlayerOpenError(e));
        return;
      }
    }

    final epoch = ++_playEpoch;
    state = state.copyWith(isPlaying: true, clearError: true);
    final sw = Stopwatch()..start();

    while (_playEpoch == epoch && state.isPlaying && state.sessionId == sid) {
      final targetMs =
          startMs + (sw.elapsedMilliseconds * state.playbackSpeed).round();
      try {
        final pair = await _engine.dualPlayerStepNext(
          sessionId: sid,
          targetMs: targetMs,
        );
        if (_playEpoch != epoch || !state.isPlaying || state.sessionId != sid) {
          break;
        }
        final clampedPos =
            maxDur > 0 ? targetMs.clamp(0, maxDur) : targetMs;
        state = state.copyWith(
          frame1: pair.frame1,
          frame2: pair.frame2,
          positionMs: clampedPos,
        );

        final bothEof = pair.frame1.eof && pair.frame2.eof;
        if (bothEof || (maxDur > 0 && targetMs >= maxDur)) {
          state = state.copyWith(isPlaying: false, positionMs: maxDur);
          break;
        }

        // Throttle tick slightly to keep UI responsive alongside frame decode
        await Future<void>.delayed(const Duration(milliseconds: 16));
      } catch (e) {
        if (_playEpoch == epoch) {
          state = state.copyWith(
            isPlaying: false,
            errorMessage: AppStrings.dualPlayerOpenError(e),
          );
        }
        break;
      }
    }
  }

  void pause() {
    _playEpoch++;
    if (state.isPlaying) {
      state = state.copyWith(isPlaying: false);
    }
  }

  Future<void> seekTo(int targetMs) async {
    final sid = state.sessionId;
    if (sid == null || state.isOpening) return;
    final wasPlaying = state.isPlaying;
    pause();

    final maxDur = state.maxDurationMs;
    final clamped = maxDur > 0 ? targetMs.clamp(0, maxDur) : targetMs.clamp(0, 1 << 30);
    state = state.copyWith(positionMs: clamped);

    try {
      final pair = await _engine.dualPlayerSeek(
        sessionId: sid,
        targetMs: clamped,
      );
      if (state.sessionId != sid) return;
      state = state.copyWith(
        frame1: pair.frame1,
        frame2: pair.frame2,
        positionMs: clamped,
      );
      if (wasPlaying) {
        unawaited(play());
      }
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.dualPlayerOpenError(e));
    }
  }

  Future<void> seekRelative(int deltaMs) => seekTo(state.positionMs + deltaMs);

  void cycleSpeed() {
    final next = switch (state.playbackSpeed) {
      0.5 => 1.0,
      1.0 => 1.5,
      _ => 0.5,
    };
    final wasPlaying = state.isPlaying;
    if (wasPlaying) {
      pause();
    }
    state = state.copyWith(playbackSpeed: next);
    if (wasPlaying) {
      unawaited(play());
    }
  }
}
