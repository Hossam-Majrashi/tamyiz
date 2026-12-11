import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../models/cover_editor_models.dart';

final mediaEngineProvider = Provider<MediaEngine>((ref) {
  return createMediaEngine();
});

final coverEditorProvider =
    NotifierProvider<CoverEditorController, CoverEditorState>(
  CoverEditorController.new,
);

/// Riverpod controller coordinating Cover Editor file probing, frame capture, and saving.
class CoverEditorController extends Notifier<CoverEditorState> {
  Timer? _sliderDebounce;
  StreamSubscription<CoverSaveProgressEvent>? _saveSubscription;
  int _jobSeq = 0;

  @override
  CoverEditorState build() {
    ref.onDispose(() {
      _sliderDebounce?.cancel();
      _saveSubscription?.cancel();
    });
    return const CoverEditorState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  String _nextJobId(String prefix) {
    _jobSeq++;
    return '${prefix}_${_jobSeq}_${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<void> pickAndLoadFile() async {
    if (state.isSaving) return;
    await cancelCaptureJob();

    state = state.copyWith(
      isLoadingFile: true,
      clearError: true,
      clearStatus: true,
    );

    try {
      final picked = await _engine.pickAudioOrVideoFile();
      if (picked == null) {
        state = state.copyWith(isLoadingFile: false);
        return;
      }

      final info = await _engine.probeMedia(
        fileName: picked.fileName,
        filePath: picked.filePath,
        fileBytes: picked.bytes,
      );

      final initialSlider = info.isVideo && info.durationMs > 0
          ? math.min(info.durationMs * 0.25, info.durationMs.toDouble())
          : 0.0;

      state = CoverEditorState(
        media: info,
        title: info.title,
        artist: info.artist,
        album: info.album,
        fitMode: state.fitMode,
        coverAction: CoverPendingAction.keep,
        frameSliderMs: initialSlider,
      );

      if (info.isVideo) {
        await _captureFrameAt(initialSlider.round());
      }
    } catch (e) {
      state = state.copyWith(
        isLoadingFile: false,
        errorMessage: AppStrings.coverOpenError(e),
      );
    }
  }

  void setFitMode(CoverFitMode mode) {
    state = state.copyWith(fitMode: mode);
  }

  void updateTitle(String value) {
    state = state.copyWith(title: value, clearStatus: true, clearError: true);
  }

  void updateArtist(String value) {
    state = state.copyWith(artist: value, clearStatus: true, clearError: true);
  }

  void updateAlbum(String value) {
    state = state.copyWith(album: value, clearStatus: true, clearError: true);
  }

  Future<void> pickNewCoverImage() async {
    if (state.media == null || state.isSaving) return;
    state = state.copyWith(clearError: true, clearStatus: true);
    try {
      final picked = await _engine.pickCoverImageFile();
      if (picked == null) return;
      final inspected = await _engine.inspectCoverImage(picked.bytes);
      state = state.copyWith(
        coverAction: CoverPendingAction.replace,
        pendingCoverBytes: inspected.bytes,
        pendingCoverWidth: inspected.width,
        pendingCoverHeight: inspected.height,
        pendingCoverMime: inspected.mime,
        statusMessage: AppStrings.coverPickedStatus,
      );
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.coverImageReadError(e));
    }
  }

