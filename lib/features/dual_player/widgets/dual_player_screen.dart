import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../../cover_editor/models/cover_editor_models.dart';
import '../models/dual_player_models.dart';
import '../services/dual_player_controller.dart';

/// Synchronized 50/50 split-screen dual video player with shared seek bar and Spacebar toggle.
class DualPlayerScreen extends ConsumerStatefulWidget {
  const DualPlayerScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<DualPlayerScreen> createState() => _DualPlayerScreenState();
}

class _DualPlayerScreenState extends ConsumerState<DualPlayerScreen> {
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
    if (ref.read(navigationProvider) != AppRoute.dualPlayer) return false;

    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.widget is EditableText) return false;

    final state = ref.read(dualPlayerProvider);
    if (!state.isReady) return false;

    final controller = ref.read(dualPlayerProvider.notifier);
    if (event.logicalKey == LogicalKeyboardKey.space) {
      controller.togglePlayPause();
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      final isRtl = Directionality.of(context) == TextDirection.rtl;
      controller.seekRelative(isRtl ? -5000 : 5000);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      final isRtl = Directionality.of(context) == TextDirection.rtl;
      controller.seekRelative(isRtl ? 5000 : -5000);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dualPlayerProvider);
    final controller = ref.read(dualPlayerProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final maxW = compact ? 720 : 960;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: ToolHeaderBar(
                  title: AppStrings.navDualPlayerFull,
                  onBack: widget.onBack,
                ),
              ),
            if (state.errorMessage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.danger),
                ),
                child: Text(
                  state.errorMessage!,
                  style: const TextStyle(fontSize: 13, color: AppColors.danger),
                ),
              ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _SplitVideoPane(
                      slotNumber: 1,
                      accentColor: AppColors.dualPlayerAccent,
                      file: state.video1,
                      frame: state.frame1,
                      resLabel: state.sessionInfo != null
                          ? '${state.sessionInfo!.srcWidth1}×${state.sessionInfo!.srcHeight1}'
                          : null,
                      isOpening: state.isOpening,
                      compact: compact,
                      onPick: () =>
                          controller.pickVideoSlot(1, maxWidth: maxW),
                      onTogglePlay: controller.togglePlayPause,
                    ),
                  ),
                  Container(width: 1, color: AppColors.border),
                  Expanded(
                    child: _SplitVideoPane(
                      slotNumber: 2,
                      accentColor: AppColors.compareSecondaryAccent,
                      file: state.video2,
                      frame: state.frame2,
                      resLabel: state.sessionInfo != null
                          ? '${state.sessionInfo!.srcWidth2}×${state.sessionInfo!.srcHeight2}'
                          : null,
                      isOpening: state.isOpening,
                      compact: compact,
                      onPick: () =>
                          controller.pickVideoSlot(2, maxWidth: maxW),
                      onTogglePlay: controller.togglePlayPause,
                    ),
                  ),
                ],
              ),
            ),
            _UnifiedPlaybackBar(
              state: state,
              compact: compact,
              onTogglePlay: controller.togglePlayPause,
              onSeek: controller.seekTo,
              onCycleSpeed: controller.cycleSpeed,
            ),
          ],
        );
      },
    );
  }
}

class _SplitVideoPane extends StatelessWidget {
  const _SplitVideoPane({
    required this.slotNumber,
    required this.accentColor,
    required this.file,
    required this.frame,
    required this.resLabel,
    required this.isOpening,
    required this.compact,
    required this.onPick,
    required this.onTogglePlay,
  });

  final int slotNumber;
  final Color accentColor;
  final PickedMediaFile? file;
  final DualFrameSample? frame;
  final String? resLabel;
  final bool isOpening;
  final bool compact;
  final VoidCallback onPick;
  final VoidCallback onTogglePlay;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 48,
          decoration: const BoxDecoration(
            color: AppColors.card,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$slotNumber',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onAccent,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  file?.fileName ??
                      (slotNumber == 1
                          ? AppStrings.dualPlayerPickVideo1
                          : AppStrings.dualPlayerPickVideo2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 12 : 13,
                    fontWeight: FontWeight.w700,
                    color: file != null ? AppColors.text : AppColors.mutedText,
                  ),
                ),
              ),
              if (!compact && resLabel != null) ...[
                const SizedBox(width: 8),
                Text(
                  resLabel!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.mutedText,
                  ),
                ),
              ],
              const SizedBox(width: 6),
              SizedBox(
                height: 36,
                child: OutlinedButton(
                  onPressed: isOpening ? null : onPick,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 36),
                    padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    file != null
                        ? AppStrings.dualPlayerChange
                        : AppStrings.openTool,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: const Color(0xFF111317),
            alignment: Alignment.center,
            child: file == null
                ? InkWell(
                    onTap: onPick,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: accentColor),
                              ),
                              child: Icon(
                                Icons.video_file_outlined,
                                color: accentColor,
                                size: 26,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              slotNumber == 1
                                  ? AppStrings.dualPlayerPickVideo1
                                  : AppStrings.dualPlayerPickVideo2,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : isOpening
                    ? const CircularProgressIndicator(
                        color: AppColors.dualPlayerAccent,
                      )
                    : frame != null
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onTogglePlay,
                            child: SizedBox.expand(
                              child: _RgbaFrameCanvas(frame: frame!),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              AppStrings.dualPlayerPickPrompt,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.mutedText,
                              ),
                            ),
                          ),
          ),
        ),
      ],
    );
  }
}

