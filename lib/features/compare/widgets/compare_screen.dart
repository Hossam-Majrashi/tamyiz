import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../models/compare_models.dart';
import '../services/compare_controller.dart';
import 'compare_visual_stage.dart';

/// Video Quality Compare screen implementing Desktop/Web 3-pane and Mobile 3-step flows.
class CompareScreen extends ConsumerStatefulWidget {
  const CompareScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends ConsumerState<CompareScreen> {
  final TransformationController _zoomController = TransformationController();

  @override
  void initState() {
    super.initState();
    _zoomController.addListener(_onTransformChanged);
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _zoomController.removeListener(_onTransformChanged);
    _zoomController.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _zoomController.value.getMaxScaleOnAxis();
    final current = ref.read(compareProvider).zoomScale;
    if ((scale - current).abs() > 0.05) {
      ref.read(compareProvider.notifier).setZoomScale(scale);
    }
  }

  void _applyZoomScale(double targetScale) {
    final clamped = targetScale.clamp(1.0, 8.0);
    if (clamped <= 1.01) {
      _zoomController.value = Matrix4.identity();
      ref.read(compareProvider.notifier).setZoomScale(1.0);
      return;
    }
    final matrix = Matrix4.identity()..scaleByDouble(clamped, clamped, 1.0, 1.0);
    _zoomController.value = matrix;
    ref.read(compareProvider.notifier).setZoomScale(clamped);
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return false;
    }
    if (ref.read(navigationProvider) != AppRoute.compare) return false;
    final state = ref.read(compareProvider);
    if (state.report == null) return false;

    final controller = ref.read(compareProvider.notifier);
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      if (state.visualMode != CompareVisualMode.abToggle) {
        controller.setVisualMode(CompareVisualMode.abToggle);
      } else {
        controller.toggleAB();
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      controller.prevFrame();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      controller.nextFrame();
      return true;
    }
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.add) {
      _applyZoomScale(state.zoomScale * 1.5);
      return true;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _applyZoomScale(state.zoomScale / 1.5);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(compareProvider);
    final controller = ref.read(compareProvider.notifier);

    ref.listen<CompareState>(compareProvider, (prev, next) {
      if (prev?.report != next.report && next.report != null) {
        _zoomController.value = Matrix4.identity();
      }
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 960;
        if (compact) {
          return _MobileCompareBody(
            state: state,
            controller: controller,
            zoomController: _zoomController,
            onApplyZoom: _applyZoomScale,
            onBackHome: widget.onBack,
          );
        }
        return _DesktopCompareBody(
          state: state,
          controller: controller,
          zoomController: _zoomController,
          onApplyZoom: _applyZoomScale,
          onBackHome: widget.onBack,
        );
      },
    );
  }
}

class _DesktopCompareBody extends StatelessWidget {
  const _DesktopCompareBody({
    required this.state,
    required this.controller,
    required this.zoomController,
    required this.onApplyZoom,
    required this.onBackHome,
  });

  final CompareState state;
  final CompareController controller;
  final TransformationController zoomController;
  final ValueChanged<double> onApplyZoom;
  final VoidCallback onBackHome;

