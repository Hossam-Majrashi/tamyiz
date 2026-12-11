import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../models/compare_models.dart';

/// Visual comparison viewport with synced zoom/pan (FilterQuality.none above 2x)
/// and 4 comparison modes: Side-by-Side, Wipe Slider, A/B Toggle, and Diff Heatmap.
class CompareVisualStage extends StatelessWidget {
  const CompareVisualStage({
    super.key,
    required this.frame,
    required this.mode,
    required this.wipePosition,
    required this.showingVideoB,
    required this.zoomScale,
    required this.transformationController,
    required this.onWipeChanged,
    required this.onToggleAB,
    required this.onHoldABChanged,
    required this.height,
  });

  final CompareFrameItem frame;
  final CompareVisualMode mode;
  final double wipePosition;
  final bool showingVideoB;
  final double zoomScale;
  final TransformationController transformationController;
  final ValueChanged<double> onWipeChanged;
  final VoidCallback onToggleAB;
  final ValueChanged<bool> onHoldABChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final filterQuality =
        zoomScale > 2.0 ? FilterQuality.none : FilterQuality.medium;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.onAccent,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          switch (mode) {
            CompareVisualMode.sideBySide => _SideBySideView(
                frame: frame,
                filterQuality: filterQuality,
                controller: transformationController,
              ),
            CompareVisualMode.wipeSlider => _WipeSliderView(
                frame: frame,
                wipePosition: wipePosition,
                filterQuality: filterQuality,
                controller: transformationController,
                onWipeChanged: onWipeChanged,
              ),
            CompareVisualMode.abToggle => _AbToggleView(
                frame: frame,
                showingVideoB: showingVideoB,
                filterQuality: filterQuality,
                controller: transformationController,
                onToggleAB: onToggleAB,
                onHoldABChanged: onHoldABChanged,
              ),
            CompareVisualMode.diffHeatmap => _HeatmapView(
                frame: frame,
                filterQuality: filterQuality,
                controller: transformationController,
              ),
          },
          if (zoomScale > 1.05)
            Positioned(
              bottom: 12,
              right: 12,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    AppStrings.compareZoomBadge(
                      zoomScale.toStringAsFixed(1).replaceAll('.0', ''),
                      zoomScale > 2.0,
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SideBySideView extends StatelessWidget {
  const _SideBySideView({
    required this.frame,
    required this.filterQuality,
    required this.controller,
  });

  final CompareFrameItem frame;
  final FilterQuality filterQuality;
  final TransformationController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                transformationController: controller,
                minScale: 1.0,
                maxScale: 8.0,
                child: Image.memory(
                  frame.frame1Bytes,
                  fit: BoxFit.contain,
                  filterQuality: filterQuality,
                  gaplessPlayback: true,
                ),
              ),
              const Positioned(
                top: 12,
                right: 12,
                child: _VideoNumberBadge(number: 1, color: AppColors.compareAccent),
              ),
            ],
          ),
        ),
        Container(width: 1, color: AppColors.border),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                transformationController: controller,
                minScale: 1.0,
                maxScale: 8.0,
                child: Image.memory(
                  frame.frame2Bytes,
                  fit: BoxFit.contain,
                  filterQuality: filterQuality,
                  gaplessPlayback: true,
                ),
              ),
              const Positioned(
                top: 12,
                left: 12,
                child: _VideoNumberBadge(
                  number: 2,
                  color: AppColors.compareSecondaryAccent,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WipeSliderView extends StatelessWidget {
  const _WipeSliderView({
    required this.frame,
    required this.wipePosition,
    required this.filterQuality,
    required this.controller,
    required this.onWipeChanged,
  });

  final CompareFrameItem frame;
  final double wipePosition;
  final FilterQuality filterQuality;
  final TransformationController controller;
  final ValueChanged<double> onWipeChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(1.0, double.infinity);
        final height = constraints.maxHeight.clamp(1.0, double.infinity);
        final dividerX = width * wipePosition;

        return Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              transformationController: controller,
              minScale: 1.0,
              maxScale: 8.0,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    frame.frame2Bytes,
                    fit: BoxFit.contain,
                    filterQuality: filterQuality,
                    gaplessPlayback: true,
                  ),
                  ClipRect(
                    clipper: _LeftFractionClipper(wipePosition),
                    child: Image.memory(
                      frame.frame1Bytes,
                      fit: BoxFit.contain,
                      filterQuality: filterQuality,
                      gaplessPlayback: true,
                    ),
                  ),
                ],
              ),
            ),
            const Positioned(
              top: 12,
              right: 12,
              child: IgnorePointer(
                child: _VideoNumberBadge(
                  number: 1,
                  color: AppColors.compareAccent,
                ),
              ),
            ),
            const Positioned(
              top: 12,
              left: 12,
              child: IgnorePointer(
                child: _VideoNumberBadge(
                  number: 2,
                  color: AppColors.compareSecondaryAccent,
                ),
              ),
            ),
            Positioned(
              left: dividerX - 1,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Container(width: 2, color: AppColors.text),
              ),
            ),
            Positioned(
              left: (dividerX - 22).clamp(0.0, width - 44),
              top: (height / 2) - 22,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) {
                  final next =
                      (dividerX + details.delta.dx) / width;
                  onWipeChanged(next);
                },
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: AppColors.text,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    '⇆',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.background,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AbToggleView extends StatelessWidget {
  const _AbToggleView({
    required this.frame,
    required this.showingVideoB,
    required this.filterQuality,
    required this.controller,
    required this.onToggleAB,
    required this.onHoldABChanged,
  });

  final CompareFrameItem frame;
  final bool showingVideoB;
  final FilterQuality filterQuality;
  final TransformationController controller;
  final VoidCallback onToggleAB;
  final ValueChanged<bool> onHoldABChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onToggleAB,
      onLongPressStart: (_) => onHoldABChanged(true),
      onLongPressEnd: (_) => onHoldABChanged(false),
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            transformationController: controller,
            minScale: 1.0,
            maxScale: 8.0,
            child: Image.memory(
              showingVideoB ? frame.frame2Bytes : frame.frame1Bytes,
              fit: BoxFit.contain,
              filterQuality: filterQuality,
              gaplessPlayback: true,
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: _VideoNumberBadge(
              number: showingVideoB ? 2 : 1,
              color: showingVideoB
                  ? AppColors.compareSecondaryAccent
                  : AppColors.compareAccent,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeatmapView extends StatelessWidget {
  const _HeatmapView({
    required this.frame,
    required this.filterQuality,
    required this.controller,
  });

  final CompareFrameItem frame;
  final FilterQuality filterQuality;
  final TransformationController controller;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        InteractiveViewer(
          transformationController: controller,
          minScale: 1.0,
          maxScale: 8.0,
          child: Image.memory(
            frame.heatmapBytes,
            fit: BoxFit.contain,
            filterQuality: filterQuality,
            gaplessPlayback: true,
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.card.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              AppStrings.compareModeHeatmapDesktop,
              style: const TextStyle(fontSize: 12, color: AppColors.text),
            ),
          ),
        ),
      ],
    );
  }
}

