import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../platform/media_engine.dart';
import '../../cover_editor/models/cover_editor_models.dart';
import '../../cover_editor/services/cover_editor_controller.dart';
import '../models/image_compare_models.dart';

class ImageCompareState {
  const ImageCompareState({
    this.imageA,
    this.imageB,
    this.result,
    this.mode = ImageCompareVisualMode.wipe,
    this.wipePosition = 0.5,
    this.showBInToggle = false,
    this.zoom = 1.0,
    this.isComparing = false,
    this.errorMessage,
  });

  final PickedImageFile? imageA;
  final PickedImageFile? imageB;
  final ImageCompareData? result;
  final ImageCompareVisualMode mode;
  final double wipePosition;
  final bool showBInToggle;
  final double zoom;
  final bool isComparing;
  final String? errorMessage;

  ImageCompareState copyWith({
    PickedImageFile? imageA,
    PickedImageFile? imageB,
    ImageCompareData? result,
    bool clearResult = false,
    ImageCompareVisualMode? mode,
    double? wipePosition,
    bool? showBInToggle,
    double? zoom,
    bool? isComparing,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ImageCompareState(
      imageA: imageA ?? this.imageA,
      imageB: imageB ?? this.imageB,
      result: clearResult ? null : (result ?? this.result),
      mode: mode ?? this.mode,
      wipePosition: wipePosition ?? this.wipePosition,
      showBInToggle: showBInToggle ?? this.showBInToggle,
      zoom: zoom ?? this.zoom,
      isComparing: isComparing ?? this.isComparing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final imageCompareProvider =
    NotifierProvider<ImageCompareController, ImageCompareState>(
  ImageCompareController.new,
);

class ImageCompareController extends Notifier<ImageCompareState> {
  @override
  ImageCompareState build() => const ImageCompareState();

  MediaEngine get _engine => ref.read(mediaEngineProvider);

  Future<void> pickImage(int slot) async {
    try {
      final picked = await _engine.pickCoverImageFile();
      if (picked == null) return;
      if (slot == 1) {
        state = state.copyWith(imageA: picked, clearError: true, clearResult: true);
      } else {
        state = state.copyWith(imageB: picked, clearError: true, clearResult: true);
      }
      if (state.imageA != null && state.imageB != null) {
        await runCompare();
      }
    } catch (e) {
      state = state.copyWith(
        errorMessage: AppStrings.isEnglish
            ? 'Failed to pick image: $e'
            : 'تعذر اختيار الصورة: $e',
      );
    }
  }

  Future<void> runCompare() async {
    final a = state.imageA;
    final b = state.imageB;
    if (a == null || b == null) return;
    state = state.copyWith(isComparing: true, clearError: true);
    try {
      final res = await _engine.compareTwoImages(imageA: a, imageB: b);
      state = state.copyWith(result: res, isComparing: false);
    } catch (e) {
      state = state.copyWith(
        isComparing: false,
        errorMessage: AppStrings.isEnglish
            ? 'Image comparison failed: $e'
            : 'تعذرت مقارنة الصورتين: $e',
      );
    }
  }

  void setMode(ImageCompareVisualMode mode) =>
      state = state.copyWith(mode: mode);

  void setWipePosition(double v) =>
      state = state.copyWith(wipePosition: v.clamp(0.05, 0.95));

  void toggleAb() =>
      state = state.copyWith(showBInToggle: !state.showBInToggle);

  void setZoom(double z) =>
      state = state.copyWith(zoom: z.clamp(1.0, 8.0));
}
