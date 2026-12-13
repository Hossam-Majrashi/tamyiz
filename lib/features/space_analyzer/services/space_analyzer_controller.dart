import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../../deep_search/models/deep_search_models.dart';
import '../models/space_analyzer_models.dart';

class SpaceAnalyzerState {
  const SpaceAnalyzerState({
    this.folder,
    this.scannedFiles = 0,
    this.totalBytes = 0,
    this.videoBytes = 0,
    this.imageBytes = 0,
    this.audioBytes = 0,
    this.docBytes = 0,
    this.otherBytes = 0,
    this.folders = const [],
    this.largestFiles = const [],
    this.hasAnalyzed = false,
    this.isAnalyzing = false,
    this.statusMessage,
    this.errorMessage,
  });

  final PickedSearchFolder? folder;
  final int scannedFiles;
  final int totalBytes;
  final int videoBytes;
  final int imageBytes;
  final int audioBytes;
  final int docBytes;
  final int otherBytes;
  final List<SpaceFolderItemModel> folders;
  final List<SpaceFileItemModel> largestFiles;
  final bool hasAnalyzed;
  final bool isAnalyzing;
  final String? statusMessage;
  final String? errorMessage;

  SpaceAnalyzerState copyWith({
    PickedSearchFolder? folder,
    int? scannedFiles,
    int? totalBytes,
    int? videoBytes,
    int? imageBytes,
    int? audioBytes,
    int? docBytes,
    int? otherBytes,
    List<SpaceFolderItemModel>? folders,
    List<SpaceFileItemModel>? largestFiles,
    bool? hasAnalyzed,
    bool? isAnalyzing,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SpaceAnalyzerState(
      folder: folder ?? this.folder,
      scannedFiles: scannedFiles ?? this.scannedFiles,
      totalBytes: totalBytes ?? this.totalBytes,
      videoBytes: videoBytes ?? this.videoBytes,
      imageBytes: imageBytes ?? this.imageBytes,
      audioBytes: audioBytes ?? this.audioBytes,
      docBytes: docBytes ?? this.docBytes,
      otherBytes: otherBytes ?? this.otherBytes,
      folders: folders ?? this.folders,
      largestFiles: largestFiles ?? this.largestFiles,
      hasAnalyzed: hasAnalyzed ?? this.hasAnalyzed,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final spaceAnalyzerProvider =
    NotifierProvider<SpaceAnalyzerController, SpaceAnalyzerState>(
  SpaceAnalyzerController.new,
);

class SpaceAnalyzerController extends Notifier<SpaceAnalyzerState> {
  StreamSubscription<SpaceAnalyzerProgressEvent>? _sub;
  String? _activeJobId;
  int _seq = 0;

  @override
  SpaceAnalyzerState build() {
    final engine = ref.read(mediaEngineProvider);
    ref.onDispose(() {
      _sub?.cancel();
      final jid = _activeJobId;
      _activeJobId = null;
      if (jid != null) unawaited(engine.cancelJob(jid));
    });
    return const SpaceAnalyzerState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickFolderAndAnalyze() async {
    await cancel();
    final f = await _engine.pickSearchFolder();
    if (f == null) return;
    await analyzePath(f);
  }

  Future<void> analyzePath(PickedSearchFolder folder) async {
    await cancel();
    final jid = 'space_${++_seq}_${DateTime.now().microsecondsSinceEpoch}';
    _activeJobId = jid;
    state = SpaceAnalyzerState(
      folder: folder,
      hasAnalyzed: true,
      isAnalyzing: true,
    );
    _sub = _engine
        .analyzeDirectorySpace(jobId: jid, rootDir: folder.path)
        .listen(
      (ev) {
        state = state.copyWith(
          scannedFiles: ev.scannedFiles,
          totalBytes: ev.totalBytes,
          videoBytes: ev.videoBytes,
          imageBytes: ev.imageBytes,
          audioBytes: ev.audioBytes,
          docBytes: ev.docBytes,
          otherBytes: ev.otherBytes,
          folders: ev.folders,
          largestFiles: ev.largestFiles,
          isAnalyzing: !ev.done,
          errorMessage: ev.error,
        );
        if (ev.done) _activeJobId = null;
      },
      onError: (Object err) {
        _activeJobId = null;
        state = state.copyWith(isAnalyzing: false, errorMessage: '$err');
      },
    );
  }

  Future<void> cancel() async {
    await _sub?.cancel();
    _sub = null;
    final jid = _activeJobId;
    _activeJobId = null;
    if (jid != null) await _engine.cancelJob(jid);
    if (state.isAnalyzing) state = state.copyWith(isAnalyzing: false);
  }

  Future<void> openFileLocation(SpaceFileItemModel item) async {
    final ok = await _engine.openFolderLocation(
      targetPath: item.fullPath,
      parentDir: item.parentDir,
      isDirectory: false,
    );
    if (ok) {
      state = state.copyWith(
        statusMessage: AppStrings.deepSearchOpenedFolder(item.parentDir),
      );
    }
  }

  Future<void> deleteLargeFile(SpaceFileItemModel item) async {
    if (kIsWeb) {
      state = state.copyWith(statusMessage: AppStrings.duplicatesWebDeleteUnsupported);
      return;
    }
    try {
      await _engine.deleteDuplicateFile(item.fullPath);
      final remaining = state.largestFiles
          .where((x) => x.fullPath != item.fullPath)
          .toList(growable: false);
      state = state.copyWith(
        largestFiles: remaining,
        totalBytes: (state.totalBytes - item.sizeBytes).clamp(0, state.totalBytes),
        statusMessage: AppStrings.duplicatesDeletedStatus,
      );
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.duplicatesDeleteError(e));
    }
  }
}
