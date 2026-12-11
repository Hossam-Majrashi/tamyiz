import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_icons.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../models/cover_editor_models.dart';
import '../services/cover_editor_controller.dart';

/// Full Cover Editor screen supporting MP3, M4A, FLAC, MP4, and MKV.
class CoverEditorScreen extends ConsumerStatefulWidget {
  const CoverEditorScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<CoverEditorScreen> createState() => _CoverEditorScreenState();
}

class _CoverEditorScreenState extends ConsumerState<CoverEditorScreen> {
  final _titleController = TextEditingController();
  final _artistController = TextEditingController();
  final _albumController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    super.dispose();
  }

  void _syncTextControllers(CoverEditorState state) {
    if (_titleController.text != state.title) {
      _titleController.value = TextEditingValue(
        text: state.title,
        selection: TextSelection.collapsed(offset: state.title.length),
      );
    }
    if (_artistController.text != state.artist) {
      _artistController.value = TextEditingValue(
        text: state.artist,
        selection: TextSelection.collapsed(offset: state.artist.length),
      );
    }
    if (_albumController.text != state.album) {
      _albumController.value = TextEditingValue(
        text: state.album,
        selection: TextSelection.collapsed(offset: state.album.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(coverEditorProvider);
    final controller = ref.read(coverEditorProvider.notifier);

    ref.listen<CoverEditorState>(coverEditorProvider, (prev, next) {
      if (prev?.media != next.media ||
          prev?.title != next.title ||
          prev?.artist != next.artist ||
          prev?.album != next.album) {
        _syncTextControllers(next);
      }
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 840;
        final media = state.media;

        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 20 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ToolHeaderBar(
                title: AppStrings.navCoverEditorFull,
                onBack: widget.onBack,
                trailing: compact && media == null
                    ? null
                    : OutlinedButton(
                        onPressed:
                            state.isSaving ? null : controller.pickAndLoadFile,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(AppStrings.coverOpenFile),
                      ),
              ),
              if (state.errorMessage != null) ...[
                const SizedBox(height: 12),
                _FeedbackBanner(
                  message: state.errorMessage!,
                  color: AppColors.danger,
                ),
              ] else if (state.statusMessage != null) ...[
                const SizedBox(height: 12),
                _FeedbackBanner(
                  message: state.statusMessage!,
                  color: AppColors.coverEditorAccent,
                ),
              ],
              const SizedBox(height: 20),
              if (state.isLoadingFile)
                _LoadingFileCard()
              else if (media == null)
                _EmptyPickCard(onPick: controller.pickAndLoadFile)
              else if (compact)
                _MobileCoverEditorBody(
                  state: state,
                  controller: controller,
                  titleController: _titleController,
                  artistController: _artistController,
                  albumController: _albumController,
                )
              else
                _DesktopCoverEditorBody(
                  state: state,
                  controller: controller,
                  titleController: _titleController,
                  artistController: _artistController,
                  albumController: _albumController,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DesktopCoverEditorBody extends StatelessWidget {
  const _DesktopCoverEditorBody({
    required this.state,
    required this.controller,
    required this.titleController,
    required this.artistController,
    required this.albumController,
  });

  final CoverEditorState state;
  final CoverEditorController controller;
  final TextEditingController titleController;
  final TextEditingController artistController;
  final TextEditingController albumController;

  @override
  Widget build(BuildContext context) {
    final media = state.media!;
    return Center(
      child: Wrap(
        spacing: 20,
        runSpacing: 20,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.start,
        children: [
          Container(
            width: 340,
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppStrings.coverCurrentTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: _CoverPreviewBox(
                    bytes: state.displayCoverBytes,
                    fitMode: state.fitMode,
                    width: media.isVideo ? 300 : 220,
                    aspectRatio: media.isVideo ? 16 / 9 : 3 / 4,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _formatCoverStats(state),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.mutedText,
                  ),
                ),
                const SizedBox(height: 12),
                _FitModeToggle(
                  fitMode: state.fitMode,
                  onChanged: controller.setFitMode,
                ),
                if (media.isVideo) ...[
                  const SizedBox(height: 12),
                  _VideoFrameCaptureSection(
                    state: state,
                    controller: controller,
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed:
                        state.isSaving ? null : controller.pickNewCoverImage,
                    child: Text(AppStrings.coverChooseNewImage),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: FilledButton(
                          onPressed: state.hasCover && !state.isSaving
                              ? controller.downloadCover
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.coverEditorAccent,
                            foregroundColor: AppColors.onAccent,
                            disabledBackgroundColor:
                                AppColors.surfacePlaceholder,
                            disabledForegroundColor: AppColors.mutedText,
                          ),
                          child: Text(AppStrings.coverDownload),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed: state.hasCover && !state.isSaving
                            ? controller.deleteCover
                            : null,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: Text(AppStrings.deleteLabel),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            width: 440,
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.all(20),
            child: _MetadataSection(
              state: state,
              controller: controller,
              titleController: titleController,
              artistController: artistController,
              albumController: albumController,
              compactSaveButton: false,
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileCoverEditorBody extends StatelessWidget {
  const _MobileCoverEditorBody({
    required this.state,
    required this.controller,
    required this.titleController,
    required this.artistController,
    required this.albumController,
  });

  final CoverEditorState state;
  final CoverEditorController controller;
  final TextEditingController titleController;
  final TextEditingController artistController;
  final TextEditingController albumController;

  @override
  Widget build(BuildContext context) {
    final media = state.media!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: media.isVideo
              ? _CoverPreviewBox(
                  bytes: state.displayCoverBytes,
                  fitMode: state.fitMode,
                  width: double.infinity,
                  aspectRatio: 16 / 9,
                )
              : _CoverPreviewBox(
                  bytes: state.displayCoverBytes,
                  fitMode: state.fitMode,
                  width: 150,
                  aspectRatio: 3 / 4,
                ),
        ),
        const SizedBox(height: 10),
        Text(
          _formatCoverStats(state),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.mutedText),
        ),
        const SizedBox(height: 10),
        _FitModeToggle(
          fitMode: state.fitMode,
          onChanged: controller.setFitMode,
        ),
        if (media.isVideo) ...[
          const SizedBox(height: 10),
          _VideoFrameCaptureSection(
            state: state,
            controller: controller,
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed:
                      state.isSaving ? null : controller.pickNewCoverImage,
                  child: Text(AppStrings.coverShortNewImage),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: state.hasCover && !state.isSaving
                      ? controller.downloadCover
                      : null,
                  child: Text(AppStrings.coverShortDownload),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 44,
              child: OutlinedButton(
                onPressed: state.hasCover && !state.isSaving
                    ? controller.deleteCover
                    : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text(AppStrings.deleteLabel),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _MetadataSection(
          state: state,
          controller: controller,
          titleController: titleController,
          artistController: artistController,
          albumController: albumController,
          compactSaveButton: true,
        ),
      ],
    );
  }
}

class _MetadataSection extends StatelessWidget {
  const _MetadataSection({
    required this.state,
    required this.controller,
    required this.titleController,
    required this.artistController,
    required this.albumController,
    required this.compactSaveButton,
  });

  final CoverEditorState state;
  final CoverEditorController controller;
  final TextEditingController titleController;
  final TextEditingController artistController;
  final TextEditingController albumController;
  final bool compactSaveButton;

  @override
  Widget build(BuildContext context) {
    final media = state.media!;
    final formatBadge = media.isVideo
        ? '${media.formatName} · ${AppStrings.coverVideoTag}'
        : media.formatName;
    final thirdBadge = media.isVideo && media.videoWidth > 0
        ? '${media.videoWidth}×${media.videoHeight}'
        : media.bitrateKbps > 0
            ? '${media.bitrateKbps} kbps'
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          media.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _InfoBadge(
              label: formatBadge,
              borderColor: AppColors.compareAccent,
              textColor: AppColors.compareAccent,
            ),
            if (media.durationMs > 0)
              _InfoBadge(label: _formatDuration(media.durationMs)),
            if (thirdBadge != null) _InfoBadge(label: thirdBadge),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          AppStrings.coverMetadataTitle,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 10),
        _LabeledInput(
          label: AppStrings.coverFieldTitle,
          controller: titleController,
          enabled: !state.isSaving,
          onChanged: controller.updateTitle,
        ),
        const SizedBox(height: 12),
        _LabeledInput(
          label: AppStrings.coverFieldArtist,
          controller: artistController,
          enabled: !state.isSaving,
          onChanged: controller.updateArtist,
        ),
        const SizedBox(height: 12),
        _LabeledInput(
          label: AppStrings.coverFieldAlbum,
          controller: albumController,
          enabled: !state.isSaving,
          onChanged: controller.updateAlbum,
        ),
        const SizedBox(height: 18),
        if (state.isSaving) ...[
          LinearProgressIndicator(
            value: state.saveProgress > 0 ? state.saveProgress : null,
            color: AppColors.coverEditorAccent,
            backgroundColor: AppColors.surfacePlaceholder,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.coverSavingProgress(
                    (state.saveProgress * 100).round(),
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.mutedText,
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: controller.cancelActiveSave,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  child: Text(AppStrings.cancelLabel),
                ),
              ),
            ],
          ),
        ] else
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: controller.saveChanges,
              style: FilledButton.styleFrom(
                backgroundColor: compactSaveButton
                    ? AppColors.coverEditorAccent
                    : AppColors.text,
                foregroundColor: compactSaveButton
                    ? AppColors.onAccent
                    : AppColors.background,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                compactSaveButton
                    ? AppStrings.coverSaveCompact
                    : AppStrings.coverSaveFull,
              ),
            ),
          ),
      ],
    );
  }
}

class _VideoFrameCaptureSection extends StatelessWidget {
  const _VideoFrameCaptureSection({
    required this.state,
    required this.controller,
  });

  final CoverEditorState state;
  final CoverEditorController controller;

  @override
  Widget build(BuildContext context) {
    final media = state.media!;
    final maxMs = media.durationMs > 0 ? media.durationMs.toDouble() : 1000.0;
    final currentMs = state.frameSliderMs.clamp(0.0, maxMs);

    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.coverCaptureFrameTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${_formatDuration(currentMs.round())} / ${_formatDuration(media.durationMs)}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.mutedText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (state.capturedFrameBytes != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: AppColors.surfacePlaceholder,
                      child: Image.memory(
                        state.capturedFrameBytes!,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      ),
                    ),
                    if (state.isCapturingFrame)
                      Container(
                        color: AppColors.background.withValues(alpha: 0.45),
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.coverEditorAccent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.coverEditorAccent,
              inactiveTrackColor: AppColors.border,
              thumbColor: AppColors.coverEditorAccent,
              overlayColor: AppColors.coverEditorAccent.withValues(alpha: 0.2),
            ),
            child: Slider(
              min: 0,
              max: maxMs,
              value: currentMs,
              onChanged: state.isSaving ? null : controller.onFrameSliderChanged,
            ),
          ),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: state.isSaving || state.isCapturingFrame
                  ? null
                  : controller.useCapturedFrameAsCover,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.coverEditorAccent,
                side: const BorderSide(color: AppColors.coverEditorAccent),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(AppStrings.coverUseThisFrame),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverPreviewBox extends StatelessWidget {
  const _CoverPreviewBox({
    required this.bytes,
    required this.fitMode,
    required this.width,
    required this.aspectRatio,
  });

  final Uint8List? bytes;
  final CoverFitMode fitMode;
  final double width;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            color: AppColors.surfacePlaceholder,
            alignment: Alignment.center,
            child: bytes != null && bytes!.isNotEmpty
                ? Image.memory(
                    bytes!,
                    fit: fitMode == CoverFitMode.contain
                        ? BoxFit.contain
                        : BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    gaplessPlayback: true,
                  )
                : Text(
                    AppStrings.coverNoCoverImage,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.mutedText,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _FitModeToggle extends StatelessWidget {
  const _FitModeToggle({
    required this.fitMode,
    required this.onChanged,
  });

  final CoverFitMode fitMode;
  final ValueChanged<CoverFitMode> onChanged;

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
          Expanded(
            child: _SegmentButton(
              label: AppStrings.coverContainLabel,
              selected: fitMode == CoverFitMode.contain,
              onTap: () => onChanged(CoverFitMode.contain),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SegmentButton(
              label: AppStrings.coverFillLabel,
              selected: fitMode == CoverFitMode.fill,
              onTap: () => onChanged(CoverFitMode.fill),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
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
      color: selected ? AppColors.coverEditorAccent : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.onAccent : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _LabeledInput extends StatelessWidget {
  const _LabeledInput({
    required this.label,
    required this.controller,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.mutedText,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 44,
          child: TextField(
            controller: controller,
            enabled: enabled,
            onChanged: onChanged,
            style: const TextStyle(fontSize: 15, color: AppColors.text),
            decoration: const InputDecoration(
              filled: true,
              fillColor: AppColors.surfaceElevated,
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoBadge extends StatelessWidget {
  const _InfoBadge({
    required this.label,
    this.borderColor = AppColors.border,
    this.textColor = AppColors.text,
  });

  final String label;
  final Color borderColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, color: textColor),
      ),
    );
  }
}

class _EmptyPickCard extends StatelessWidget {
  const _EmptyPickCard({required this.onPick});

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
                  color: AppColors.coverEditorAccent,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const AppRouteIcon(
                  route: AppRoute.coverEditor,
                  color: AppColors.onAccent,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.coverEmptyTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.coverEmptyBody,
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
                    backgroundColor: AppColors.coverEditorAccent,
                    foregroundColor: AppColors.onAccent,
                  ),
                  child: Text(AppStrings.coverOpenFile),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingFileCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppColors.coverEditorAccent),
            const SizedBox(height: 16),
            Text(
              AppStrings.coverLoadingProbe,
              style: const TextStyle(fontSize: 14, color: AppColors.text),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.message, required this.color});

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

String _formatCoverStats(CoverEditorState state) {
  final bytes = state.displayCoverBytes;
  if (bytes == null || bytes.isEmpty) {
    return AppStrings.coverNoCoverSummary;
  }
  final kb = (bytes.length / 1024).toStringAsFixed(1);
  final w = state.displayCoverWidth;
  final h = state.displayCoverHeight;
  if (w > 0 && h > 0) {
    return '$w×$h · $kb KB';
  }
  return '$kb KB';
}

String _formatDuration(int ms) {
  final totalSeconds = (ms / 1000).floor().clamp(0, 360000);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss';
  }
  return '$minutes:$ss';
}
