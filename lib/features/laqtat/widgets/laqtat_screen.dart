import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_icons.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../models/laqtat_models.dart';
import '../services/laqtat_controller.dart';

/// Laqtat screen for extracting 4/8/16 evenly spaced frames and exporting a contact sheet.
class LaqtatScreen extends ConsumerStatefulWidget {
  const LaqtatScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<LaqtatScreen> createState() => _LaqtatScreenState();
}

class _LaqtatScreenState extends ConsumerState<LaqtatScreen> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyR) return false;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return false;
    }
    if (ref.read(navigationProvider) != AppRoute.laqtat) return false;
    final state = ref.read(laqtatProvider);
    if (!state.hasProject || state.isExporting) return false;
    ref.read(laqtatProvider.notifier).regenerate();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(laqtatProvider);
    final controller = ref.read(laqtatProvider.notifier);
    final project = state.project;
    final sourceFile = state.sourceFile;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 860;
        final headerTitle = sourceFile?.fileName ?? AppStrings.navLaqtat;

        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 20 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ToolHeaderBar(
                title: headerTitle,
                onBack: widget.onBack,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.hasProject)
                      SizedBox(
                        height: 44,
                        child: TextButton(
                          onPressed:
                              state.isExporting ? null : controller.clearProject,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                          ),
                          child: Text(AppStrings.deleteLabel),
                        ),
                      ),
                    if (!compact || !state.hasProject)
                      OutlinedButton(
                        onPressed:
                            state.isExporting ? null : controller.pickVideo,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                        ),
                        child: Text(AppStrings.laqtatOpenVideo),
                      ),
                  ],
                ),
              ),
              if (state.errorMessage != null) ...[
                const SizedBox(height: 12),
                _Banner(
                  message: state.errorMessage!,
                  color: AppColors.danger,
                ),
              ] else if (state.statusMessage != null) ...[
                const SizedBox(height: 12),
                _Banner(
                  message: state.statusMessage!,
                  color: AppColors.laqtatAccent,
                ),
              ],
              if (state.isExtracting) ...[
                const SizedBox(height: 12),
                _ExtractionProgressCard(
                  progress: state.extractProgress,
                  count: state.frameCount.count,
                  onCancel: controller.cancelExtraction,
                ),
              ],
              const SizedBox(height: 16),
              if (!state.hasProject && project == null)
                _EmptyVideoCard(onPick: controller.pickVideo)
              else if (project == null)
                _WaitingFramesPlaceholder()
              else if (compact)
                _MobileLaqtatBody(
                  state: state,
                  project: project,
                  controller: controller,
                )
              else
                _DesktopLaqtatBody(
                  state: state,
                  project: project,
                  controller: controller,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DesktopLaqtatBody extends StatelessWidget {
  const _DesktopLaqtatBody({
    required this.state,
    required this.project,
    required this.controller,
  });

  final LaqtatState state;
  final LaqtatProjectResult project;
  final LaqtatController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _FramesGridCard(
            frames: project.frames,
            compact: false,
            aspectRatio: _safeAspectRatio(project),
          ),
        ),
        const SizedBox(width: 16),
        SizedBox(
          width: 280,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.laqtatDetailsTitle,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _DetailRow(
                      label: AppStrings.laqtatDurationLabel,
                      value: formatMediaDuration(project.durationMs),
                    ),
                    const SizedBox(height: 4),
                    _DetailRow(
                      label: AppStrings.laqtatResolutionLabel,
                      value: '${project.videoWidth}×${project.videoHeight}',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                AppStrings.laqtatShotsCountValue(project.frames.length),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: project.frames.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  mainAxisExtent: 28,
                ),
                itemBuilder: (context, index) {
                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      project.frames[index].timestampLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.text,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              Text(
                AppStrings.laqtatShotsCountTitle,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              _FrameCountSegmented(
                selected: state.frameCount,
                enabled: !state.isExporting,
                onChanged: controller.setFrameCount,
              ),
              const SizedBox(height: 14),
              Text(
                AppStrings.laqtatGridQualityTitle,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              _QualitySegmented(
                selected: state.quality,
                enabled: !state.isExporting,
                onChanged: controller.setQuality,
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: state.isExporting ? null : controller.regenerate,
                  child: Text(AppStrings.laqtatRegenerateFull),
                ),
              ),
              const SizedBox(height: 8),
              _ExportButtonsRow(
                isExporting: state.isExporting || state.isExtracting,
                buttonHeight: 44,
                onExportPng: () => controller.exportSheet(isPng: true),
                onExportJpg: () => controller.exportSheet(isPng: false),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MobileLaqtatBody extends StatelessWidget {
  const _MobileLaqtatBody({
    required this.state,
    required this.project,
    required this.controller,
  });

  final LaqtatState state;
  final LaqtatProjectResult project;
  final LaqtatController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FramesGridCard(
          frames: project.frames,
          compact: true,
          aspectRatio: _safeAspectRatio(project),
        ),
        const SizedBox(height: 12),
        Text(
          '${formatMediaDuration(project.durationMs)} · '
          '${project.videoWidth}×${project.videoHeight} · '
          '${AppStrings.laqtatShotsCountValue(project.frames.length)}',
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.mutedText,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          AppStrings.laqtatShotsCountTitle,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 6),
        _FrameCountSegmented(
          selected: state.frameCount,
          enabled: !state.isExporting,
          onChanged: controller.setFrameCount,
        ),
        const SizedBox(height: 12),
        Text(
          AppStrings.laqtatGridQualityTitle,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 6),
        _QualitySegmented(
          selected: state.quality,
          enabled: !state.isExporting,
          onChanged: controller.setQuality,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: state.isExporting ? null : controller.regenerate,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: Text(AppStrings.laqtatRegenerateShort),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ExportButtonsRow(
                isExporting: state.isExporting || state.isExtracting,
                buttonHeight: 48,
                onExportPng: () => controller.exportSheet(isPng: true),
                onExportJpg: () => controller.exportSheet(isPng: false),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FramesGridCard extends StatelessWidget {
  const _FramesGridCard({
    required this.frames,
    required this.compact,
    required this.aspectRatio,
  });

  final List<LaqtatFrameTile> frames;
  final bool compact;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final columns = frames.length <= 4 ? 2 : 4;
    final pad = compact ? 6.0 : 8.0;
    final gap = compact ? 4.0 : 6.0;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: EdgeInsets.all(pad),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: frames.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: gap,
          mainAxisSpacing: gap,
          childAspectRatio: aspectRatio,
        ),
        itemBuilder: (context, index) {
          final tile = frames[index];
          return ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  color: AppColors.surfacePlaceholder,
                  child: Image.memory(
                    tile.jpegBytes,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                ),
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.onAccent.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      tile.timestampLabel,
                      style: TextStyle(
                        fontSize: compact ? 8 : 11,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FrameCountSegmented extends StatelessWidget {
  const _FrameCountSegmented({
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final LaqtatFrameCount selected;
  final bool enabled;
  final ValueChanged<LaqtatFrameCount> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (var i = 0; i < LaqtatFrameCount.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: _SegmentPill(
                label: '${LaqtatFrameCount.values[i].count}',
                selected: selected == LaqtatFrameCount.values[i],
                onTap: enabled
                    ? () => onChanged(LaqtatFrameCount.values[i])
                    : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QualitySegmented extends StatelessWidget {
  const _QualitySegmented({
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final LaqtatQuality selected;
  final bool enabled;
  final ValueChanged<LaqtatQuality> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (var i = 0; i < LaqtatQuality.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: _SegmentPill(
                label: LaqtatQuality.values[i].label,
                selected: selected == LaqtatQuality.values[i],
                onTap:
                    enabled ? () => onChanged(LaqtatQuality.values[i]) : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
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
      color: selected ? AppColors.laqtatAccent : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.onAccent : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExportButtonsRow extends StatelessWidget {
  const _ExportButtonsRow({
    required this.isExporting,
    required this.buttonHeight,
    required this.onExportPng,
    required this.onExportJpg,
  });

  final bool isExporting;
  final double buttonHeight;
  final VoidCallback onExportPng;
  final VoidCallback onExportJpg;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: buttonHeight,
            child: FilledButton(
              onPressed: isExporting ? null : onExportPng,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.laqtatAccent,
                foregroundColor: AppColors.onAccent,
                disabledBackgroundColor: AppColors.surfacePlaceholder,
                disabledForegroundColor: AppColors.mutedText,
              ),
              child: Text(AppStrings.laqtatDownloadPng),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: buttonHeight,
          child: OutlinedButton(
            onPressed: isExporting ? null : onExportJpg,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            child: const Text('JPG'),
          ),
        ),
      ],
    );
  }
}

class _ExtractionProgressCard extends StatelessWidget {
  const _ExtractionProgressCard({
    required this.progress,
    required this.count,
    required this.onCancel,
  });

  final double progress;
  final int count;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            value: progress > 0 ? progress : null,
            color: AppColors.laqtatAccent,
            backgroundColor: AppColors.surfacePlaceholder,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.laqtatExtractingProgress(
                    count,
                    (progress * 100).round(),
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.mutedText,
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: onCancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  child: Text(AppStrings.cancelLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyVideoCard extends StatelessWidget {
  const _EmptyVideoCard({required this.onPick});

  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.laqtatAccent,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const AppRouteIcon(
                  route: AppRoute.laqtat,
                  color: AppColors.onAccent,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.laqtatEmptyTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.laqtatEmptyBody,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.mutedText,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                width: 200,
                child: FilledButton(
                  onPressed: onPick,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.laqtatAccent,
                    foregroundColor: AppColors.onAccent,
                  ),
                  child: Text(AppStrings.laqtatOpenVideo),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaitingFramesPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 240,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      alignment: Alignment.center,
      child: Text(
        AppStrings.laqtatPreparing,
        style: const TextStyle(fontSize: 14, color: AppColors.mutedText),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: label,
            style: const TextStyle(fontSize: 13, color: AppColors.mutedText),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(fontSize: 13, color: AppColors.text),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message, required this.color});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        message,
        style: TextStyle(fontSize: 13, color: color),
      ),
    );
  }
}

double _safeAspectRatio(LaqtatProjectResult project) {
  if (project.videoWidth > 0 && project.videoHeight > 0) {
    return (project.videoWidth / project.videoHeight).clamp(0.5, 2.5);
  }
  return 16 / 9;
}
