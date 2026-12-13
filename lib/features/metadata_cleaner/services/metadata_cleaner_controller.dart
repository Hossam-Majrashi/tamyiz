import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/models/cover_editor_models.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../models/metadata_cleaner_models.dart';

class MetadataCleanerState {
  const MetadataCleanerState({
    this.pickedFile,
    this.inspection,
    this.isBusy = false,
    this.statusMessage,
    this.errorMessage,
    this.lastCleanedPath,
  });

  final PickedMediaFile? pickedFile;
  final MetadataInspectData? inspection;
  final bool isBusy;
  final String? statusMessage;
  final String? errorMessage;
  final String? lastCleanedPath;

  MetadataCleanerState copyWith({
    PickedMediaFile? pickedFile,
    MetadataInspectData? inspection,
    bool? isBusy,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
    String? lastCleanedPath,
  }) {
    return MetadataCleanerState(
      pickedFile: pickedFile ?? this.pickedFile,
      inspection: inspection ?? this.inspection,
      isBusy: isBusy ?? this.isBusy,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastCleanedPath: lastCleanedPath ?? this.lastCleanedPath,
    );
  }
}

final metadataCleanerProvider =
    NotifierProvider<MetadataCleanerController, MetadataCleanerState>(
  MetadataCleanerController.new,
);

class MetadataCleanerController extends Notifier<MetadataCleanerState> {
  @override
  MetadataCleanerState build() => const MetadataCleanerState();

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickFile() async {
    try {
      final f = await _engine.pickAnyFileForMetadata();
      if (f == null) return;
      state = state.copyWith(
        pickedFile: f,
        isBusy: true,
        clearStatus: true,
        clearError: true,
      );
      final data = await _engine.inspectFileMetadata(f);
      state = state.copyWith(inspection: data, isBusy: false);
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: AppStrings.isEnglish
            ? 'Failed to inspect metadata: $e'
            : 'تعذر قراءة البيانات الوصفية: $e',
      );
    }
  }

  Future<void> cleanMetadata() async {
    final f = state.pickedFile;
    if (f == null) return;
    state = state.copyWith(isBusy: true, clearStatus: true, clearError: true);
    try {
      final res = await _engine.stripFileMetadata(f);
      state = state.copyWith(
        isBusy: false,
        lastCleanedPath: res.outputPath,
        statusMessage: AppStrings.isEnglish
            ? 'Privacy metadata stripped cleanly: ${res.outputPath ?? ''}'
            : 'تم مسح بيانات الخصوصية وحفظ نسخة نظيفة: ${res.outputPath ?? ''}',
      );
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: AppStrings.isEnglish
            ? 'Metadata strip failed: $e'
            : 'تعذر مسح البيانات: $e',
      );
    }
  }
}
