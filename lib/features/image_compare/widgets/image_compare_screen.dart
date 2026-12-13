import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_common_widgets.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../../duplicates/models/duplicates_models.dart';
import '../models/image_compare_models.dart';
import '../services/image_compare_controller.dart';

class ImageCompareScreen extends ConsumerWidget {
  const ImageCompareScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(imageCompareProvider);
    final controller = ref.read(imageCompareProvider.notifier);
    final res = state.result;
    final en = AppStrings.isEnglish;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 16 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ToolHeaderBar(
                    title: AppStrings.navImageCompareFull,
                    onBack: onBack,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton(
                          onPressed: () => controller.pickImage(1),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            state.imageA?.fileName ??
                                (en ? 'Image 1' : 'الصورة 1'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => controller.pickImage(2),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            backgroundColor: AppColors.imageCompareAccent,
                            foregroundColor: AppColors.onAccent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            state.imageB?.fileName ??
                                (en ? 'Image 2' : 'الصورة 2'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (state.errorMessage != null) ...[
                    ToolBanner(message: state.errorMessage!, isError: true),
                    const SizedBox(height: 12),
                  ],
                  if (res == null && !state.isComparing)
                    ToolEmptyStateCard(
                      route: AppRoute.imageCompare,
                      title: en
                          ? 'Compare Two Images Pixel-by-Pixel'
                          : 'اختر صورتين للمقارنة البصرية بالبكسل',
                      body: AppStrings.imageCompareDescription,
                      ctaLabel: en ? 'Pick Image 1' : 'اختر الصورة 1',
                      onPressed: () => controller.pickImage(1),
                      secondaryCta: OutlinedButton(
                        onPressed: () => controller.pickImage(2),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(148, 46),
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(en ? 'Pick Image 2' : 'اختر الصورة 2'),
                      ),
                    )
                  else if (state.isComparing)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(48),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (res != null) ...[
                    // Metrics & mode selector bar
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                res.summary,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.imageCompareAccent,
                                ),
                              ),
                              Text(
                                'PSNR ${res.psnrDb.toStringAsFixed(1)} dB · SSIM ${(res.ssimApprox * 100).toStringAsFixed(1)}% · ${res.widthA}×${res.heightA} (${formatByteSize(res.sizeABytes)}) / ${res.widthB}×${res.heightB} (${formatByteSize(res.sizeBBytes)})',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _ModeBtn(
                                label: en ? 'Wipe Slider' : 'شريط سحب',
                                active: state.mode == ImageCompareVisualMode.wipe,
                                onTap: () => controller
                                    .setMode(ImageCompareVisualMode.wipe),
                              ),
                              _ModeBtn(
                                label: en ? 'Side-by-Side' : 'جنباً إلى جنب',
                                active: state.mode ==
                                    ImageCompareVisualMode.sideBySide,
                                onTap: () => controller
                                    .setMode(ImageCompareVisualMode.sideBySide),
                              ),
                              _ModeBtn(
                                label: en
                                    ? (state.showBInToggle ? 'A/B (B)' : 'A/B (A)')
                                    : (state.showBInToggle
                                        ? 'تبديل A/B (2)'
                                        : 'تبديل A/B (1)'),
                                active: state.mode ==
                                    ImageCompareVisualMode.abToggle,
                                onTap: () {
                                  if (state.mode ==
                                      ImageCompareVisualMode.abToggle) {
                                    controller.toggleAb();
                                  } else {
                                    controller
                                        .setMode(ImageCompareVisualMode.abToggle);
                                  }
                                },
                              ),
                              _ModeBtn(
                                label: en ? 'Diff Heatmap' : 'خريطة الفروقات',
                                active:
                                    state.mode == ImageCompareVisualMode.heatmap,
                                onTap: () => controller
                                    .setMode(ImageCompareVisualMode.heatmap),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '${en ? 'Zoom' : 'التكبير'}: ${state.zoom.toStringAsFixed(1)}x',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.mutedText,
                                ),
                              ),
                              SizedBox(
                                width: 130,
                                child: Slider(
                                  value: state.zoom,
                                  min: 1.0,
                                  max: 6.0,
                                  divisions: 10,
                                  onChanged: controller.setZoom,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: compact ? 340 : 480,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF111317),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _buildViewport(state, controller, res),
                      ),
                    ),
                    if (state.mode == ImageCompareVisualMode.wipe) ...[
                      const SizedBox(height: 8),
                      Slider(
                        value: state.wipePosition,
                        min: 0.05,
                        max: 0.95,
                        activeColor: AppColors.imageCompareAccent,
                        onChanged: controller.setWipePosition,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildViewport(
    ImageCompareState state,
    ImageCompareController controller,
    ImageCompareData res,
  ) {
    final fq = state.zoom > 2.0 ? FilterQuality.none : FilterQuality.medium;
    switch (state.mode) {
      case ImageCompareVisualMode.sideBySide:
        return Row(
          children: [
            Expanded(
              child: Transform.scale(
                scale: state.zoom,
                child: Image.memory(
                  res.pngA,
                  fit: BoxFit.contain,
                  filterQuality: fq,
                ),
              ),
            ),
            Container(width: 1, color: AppColors.border),
            Expanded(
              child: Transform.scale(
                scale: state.zoom,
                child: Image.memory(
                  res.pngB,
                  fit: BoxFit.contain,
                  filterQuality: fq,
                ),
              ),
            ),
          ],
        );
      case ImageCompareVisualMode.abToggle:
        return InkWell(
          onTap: controller.toggleAb,
          child: Center(
            child: Transform.scale(
              scale: state.zoom,
              child: Image.memory(
                state.showBInToggle ? res.pngB : res.pngA,
                fit: BoxFit.contain,
                filterQuality: fq,
              ),
            ),
          ),
        );
      case ImageCompareVisualMode.heatmap:
        return Center(
          child: Transform.scale(
            scale: state.zoom,
            child: Image.memory(
              res.heatmapPng,
              fit: BoxFit.contain,
              filterQuality: fq,
            ),
          ),
        );
      case ImageCompareVisualMode.wipe:
        return LayoutBuilder(
          builder: (context, box) {
            final splitX = box.maxWidth * state.wipePosition;
            return GestureDetector(
              onHorizontalDragUpdate: (d) {
                controller.setWipePosition(
                  (d.localPosition.dx / box.maxWidth).clamp(0.05, 0.95),
                );
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: Transform.scale(
                      scale: state.zoom,
                      child: Image.memory(
                        res.pngB,
                        fit: BoxFit.contain,
                        filterQuality: fq,
                      ),
                    ),
                  ),
                  ClipRect(
                    clipper: _WipeClipper(splitX),
                    child: Center(
                      child: Transform.scale(
                        scale: state.zoom,
                        child: Image.memory(
                          res.pngA,
                          fit: BoxFit.contain,
                          filterQuality: fq,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: splitX - 1.5,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      width: 3,
                      color: AppColors.imageCompareAccent,
                    ),
                  ),
                ],
              ),
            );
          },
        );
    }
  }
}

class _ModeBtn extends StatelessWidget {
  const _ModeBtn({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.text : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: active ? AppColors.text : AppColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AppColors.background : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _WipeClipper extends CustomClipper<Rect> {
  const _WipeClipper(this.width);
  final double width;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, width, size.height);

  @override
  bool shouldReclip(covariant _WipeClipper oldClipper) =>
      oldClipper.width != width;
}