class _VideoNumberBadge extends StatelessWidget {
  const _VideoNumberBadge({
    required this.number,
    required this.color,
  });

  final int number;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$number',
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.onAccent,
        ),
      ),
    );
  }
}

class _LeftFractionClipper extends CustomClipper<Rect> {
  _LeftFractionClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) {
    return Rect.fromLTRB(0, 0, size.width * fraction, size.height);
  }

  @override
  bool shouldReclip(covariant _LeftFractionClipper oldClipper) {
    return oldClipper.fraction != fraction;
  }
}

/// Horizontal frame strip showing timestamps and per-frame winner dots.
class CompareFrameStrip extends StatelessWidget {
  const CompareFrameStrip({
    super.key,
    required this.frames,
    required this.selectedIndex,
    required this.onSelect,
    this.itemHeight = 56,
  });

  final List<CompareFrameItem> frames;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: itemHeight + 4,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: frames.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final frame = frames[index];
          final selected = index == selectedIndex;
          final dotColor = switch (frame.winner) {
            1 => AppColors.compareAccent,
            2 => AppColors.compareSecondaryAccent,
            _ => AppColors.mutedText,
          };

          return Material(
            color: AppColors.surfacePlaceholder,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelect(index),
              child: Container(
                width: 88,
                height: itemHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? AppColors.text : AppColors.border,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(
                      opacity: 0.45,
                      child: Image.memory(
                        frame.frame2Bytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            frame.timestampLabel,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