  @override
  Widget build(BuildContext context) {
    final report = state.report;
    final frame = state.currentFrame;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Setup Panel (280px, matching Desktop.dc.html)
          SizedBox(
            width: 280,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ToolHeaderBar(
                  title: AppStrings.compareNewTitle,
                  onBack: onBackHome,
                ),
                const SizedBox(height: 12),
                _VideoSlotCard(
                  number: 1,
                  accent: AppColors.compareAccent,
                  slot: state.video1,
                  placeholder: AppStrings.compareChooseVideo1,
                  enabled: !state.isAnalyzing,
                  onTap: () => controller.pickVideoSlot(1),
                ),
                const SizedBox(height: 12),
                _VideoSlotCard(
                  number: 2,
                  accent: AppColors.compareSecondaryAccent,
                  slot: state.video2,
                  placeholder: AppStrings.compareChooseVideo2,
                  enabled: !state.isAnalyzing,
                  onTap: () => controller.pickVideoSlot(2),
                ),
                const SizedBox(height: 12),
                _DepthToggle(
                  selected: state.depth,
                  enabled: !state.isAnalyzing,
                  onChanged: controller.setDepth,
                ),
                const SizedBox(height: 12),
                if (state.isAnalyzing)
                  _AnalyzeProgressCard(
                    progress: state.analysisProgress,
                    stageLabel: state.stageLabel,
                    onCancel: controller.cancelAnalysis,
                  )
                else
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed:
                          state.canStart ? controller.startComparison : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.text,
                        foregroundColor: AppColors.background,
                        disabledBackgroundColor: AppColors.surfacePlaceholder,
                        disabledForegroundColor: AppColors.mutedText,
                      ),
                      child: Text(
                        report == null
                            ? AppStrings.compareStartButton
                            : AppStrings.compareRecompareButton,
                      ),
                    ),
                  ),
                if (state.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  _ErrorCard(message: state.errorMessage!),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Center Visual Stage + Frame Strip
          Expanded(
            child: report != null && frame != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _ModeSwitcher(
                            selected: state.visualMode,
                            compact: false,
                            onChanged: controller.setVisualMode,
                          ),
                          _ZoomToolbar(
                            zoomScale: state.zoomScale,
                            onZoomOut: () =>
                                onApplyZoom(state.zoomScale / 1.5),
                            onZoomIn: () => onApplyZoom(state.zoomScale * 1.5),
                            onReset: () => onApplyZoom(1.0),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        AppStrings.compareShortcutsHint,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.mutedText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      CompareVisualStage(
                        frame: frame,
                        mode: state.visualMode,
                        wipePosition: state.wipePosition,
                        showingVideoB: state.showingVideoB,
                        zoomScale: state.zoomScale,
                        transformationController: zoomController,
                        onWipeChanged: controller.setWipePosition,
                        onToggleAB: controller.toggleAB,
                        onHoldABChanged: controller.setShowingVideoB,
                        height: 460,
                      ),
                      const SizedBox(height: 12),
                      CompareFrameStrip(
                        frames: report.frames,
                        selectedIndex: state.selectedFrameIndex,
                        onSelect: controller.selectFrame,
                      ),
                    ],
                  )
                : _EmptyVisualWorkspace(
                    hasBothVideos: state.video1 != null && state.video2 != null,
                    isAnalyzing: state.isAnalyzing,
                  ),
          ),
          if (report != null) ...[
            const SizedBox(width: 16),
            SizedBox(
              width: 300,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _VerdictCard(report: report, compact: false),
                  const SizedBox(height: 12),
                  _ReasonsCard(reasons: report.localizedReasons, compact: false),
                  const SizedBox(height: 12),
                  _MetricsTableCard(report: report, compact: false),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MobileCompareBody extends StatelessWidget {
  const _MobileCompareBody({
    required this.state,
    required this.controller,
    required this.zoomController,
    required this.onApplyZoom,
    required this.onBackHome,
  });

  final CompareState state;
  final CompareController controller;
  final TransformationController zoomController;
  final ValueChanged<double> onApplyZoom;
  final VoidCallback onBackHome;

  @override
  Widget build(BuildContext context) {
    final report = state.report;
    final page = report == null ? CompareMobilePage.setup : state.mobilePage;

    if (page == CompareMobilePage.result && report != null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolHeaderBar(
              title: AppStrings.compareResultTitle,
              onBack: () => controller.setMobilePage(CompareMobilePage.setup),
            ),
            const SizedBox(height: 16),
            _VerdictCard(report: report, compact: true),
            const SizedBox(height: 16),
            _ReasonsCard(reasons: report.localizedReasons, compact: true),
            const SizedBox(height: 16),
            _MetricsTableCard(report: report, compact: true),
            const SizedBox(height: 20),
            SizedBox(
              height: 56,
              child: FilledButton(
                onPressed: () =>
                    controller.setMobilePage(CompareMobilePage.visual),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.text,
                  foregroundColor: AppColors.background,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  AppStrings.compareVisualTitle,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (page == CompareMobilePage.visual &&
        report != null &&
        state.currentFrame != null) {
      final frame = state.currentFrame!;
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolHeaderBar(
              title: AppStrings.compareVisualTitle,
              onBack: () => controller.setMobilePage(CompareMobilePage.result),
              trailing: _ZoomToolbar(
                zoomScale: state.zoomScale,
                onZoomOut: () => onApplyZoom(state.zoomScale / 1.5),
                onZoomIn: () => onApplyZoom(state.zoomScale * 1.5),
                onReset: () => onApplyZoom(1.0),
              ),
            ),
            const SizedBox(height: 14),
            _ModeSwitcher(
              selected: state.visualMode,
              compact: true,
              onChanged: controller.setVisualMode,
            ),
            const SizedBox(height: 14),
            CompareVisualStage(
              frame: frame,
              mode: state.visualMode,
              wipePosition: state.wipePosition,
              showingVideoB: state.showingVideoB,
              zoomScale: state.zoomScale,
              transformationController: zoomController,
              onWipeChanged: controller.setWipePosition,
              onToggleAB: controller.toggleAB,
              onHoldABChanged: controller.setShowingVideoB,
              height: 400,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    AppStrings.compareFrameCounter(
                      state.selectedFrameIndex + 1,
                      report.frames.length,
                      frame.timestampLabel,
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.mutedText,
                    ),
                  ),
                ),
                Text(
                  AppStrings.compareHoldToSwitch,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.mutedText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            CompareFrameStrip(
              frames: report.frames,
              selectedIndex: state.selectedFrameIndex,
              onSelect: controller.selectFrame,
              itemHeight: 64,
            ),
          ],
        ),
      );
    }

    // Mobile setup screen (matches Main.dc.html)
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ToolHeaderBar(
            title: AppStrings.compareNewTitle,
            onBack: onBackHome,
          ),
          const SizedBox(height: 16),
          _MobileVideoCard(
            number: 1,
            accent: AppColors.compareAccent,
            slot: state.video1,
            enabled: !state.isAnalyzing,
            onPick: () => controller.pickVideoSlot(1),
          ),
          const SizedBox(height: 16),
          _MobileVideoCard(
            number: 2,
            accent: AppColors.compareSecondaryAccent,
            slot: state.video2,
            enabled: !state.isAnalyzing,
            onPick: () => controller.pickVideoSlot(2),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    AppStrings.compareDepthTitle,
                    style: const TextStyle(fontSize: 14, color: AppColors.text),
                  ),
                ),
                const SizedBox(width: 8),
                _DepthToggle(
                  selected: state.depth,
                  enabled: !state.isAnalyzing,
                  onChanged: controller.setDepth,
                ),
              ],
            ),
          ),
          if (state.errorMessage != null) ...[
            const SizedBox(height: 12),
            _ErrorCard(message: state.errorMessage!),
          ],
          const SizedBox(height: 20),
          if (state.isAnalyzing)
            _AnalyzeProgressCard(
              progress: state.analysisProgress,
              stageLabel: state.stageLabel,
              onCancel: controller.cancelAnalysis,
            )
          else
            SizedBox(
              height: 56,
              child: FilledButton(
                onPressed: state.canStart ? controller.startComparison : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.text,
                  foregroundColor: AppColors.background,
                  disabledBackgroundColor: AppColors.surfacePlaceholder,
                  disabledForegroundColor: AppColors.mutedText,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  report == null
                      ? AppStrings.compareStartButton
                      : AppStrings.compareRecompareButton,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          if (report != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: () =>
                    controller.setMobilePage(CompareMobilePage.result),
                child: Text(AppStrings.compareShowPreviousResult),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VideoSlotCard extends StatelessWidget {
  const _VideoSlotCard({
    required this.number,
    required this.accent,
    required this.slot,
    required this.placeholder,
    required this.enabled,
    required this.onTap,
  });

  final int number;
  final Color accent;
  final CompareVideoSlot? slot;
  final String placeholder;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$number',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onAccent,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      slot?.file.fileName ?? placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      slot?.summaryLine ?? AppStrings.compareTapToPickVideo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.mutedText,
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
  }
}

class _MobileVideoCard extends StatelessWidget {
  const _MobileVideoCard({
    required this.number,
    required this.accent,
    required this.slot,
    required this.enabled,
    required this.onPick,
  });

  final int number;
  final Color accent;
  final CompareVideoSlot? slot;
  final bool enabled;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: enabled ? onPick : null,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$number',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onAccent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    AppStrings.compareVideoNumberLabel(number),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                height: 76,
                decoration: BoxDecoration(
                  color: AppColors.surfacePlaceholder,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  slot?.file.fileName ?? AppStrings.compareTapToPickSlot(number),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.mutedText,
                  ),
                ),
              ),
              if (slot != null) ...[
                const SizedBox(height: 10),
                Text(
                  slot!.summaryLine,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.mutedText,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DepthToggle extends StatelessWidget {
  const _DepthToggle({
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final CompareDepth selected;
  final bool enabled;
  final ValueChanged<CompareDepth> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final depth in CompareDepth.values)
          _DepthChip(
            label: depth.label,
            selected: selected == depth,
            onTap: enabled ? () => onChanged(depth) : null,
          ),
      ],
    );
  }
}

class _DepthChip extends StatelessWidget {
  const _DepthChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.text : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: selected
            ? BorderSide.none
            : const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                color: selected ? AppColors.background : AppColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeSwitcher extends StatelessWidget {
  const _ModeSwitcher({
    required this.selected,
    required this.compact,
    required this.onChanged,
  });

  final CompareVisualMode selected;
  final bool compact;
  final ValueChanged<CompareVisualMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(4),
      child: compact
          ? Row(
              children: [
                for (var i = 0; i < CompareVisualMode.values.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: _ModePill(
                      label: CompareVisualMode.values[i].mobileLabel,
                      selected: selected == CompareVisualMode.values[i],
                      onTap: () => onChanged(CompareVisualMode.values[i]),
                    ),
                  ),
                ],
              ],
            )
          : Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var i = 0; i < CompareVisualMode.values.length; i++)
                  _ModePill(
                    label: CompareVisualMode.values[i].desktopLabel,
                    selected: selected == CompareVisualMode.values[i],
                    onTap: () => onChanged(CompareVisualMode.values[i]),
                  ),
              ],
            ),
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.text : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.background : AppColors.mutedText,
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomToolbar extends StatelessWidget {
  const _ZoomToolbar({
    required this.zoomScale,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onReset,
  });

  final double zoomScale;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SmallToolButton(label: '−', onTap: onZoomOut),
        const SizedBox(width: 4),
        _SmallToolButton(
          label: '${zoomScale.toStringAsFixed(1).replaceAll('.0', '')}×',
          onTap: onReset,
        ),
        const SizedBox(width: 4),
        _SmallToolButton(label: '+', onTap: onZoomIn),
      ],
    );
  }
}

