import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../../deep_search/models/deep_search_models.dart';
import '../models/folder_diff_models.dart';

class FolderDiffState {
  const FolderDiffState({
    this.folderA,
    this.folderB,
    this.filter = FolderDiffFilter.all,
    this.scannedA = 0,
    this.scannedB = 0,
    this.onlyInACount = 0,
    this.onlyInBCount = 0,
    this.differentCount = 0,
    this.identicalCount = 0,
    this.movedCount = 0,
    this.entries = const [],
    this.hasCompared = false,
    this.isComparing = false,
    this.statusMessage,
    this.errorMessage,
  });

  final PickedSearchFolder? folderA;
  final PickedSearchFolder? folderB;
  final FolderDiffFilter filter;
  final int scannedA;
  final int scannedB;
  final int onlyInACount;
  final int onlyInBCount;
  final int differentCount;
  final int identicalCount;
  final int movedCount;
  final List<FolderDiffItemModel> entries;
  final bool hasCompared;
  final bool isComparing;
  final String? statusMessage;
  final String? errorMessage;

  List<FolderDiffItemModel> get filteredEntries => switch (filter) {
        FolderDiffFilter.all => entries,
        FolderDiffFilter.onlyInA => entries
            .where((e) => e.status == FolderDiffStatus.onlyInA)
            .toList(growable: false),
        FolderDiffFilter.onlyInB => entries
            .where((e) => e.status == FolderDiffStatus.onlyInB)
            .toList(growable: false),
        FolderDiffFilter.different => entries
            .where((e) => e.status == FolderDiffStatus.different)
            .toList(growable: false),
        FolderDiffFilter.moved => entries
            .where((e) => e.status == FolderDiffStatus.moved)
            .toList(growable: false),
        FolderDiffFilter.identical => entries
            .where((e) => e.status == FolderDiffStatus.identical)
            .toList(growable: false),
      };

  FolderDiffState copyWith({
    PickedSearchFolder? folderA,
    PickedSearchFolder? folderB,
    FolderDiffFilter? filter,
    int? scannedA,
    int? scannedB,
    int? onlyInACount,
    int? onlyInBCount,
    int? differentCount,
    int? identicalCount,
    int? movedCount,
    List<FolderDiffItemModel>? entries,
    bool? hasCompared,
    bool? isComparing,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return FolderDiffState(
      folderA: folderA ?? this.folderA,
      folderB: folderB ?? this.folderB,
      filter: filter ?? this.filter,
      scannedA: scannedA ?? this.scannedA,
      scannedB: scannedB ?? this.scannedB,
      onlyInACount: onlyInACount ?? this.onlyInACount,
      onlyInBCount: onlyInBCount ?? this.onlyInBCount,
      differentCount: differentCount ?? this.differentCount,
      identicalCount: identicalCount ?? this.identicalCount,
      movedCount: movedCount ?? this.movedCount,
      entries: entries ?? this.entries,
      hasCompared: hasCompared ?? this.hasCompared,
      isComparing: isComparing ?? this.isComparing,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final folderDiffProvider =
    NotifierProvider<FolderDiffController, FolderDiffState>(
  FolderDiffController.new,
);

class FolderDiffController extends Notifier<FolderDiffState> {
  StreamSubscription<FolderDiffProgressEvent>? _sub;
  String? _activeJobId;
  int _seq = 0;

  @override
  FolderDiffState build() {
    final engine = ref.read(mediaEngineProvider);
    ref.onDispose(() {
      _sub?.cancel();
      final jid = _activeJobId;
      _activeJobId = null;
      if (jid != null) unawaited(engine.cancelJob(jid));
    });
    return const FolderDiffState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickFolder(int slot) async {
    await cancel();
    final f = await _engine.pickSearchFolder();
    if (f == null) return;
    if (slot == 1) {
      state = state.copyWith(folderA: f, entries: const [], hasCompared: false);
    } else {
      state = state.copyWith(folderB: f, entries: const [], hasCompared: false);
    }
    if (state.folderA != null && state.folderB != null) {
      await compareNow();
    }
  }

  void setFilter(FolderDiffFilter f) => state = state.copyWith(filter: f);

  Future<void> compareNow() async {
    final a = state.folderA;
    final b = state.folderB;
    if (a == null || b == null) return;
    await cancel();
    final jid = 'fdiff_${++_seq}_${DateTime.now().microsecondsSinceEpoch}';
    _activeJobId = jid;
    state = state.copyWith(
      isComparing: true,
      hasCompared: true,
      entries: const [],
      clearError: true,
      clearStatus: true,
    );
    _sub = _engine
        .compareTwoFolders(jobId: jid, dirA: a.path, dirB: b.path)
        .listen(
      (ev) {
        state = state.copyWith(
          scannedA: ev.scannedA,
          scannedB: ev.scannedB,
          onlyInACount: ev.onlyInACount,
          onlyInBCount: ev.onlyInBCount,
          differentCount: ev.differentCount,
          identicalCount: ev.identicalCount,
          movedCount: ev.movedCount,
          entries: ev.entries,
          isComparing: !ev.done,
          errorMessage: ev.error,
        );
        if (ev.done) _activeJobId = null;
      },
      onError: (Object err) {
        _activeJobId = null;
        state = state.copyWith(isComparing: false, errorMessage: '$err');
      },
    );
  }

  Future<void> cancel() async {
    await _sub?.cancel();
    _sub = null;
    final jid = _activeJobId;
    _activeJobId = null;
    if (jid != null) await _engine.cancelJob(jid);
    if (state.isComparing) state = state.copyWith(isComparing: false);
  }

  Future<void> openLocation(FolderDiffItemModel entry) async {
    final target =
        entry.fullPathA.isNotEmpty ? entry.fullPathA : entry.fullPathB;
    final parent =
        entry.parentDirA.isNotEmpty ? entry.parentDirA : entry.parentDirB;
    if (target.isEmpty) return;
    final ok = await _engine.openFolderLocation(
      targetPath: target,
      parentDir: parent,
      isDirectory: false,
    );
    if (ok) {
      state = state.copyWith(
        statusMessage: AppStrings.deepSearchOpenedFolder(parent),
      );
    }
  }
}