class _UnifiedPlaybackBar extends StatelessWidget {
  const _UnifiedPlaybackBar({
    required this.state,
    required this.compact,
    required this.onTogglePlay,
    required this.onSeek,
    required this.onCycleSpeed,
  });

  final DualPlayerState state;
  final bool compact;
  final VoidCallback onTogglePlay;
  final ValueChanged<int> onSeek;
  final VoidCallback onCycleSpeed;

  @override
  Widget build(BuildContext context) {
    final maxMs = state.maxDurationMs > 0 ? state.maxDurationMs.toDouble() : 1.0;
    final curMs = state.positionMs.toDouble().clamp(0.0, maxMs);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 20,
        vertical: compact ? 10 : 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                height: 44,
                child: FilledButton.icon(
                  onPressed: state.isReady && !state.isOpening
                      ? onTogglePlay
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.dualPlayerAccent,
                    foregroundColor: AppColors.onAccent,
                    disabledBackgroundColor: AppColors.surfacePlaceholder,
                    disabledForegroundColor: AppColors.mutedText,
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 12 : 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(
                    state.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 20,
                  ),
                  label: Text(
                    compact
                        ? (state.isPlaying
                            ? AppStrings.dualPlayerPause
                            : AppStrings.dualPlayerPlay)
                        : AppStrings.dualPlayerPlayPause,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                formatDualTimestamp(state.positionMs),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: AppColors.dualPlayerAccent,
                    inactiveTrackColor: AppColors.border,
                    thumbColor: AppColors.dualPlayerAccent,
                    overlayColor:
                        AppColors.dualPlayerAccent.withValues(alpha: 0.2),
                  ),
                  child: Slider(
                    value: curMs,
                    min: 0.0,
                    max: maxMs,
                    onChanged: state.isReady && !state.isOpening
                        ? (v) => onSeek(v.round())
                        : null,
                  ),
                ),
              ),
              Text(
                formatDualTimestamp(state.maxDurationMs),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.mutedText,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: state.isReady ? onCycleSpeed : null,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    '${state.playbackSpeed}×',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 4),
            Text(
              AppStrings.dualPlayerHint,
              style: const TextStyle(fontSize: 12, color: AppColors.mutedText),
            ),
          ],
        ],
      ),
    );
  }
}

class _RgbaFrameCanvas extends StatefulWidget {
  const _RgbaFrameCanvas({required this.frame});

  final DualFrameSample frame;

  @override
  State<_RgbaFrameCanvas> createState() => _RgbaFrameCanvasState();
}

class _RgbaFrameCanvasState extends State<_RgbaFrameCanvas> {
  ui.Image? _image;
  int _decodeSeq = 0;

  @override
  void initState() {
    super.initState();
    _decodeFrame(widget.frame);
  }

  @override
  void didUpdateWidget(covariant _RgbaFrameCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.frame, widget.frame)) {
      _decodeFrame(widget.frame);
    }
  }

  @override
  void dispose() {
    _decodeSeq++;
    _image?.dispose();
    _image = null;
    super.dispose();
  }

  void _decodeFrame(DualFrameSample frame) {
    final expectedLen = frame.width * frame.height * 4;
    if (frame.width <= 0 ||
        frame.height <= 0 ||
        frame.rgbaBytes.length != expectedLen) {
      return;
    }
    final seq = ++_decodeSeq;
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      Uint8List.fromList(frame.rgbaBytes),
      frame.width,
      frame.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    completer.future.then((img) {
      if (!mounted || seq != _decodeSeq) {
        img.dispose();
        return;
      }
      final prev = _image;
      setState(() {
        _image = img;
      });
      prev?.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    if (img == null) {
      return const SizedBox.shrink();
    }
    return RawImage(
      image: img,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}