class _SmallToolButton extends StatelessWidget {
  const _SmallToolButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.text),
          ),
        ),
      ),
    );
  }
}

class _VerdictCard extends StatelessWidget {
  const _VerdictCard({required this.report, required this.compact});

  final CompareReport report;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = switch (report.winner) {
      1 => AppColors.compareAccent,
      2 => AppColors.compareSecondaryAccent,
      _ => AppColors.text,
    };
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(compact ? 16 : 14),
        border: Border.all(color: accent),
      ),
      padding: EdgeInsets.all(compact ? 20 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.compareVerdictSection,
            style: TextStyle(
              fontSize: compact ? 13 : 12,
              color: AppColors.mutedText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            report.verdictTitle,
            style: TextStyle(
              fontSize: compact ? 30 : 26,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            report.confidenceSummary,
            style: TextStyle(
              fontSize: compact ? 13 : 12,
              color: AppColors.mutedText,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReasonsCard extends StatelessWidget {
  const _ReasonsCard({required this.reasons, required this.compact});

  final List<String> reasons;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(compact ? 16 : 14),
        border: Border.all(color: AppColors.border),
      ),
      padding: EdgeInsets.all(compact ? 16 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.compareReasonsSection,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 8),
          for (final reason in reasons)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '• $reason',
                style: TextStyle(
                  fontSize: compact ? 14 : 13,
                  color: AppColors.text,
                  height: 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricsTableCard extends StatelessWidget {
  const _MetricsTableCard({required this.report, required this.compact});

  final CompareReport report;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final winColor = switch (report.winner) {
      1 => AppColors.compareAccent,
      2 => AppColors.compareSecondaryAccent,
      _ => AppColors.text,
    };

    final br1 = '${(report.video1BitrateKbps / 1000).toStringAsFixed(1)} Mbps';
    final br2 = '${(report.video2BitrateKbps / 1000).toStringAsFixed(1)} Mbps';
    final fps1 = report.video1Fps > 0 ? '${report.video1Fps.round()}' : '—';
    final fps2 = report.video2Fps > 0 ? '${report.video2Fps.round()}' : '—';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(compact ? 16 : 14),
        border: Border.all(color: AppColors.border),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 16 : 14,
        vertical: 4,
      ),
      child: Column(
        children: [
          _MetricRow(
            label: AppStrings.compareMetricHeader,
            v1: '1',
            v2: '2',
            isHeader: true,
            compact: compact,
            winner: 0,
            winColor: winColor,
          ),
          _MetricRow(
            label: AppStrings.compareMetricEffectiveRes,
            v1: report.effectiveRes1Label,
            v2: report.effectiveRes2Label,
            compact: compact,
            winner: report.effectiveHeight1 == report.effectiveHeight2
                ? report.winner
                : (report.effectiveHeight1 > report.effectiveHeight2 ? 1 : 2),
            winColor: winColor,
          ),
          _MetricRow(
            label: AppStrings.compareMetricSharpness,
            v1: report.sharpness1.round().toString(),
            v2: report.sharpness2.round().toString(),
            compact: compact,
            winner: (report.sharpness1 - report.sharpness2).abs() < 1
                ? report.winner
                : (report.sharpness1 > report.sharpness2 ? 1 : 2),
            winColor: winColor,
          ),
          _MetricRow(
            label: AppStrings.compareMetricBlockiness,
            v1: report.blockiness1.toStringAsFixed(2),
            v2: report.blockiness2.toStringAsFixed(2),
            compact: compact,
            winner: (report.blockiness1 - report.blockiness2).abs() < 0.01
                ? report.winner
                : (report.blockiness1 < report.blockiness2 ? 1 : 2),
            winColor: winColor,
          ),
          _MetricRow(
            label: AppStrings.compareMetricBitrate,
            v1: br1,
            v2: br2,
            compact: compact,
            winner: report.video1BitrateKbps == report.video2BitrateKbps
                ? report.winner
                : (report.video1BitrateKbps > report.video2BitrateKbps ? 1 : 2),
            winColor: winColor,
          ),
          _MetricRow(
            label: AppStrings.compareMetricCodec,
            v1: report.video1Codec,
            v2: report.video2Codec,
            compact: compact,
            winner: report.winner,
            winColor: winColor,
          ),
          _MetricRow(
            label: AppStrings.compareMetricActualFps,
            v1: fps1,
            v2: fps2,
            compact: compact,
            winner: report.winner,
            winColor: winColor,
          ),
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.v1,
    required this.v2,
    this.isHeader = false,
    required this.compact,
    required this.winner,
    required this.winColor,
  });

  final String label;
  final String v1;
  final String v2;
  final bool isHeader;
  final bool compact;
  final int winner;
  final Color winColor;

  @override
  Widget build(BuildContext context) {
    final fontSize = isHeader ? (compact ? 13.0 : 12.0) : (compact ? 14.0 : 13.0);
    return Container(
      decoration: isHeader
          ? null
          : const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
      padding: EdgeInsets.symmetric(vertical: compact ? 10 : 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: fontSize, color: AppColors.mutedText),
            ),
          ),
          SizedBox(
            width: 72,
            child: Text(
              v1,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: !isHeader && winner == 1 ? FontWeight.w600 : FontWeight.w400,
                color: isHeader
                    ? AppColors.mutedText
                    : (winner == 1 ? winColor : AppColors.text),
              ),
            ),
          ),
          SizedBox(
            width: 72,
            child: Text(
              v2,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: !isHeader && winner == 2 ? FontWeight.w600 : FontWeight.w400,
                color: isHeader
                    ? AppColors.mutedText
                    : (winner == 2 ? winColor : AppColors.text),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnalyzeProgressCard extends StatelessWidget {
  const _AnalyzeProgressCard({
    required this.progress,
    required this.stageLabel,
    required this.onCancel,
  });

  final double progress;
  final String stageLabel;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            value: progress > 0 ? progress : null,
            color: AppColors.compareAccent,
            backgroundColor: AppColors.surfacePlaceholder,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 10),
          Text(
            stageLabel.isNotEmpty
                ? '${AppStrings.localizeCompareStage(stageLabel)} (${(progress * 100).round()}%)'
                : AppStrings.compareAnalyzingPercent((progress * 100).round()),
            style: const TextStyle(fontSize: 12, color: AppColors.mutedText),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: onCancel,
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
              child: Text(AppStrings.cancelLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyVisualWorkspace extends StatelessWidget {
  const _EmptyVisualWorkspace({
    required this.hasBothVideos,
    required this.isAnalyzing,
  });

  final bool hasBothVideos;
  final bool isAnalyzing;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 520,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Text(
        isAnalyzing
            ? AppStrings.compareEmptyAnalyzing
            : hasBothVideos
                ? AppStrings.compareEmptyReady
                : AppStrings.compareEmptyNeedTwo,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 15,
          color: AppColors.mutedText,
          height: 1.6,
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger),
      ),
      padding: const EdgeInsets.all(12),
      child: Text(
        message,
        style: const TextStyle(fontSize: 13, color: AppColors.danger),
      ),
    );
  }
}
