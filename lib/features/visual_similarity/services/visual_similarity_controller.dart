import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../../deep_search/models/deep_search_models.dart';
import '../models/visual_similarity_models.dart';

class VisualSimilarityState {
  const VisualSimilarityState({
    this.folder,
    this.filter = VisualSimilarityFilter.all,
    this.maxHammingBits = 8,
    this.scannedFiles = 0,
    this.hashedFiles = 0,
    this.groups = const [],
    this.hasScanned = false,
    this.isScanning = false,
    this.statusMessage,
    this.errorMessage,
  });

  final PickedSearchFolder? folder;
  final VisualSimilarityFilter filter;
  final int maxHammingBits;
  final int scannedFiles;
  final int hashedFiles;
  final List<VisualSimilarGroupModel> groups;
  final bool hasScanned;
  final bool isScanning;
  final String? statusMessage;
  final String? errorMessage;

  List<VisualSimilarGroupModel> get filteredGroups => switch (filter) {
        VisualSimilarityFilter.all => groups,
        VisualSimilarityFilter.videos =>
          groups.where((g) => g.isVideo).toList(growable: false),
        VisualSimilarityFilter.images =>
          groups.where((g) => !g.isVideo).toList(growable: false),
      };

  VisualSimilarityState copyWith({
    PickedSearchFolder? folder,
    VisualSimilarityFilter? filter,
    int? maxHammingBits,
    int? scannedFiles,
    int? hashedFiles,
    List<VisualSimilarGroupModel>? groups,
    bool? hasScanned,
    bool? isScanning,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return VisualSimilarityState(
      folder: folder ?? this.folder,
      filter: filter ?? this.filter,
      maxHammingBits: maxHammingBits ?? this.maxHammingBits,
      scannedFiles: scannedFiles ?? this.scannedFiles,
      hashedFiles: hashedFiles ?? this.hashedFiles,
      groups: groups ?? this.groups,
      hasScanned: hasScanned ?? this.hasScanned,
      isScanning: isScanning ?? this.isScanning,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final visualSimilarityProvider =
    NotifierProvider<VisualSimilarityController, VisualSimilarityState>(
  VisualSimilarityController.new,
);

class VisualSimilarityController extends Notifier<VisualSimilarityState> {
  StreamSubscription<VisualSimilarityProgressEvent>? _sub;
  String? _activeJobId;
  int _seq = 0;

  @override
  VisualSimilarityState build() {
    final engine = ref.read(mediaEngineProvider);
    ref.onDispose(() {
      _sub?.cancel();
      final jid = _activeJobId;
      _activeJobId = null;
      if (jid != null) unawaited(engine.cancelJob(jid));
    });
    return const VisualSimilarityState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickFolderAndScan() async {
    await cancelScan();
    final f = await _engine.pickSearchFolder();
    if (f == null) return;
    state = state.copyWith(folder: f, groups: const [], hasScanned: false);
    await rescan();
  }

  void setFilter(VisualSimilarityFilter f) => state = state.copyWith(filter: f);

  void setThreshold(int bits) => state = state.copyWith(maxHammingBits: bits);

  Future<void> rescan() async {
    final folder = state.folder;
    if (folder == null) return;
    await cancelScan();
    final jid = 'vsim_${++_seq}_${DateTime.now().microsecondsSinceEpoch}';
    _activeJobId = jid;
    state = state.copyWith(
      isScanning: true,
      hasScanned: true,
      groups: const [],
      scannedFiles: 0,
      hashedFiles: 0,
      clearError: true,
      clearStatus: true,
    );
    _sub = _engine
        .scanVisualSimilarity(
          jobId: jid,
          rootDir: folder.path,
          maxHammingBits: state.maxHammingBits,
        )
        .listen(
      (ev) {
        state = state.copyWith(
          scannedFiles: ev.scannedFiles,
          hashedFiles: ev.hashedFiles,
          groups: ev.groups,
          isScanning: !ev.done,
          errorMessage: ev.error,
        );
        if (ev.done) _activeJobId = null;
      },
      onError: (Object err) {
        _activeJobId = null;
        state = state.copyWith(isScanning: false, errorMessage: '$err');
      },
    );
  }

  Future<void> cancelScan() async {
    await _sub?.cancel();
    _sub = null;
    final jid = _activeJobId;
    _activeJobId = null;
    if (jid != null) await _engine.cancelJob(jid);
    if (state.isScanning) state = state.copyWith(isScanning: false);
  }

  Future<void> openLocation(VisualSimilarEntryModel item) async {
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

  Future<void> deleteEntry(
    VisualSimilarGroupModel group,
    VisualSimilarEntryModel item,
  ) async {
    if (kIsWeb) {
      state = state.copyWith(statusMessage: AppStrings.duplicatesWebDeleteUnsupported);
      return;
    }
    try {
      await _engine.deleteDuplicateFile(item.fullPath);
      final updated = <VisualSimilarGroupModel>[];
      for (final g in state.groups) {
        if (!identical(g, group)) {
          updated.add(g);
          continue;
        }
        final remaining =
            g.items.where((x) => x.fullPath != item.fullPath).toList(growable: false);
        if (remaining.length >= 2) {
          updated.add(
            VisualSimilarGroupModel(
              isVideo: g.isVideo,
              similarityPct: g.similarityPct,
              totalSizeBytes: remaining.fold(0, (s, e) => s + e.sizeBytes),
              items: remaining,
            ),
          );
        }
      }
      state = state.copyWith(
        groups: updated,
        statusMessage: AppStrings.duplicatesDeletedStatus,
      );
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.duplicatesDeleteError(e));
    }
  }
}