  Future<void> downloadCover() async {
    final media = state.media;
    final bytes = state.displayCoverBytes;
    if (media == null || bytes == null || bytes.isEmpty) return;

    final mime = state.displayCoverMime;
    final ext = mime == 'image/png' ? 'png' : 'jpg';
    final dotIdx = media.fileName.lastIndexOf('.');
    final stem = dotIdx > 0 ? media.fileName.substring(0, dotIdx) : media.fileName;
    final suggested = '${stem}_cover.$ext';

    try {
      final saved = await _engine.saveExportedBytes(
        suggestedFileName: suggested,
        bytes: bytes,
      );
      if (saved) {
        state = state.copyWith(
          statusMessage: AppStrings.coverDownloadedStatus,
          clearError: true,
        );
      }
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.coverDownloadError(e));
    }
  }

  void deleteCover() {
    if (state.media == null || state.isSaving) return;
    state = state.copyWith(
      coverAction: CoverPendingAction.delete,
      clearPendingCover: true,
      pendingCoverWidth: 0,
      pendingCoverHeight: 0,
      pendingCoverMime: '',
      statusMessage: AppStrings.coverMarkedDeleteStatus,
      clearError: true,
    );
  }

  void onFrameSliderChanged(double ms) {
    final media = state.media;
    if (media == null || !media.isVideo) return;
    final clamped =
        ms.clamp(0.0, math.max(0.0, media.durationMs.toDouble())).toDouble();
    state = state.copyWith(frameSliderMs: clamped);

    _sliderDebounce?.cancel();
    _sliderDebounce = Timer(const Duration(milliseconds: 180), () {
      _captureFrameAt(clamped.round());
    });
  }

  Future<void> cancelCaptureJob() async {
    _sliderDebounce?.cancel();
    final activeId = state.activeJobId;
    if (!state.isSaving && activeId != null) {
      await _engine.cancelJob(activeId);
      state = state.copyWith(
        isCapturingFrame: false,
        clearActiveJobId: true,
      );
    }
  }

  Future<void> _captureFrameAt(int timestampMs) async {
    final media = state.media;
    if (media == null || !media.isVideo) return;

    await cancelCaptureJob();
    final jobId = _nextJobId('cap');
    state = state.copyWith(
      isCapturingFrame: true,
      activeJobId: jobId,
      clearError: true,
    );

    try {
      final result = await _engine.captureVideoFrame(
        jobId: jobId,
        fileName: media.fileName,
        filePath: media.filePath,
        fileBytes: media.fileBytes,
        timestampMs: timestampMs,
        maxWidth: 720,
      );
      if (state.activeJobId != jobId) return;
      state = state.copyWith(
        capturedFrameBytes: result.bytes,
        capturedFrameWidth: result.width,
        capturedFrameHeight: result.height,
        isCapturingFrame: false,
        clearActiveJobId: true,
      );
    } catch (e) {
      if (e.toString().contains('CANCELLED')) {
        return;
      }
      if (state.activeJobId == jobId) {
        state = state.copyWith(
          isCapturingFrame: false,
          clearActiveJobId: true,
        );
      }
    }
  }

  Future<void> useCapturedFrameAsCover() async {
    final media = state.media;
    if (media == null || !media.isVideo || state.isSaving) return;

    await cancelCaptureJob();
    final jobId = _nextJobId('useframe');
    state = state.copyWith(
      isCapturingFrame: true,
      activeJobId: jobId,
      clearError: true,
      clearStatus: true,
    );

    try {
      final result = await _engine.captureVideoFrame(
        jobId: jobId,
        fileName: media.fileName,
        filePath: media.filePath,
        fileBytes: media.fileBytes,
        timestampMs: state.frameSliderMs.round(),
        maxWidth: 0,
      );
      if (state.activeJobId != jobId) return;
      state = state.copyWith(
        coverAction: CoverPendingAction.replace,
        pendingCoverBytes: result.bytes,
        pendingCoverWidth: result.width,
        pendingCoverHeight: result.height,
        pendingCoverMime: result.mime,
        capturedFrameBytes: result.bytes,
        capturedFrameWidth: result.width,
        capturedFrameHeight: result.height,
        isCapturingFrame: false,
        clearActiveJobId: true,
        statusMessage: AppStrings.coverCapturedFrameStatus,
      );
    } catch (e) {
      if (e.toString().contains('CANCELLED')) {
        if (state.activeJobId == jobId) {
          state = state.copyWith(isCapturingFrame: false, clearActiveJobId: true);
        }
        return;
      }
      state = state.copyWith(
        isCapturingFrame: false,
        clearActiveJobId: true,
        errorMessage: AppStrings.coverCaptureError(e),
      );
    }
  }

  Future<void> saveChanges() async {
    final media = state.media;
    if (media == null || state.isSaving) return;

    await cancelCaptureJob();
    await _saveSubscription?.cancel();

    final jobId = _nextJobId('save');
    state = state.copyWith(
      isSaving: true,
      saveProgress: 0,
      activeJobId: jobId,
      clearError: true,
      clearStatus: true,
    );

    final stream = _engine.saveCoverAndMetadata(
      jobId: jobId,
      media: media,
      title: state.title,
      artist: state.artist,
      album: state.album,
      coverAction: state.coverAction,
      coverBytes: state.coverAction == CoverPendingAction.replace
          ? state.pendingCoverBytes
          : null,
      coverMime: state.coverAction == CoverPendingAction.replace
          ? state.pendingCoverMime
          : '',
    );

    _saveSubscription = stream.listen(
      (event) async {
        if (!event.done) {
          state = state.copyWith(saveProgress: event.progress);
          return;
        }

        if (event.error != null) {
          final isCancelled = event.error!.contains('CANCELLED');
          state = state.copyWith(
            isSaving: false,
            saveProgress: 0,
            clearActiveJobId: true,
            errorMessage: isCancelled
                ? null
                : AppStrings.coverSaveFailed(event.error),
            statusMessage: isCancelled ? AppStrings.coverSaveCancelled : null,
          );
          return;
        }

        // Refresh in-memory CoverMediaInfo after successful save
        try {
          CoverMediaInfo refreshed;
          if (event.outputBytes != null) {
            refreshed = await _engine.probeMedia(
              fileName: media.fileName,
              fileBytes: event.outputBytes,
            );
          } else {
            final targetPath = event.outputPath ?? media.filePath;
            if (targetPath != null &&
                media.filePath != null &&
                targetPath == media.filePath) {
              refreshed = await _engine.probeMedia(
                fileName: media.fileName,
                filePath: targetPath,
              );
            } else {
              refreshed = CoverMediaInfo(
                fileName: media.fileName,
                filePath: media.filePath,
                fileBytes: media.fileBytes,
                formatName: media.formatName,
                isVideo: media.isVideo,
                durationMs: media.durationMs,
                bitrateKbps: media.bitrateKbps,
                videoWidth: media.videoWidth,
                videoHeight: media.videoHeight,
                title: state.title,
                artist: state.artist,
                album: state.album,
                coverBytes: state.displayCoverBytes,
                coverWidth: state.displayCoverWidth,
                coverHeight: state.displayCoverHeight,
                coverMime: state.displayCoverMime,
              );
            }
          }

          state = state.copyWith(
            media: refreshed,
            title: refreshed.title,
            artist: refreshed.artist,
            album: refreshed.album,
            coverAction: CoverPendingAction.keep,
            clearPendingCover: true,
            pendingCoverWidth: 0,
            pendingCoverHeight: 0,
            pendingCoverMime: '',
            isSaving: false,
            saveProgress: 1.0,
            clearActiveJobId: true,
            statusMessage: AppStrings.coverSavedInFile,
          );
        } catch (_) {
          state = state.copyWith(
            isSaving: false,
            saveProgress: 1.0,
            clearActiveJobId: true,
            statusMessage: AppStrings.coverSavedSuccess,
          );
        }
      },
      onError: (Object err) {
        state = state.copyWith(
          isSaving: false,
          saveProgress: 0,
          clearActiveJobId: true,
          errorMessage: AppStrings.coverSaveFailed(err),
        );
      },
    );
  }

  Future<void> cancelActiveSave() async {
    final activeId = state.activeJobId;
    if (!state.isSaving || activeId == null) return;
    await _engine.cancelJob(activeId);
  }
}
