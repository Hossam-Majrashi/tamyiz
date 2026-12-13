import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../../deep_search/models/deep_search_models.dart';
import '../models/batch_rename_models.dart';

class BatchRenameState {
  const BatchRenameState({
    this.folder,
    this.rule = const BatchRenameRule(),
    this.preview = const [],
    this.lastAppliedPairs = const [],
    this.isBusy = false,
    this.statusMessage,
    this.errorMessage,
  });

  final PickedSearchFolder? folder;
  final BatchRenameRule rule;
  final List<BatchRenamePreviewEntry> preview;
  final List<String> lastAppliedPairs;
  final bool isBusy;
  final String? statusMessage;
  final String? errorMessage;

  int get changedCount => preview.where((e) => e.changed && !e.collision).length;
  int get collisionCount => preview.where((e) => e.collision).length;

  BatchRenameState copyWith({
    PickedSearchFolder? folder,
    BatchRenameRule? rule,
    List<BatchRenamePreviewEntry>? preview,
    List<String>? lastAppliedPairs,
    bool? isBusy,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BatchRenameState(
      folder: folder ?? this.folder,
      rule: rule ?? this.rule,
      preview: preview ?? this.preview,
      lastAppliedPairs: lastAppliedPairs ?? this.lastAppliedPairs,
      isBusy: isBusy ?? this.isBusy,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final batchRenameProvider =
    NotifierProvider<BatchRenameController, BatchRenameState>(
  BatchRenameController.new,
);

class BatchRenameController extends Notifier<BatchRenameState> {
  @override
  BatchRenameState build() => const BatchRenameState();

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickFolder() async {
    try {
      final f = await _engine.pickSearchFolder();
      if (f == null) return;
      state = state.copyWith(folder: f, clearError: true, clearStatus: true);
      await refreshPreview();
    } catch (e) {
      state = state.copyWith(errorMessage: AppStrings.deepSearchPickError(e));
    }
  }

  Future<void> updateRule(BatchRenameRule rule) async {
    state = state.copyWith(rule: rule, clearError: true, clearStatus: true);
    if (state.folder != null) {
      await refreshPreview();
    }
  }

  Future<void> refreshPreview() async {
    final folder = state.folder;
    if (folder == null) return;
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final list = await _engine.previewBatchRename(
        rootDir: folder.path,
        rule: state.rule,
      );
      state = state.copyWith(preview: list, isBusy: false);
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: '$e');
    }
  }

  Future<void> apply() async {
    if (state.preview.isEmpty) return;
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final res = await _engine.applyBatchRename(state.preview);
      state = state.copyWith(
        isBusy: false,
        lastAppliedPairs: res.appliedPairs,
        statusMessage: AppStrings.isEnglish
            ? 'Renamed ${res.renamedCount} files (skipped ${res.skippedCount})'
            : 'تمت إعادة تسمية ${res.renamedCount} ملفاً (تم تخطي ${res.skippedCount})',
      );
      await refreshPreview();
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: '$e');
    }
  }

  Future<void> undoLast() async {
    if (state.lastAppliedPairs.isEmpty) return;
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final count = await _engine.undoBatchRename(state.lastAppliedPairs);
      state = state.copyWith(
        isBusy: false,
        lastAppliedPairs: const [],
        statusMessage: AppStrings.isEnglish
            ? 'Reverted $count filenames'
            : 'تم التراجع عن تسمية $count ملفاً',
      );
      await refreshPreview();
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: '$e');
    }
  }
}
