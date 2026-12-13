import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../../deep_search/models/deep_search_models.dart';
import '../models/media_health_models.dart';

class MediaHealthState {
  const MediaHealthState({
    this.folder,
    this.filter = MediaHealthFilter.all,
    this.scannedFiles = 0,
    this.healthyCount = 0,
    this.warningCount = 0,
    this.corruptCount = 0,
    this.items = const [],
    this.hasScanned = false,
    this.isScanning = false,
    this.statusMessage,
    this.errorMessage,
  });

  final PickedSearchFolder? folder;
  final MediaHealthFilter filter;
  final int scannedFiles;
  final int healthyCount;
  final int warningCount;
  final int corruptCount;
  final List<MediaHealthItemModel> items;
  final bool hasScanned;
  final bool isScanning;
  final String? statusMessage;
  final String? errorMessage;

  List<MediaHealthItemModel> get filteredItems => switch (filter) {
        MediaHealthFilter.all => items,
        MediaHealthFilter.issues => items
            .where((i) => i.status != MediaHealthStatus.healthy)
            .toList(growable: false),
        MediaHealthFilter.healthy => items
            .where((i) => i.status == MediaHealthStatus.healthy)
            .toList(growable: false),
      };

  MediaHealthState copyWith({
    PickedSearchFolder? folder,
    MediaHealthFilter? filter,
    int? scannedFiles,
    int? healthyCount,
    int? warningCount,
    int? corruptCount,
    List<MediaHealthItemModel>? items,
    bool? hasScanned,
    bool? isScanning,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return MediaHealthState(
      folder: folder ?? this.folder,
      filter: filter ?? this.filter,
      scannedFiles: scannedFiles ?? this.scannedFiles,
      healthyCount: healthyCount ?? this.healthyCount,
      warningCount: warningCount ?? this.warningCount,
      corruptCount: corruptCount ?? this.corruptCount,
      items: items ?? this.items,
      hasScanned: hasScanned ?? this.hasScanned,
      isScanning: isScanning ?? this.isScanning,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final mediaHealthProvider =
    NotifierProvider<MediaHealthController, MediaHealthState>(
  MediaHealthController.new,
);

class MediaHealthController extends Notifier<MediaHealthState> {
  StreamSubscription<MediaHealthProgressEvent>? _sub;
  String? _activeJobId;
  int _seq = 0;

  @override
  MediaHealthState build() {
    final engine = ref.read(mediaEngineProvider);
    ref.onDispose(() {
      _sub?.cancel();
      final jid = _activeJobId;
      _activeJobId = null;
      if (jid != null) {
        unawaited(engine.cancelJob(jid));
      }
    });
    return const MediaHealthState();
  }

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickFolderAndScan() async {
    await cancelScan();
    final folder = await _engine.pickSearchFolder();
    if (folder == null) return;
    state = state.copyWith(folder: folder, items: const [], hasScanned: false);
    await rescan();
  }

  void setFilter(MediaHealthFilter f) => state = state.copyWith(filter: f);

  Future<void> rescan() async {
    final folder = state.folder;
    if (folder == null) return;
    await cancelScan();
    final jid = 'health_${++_seq}_${DateTime.now().microsecondsSinceEpoch}';
    _activeJobId = jid;
    state = state.copyWith(
      isScanning: true,
      hasScanned: true,
      items: const [],
      scannedFiles: 0,
      healthyCount: 0,
      warningCount: 0,
      corruptCount: 0,
      clearError: true,
      clearStatus: true,
    );
    _sub = _engine
        .scanMediaHealthDirectory(jobId: jid, rootDir: folder.path)
        .listen(
      (ev) {
        state = state.copyWith(
          scannedFiles: ev.scannedFiles,
          healthyCount: ev.healthyCount,
          warningCount: ev.warningCount,
          corruptCount: ev.corruptCount,
          items: ev.items,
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

  Future<void> openLocation(MediaHealthItemModel item) async {
    final opened = await _engine.openFolderLocation(
      targetPath: item.fullPath,
      parentDir: item.parentDir,
      isDirectory: false,
    );
    if (opened) {
      state = state.copyWith(
        statusMessage: AppStrings.deepSearchOpenedFolder(item.parentDir),
      );
    }
  }
}
