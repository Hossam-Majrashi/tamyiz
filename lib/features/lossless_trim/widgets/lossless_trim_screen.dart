import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_common_widgets.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../../duplicates/models/duplicates_models.dart';
import '../services/lossless_trim_controller.dart';

class LosslessTrimScreen extends ConsumerWidget {
  const LosslessTrimScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  String _fmtMs(int ms) {
    final totalSec = ms ~/ 1000;
    final mins = (totalSec ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSec % 60).toString().padLeft(2, '0');
    final tenths = (ms % 1000) ~/ 100;
    return '$mins:$secs.$tenths';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(losslessTrimProvider);
    final controller = ref.read(losslessTrimProvider.notifier);
    final en = AppStrings.isEnglish;
    final v = state.video;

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
                    title: AppStrings.navLosslessTrimFull,
                    onBack: onBack,
                    trailing: FilledButton(
                      onPressed: state.isTrimming ? null : controller.pickVideo,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        backgroundColor: AppColors.losslessTrimAccent,
                        foregroundColor: AppColors.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        v == null
                            ? (en ? 'Pick Video' : 'اختيار فيديو')
                            : (en ? 'Change' : 'تغيير الفيديو'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (state.errorMessage != null) ...[
                    ToolBanner(message: state.errorMessage!, isError: true),
                    const SizedBox(height: 12),
                  ],
                  if (state.statusMessage != null) ...[
                    ToolBanner(message: state.statusMessage!),
                    const SizedBox(height: 12),
                  ],
                  if (v == null)
                    ToolEmptyStateCard(
                      route: AppRoute.losslessTrim,
                      title: en
                          ? 'Pick a Video for Instant Lossless Trim'
                          : 'اختر فيديو للقص السريع بدون إعادة ترميز',
                      body: AppStrings.losslessTrimDescription,
                      ctaLabel: en ? 'Pick Video' : 'اختيار فيديو',
                      onPressed: controller.pickVideo,
                    )
                  else ...[
                    Flex(
                      direction: compact ? Axis.vertical : Axis.horizontal,
                      children: [
                        Expanded(
                          flex: compact ? 0 : 1,
                          child: _FramePreviewCard(
                            label: en
                                ? 'Start Frame (${_fmtMs(state.startMs)})'
                                : 'إطار البداية (${_fmtMs(state.startMs)})',
                            png: state.startFramePng,
                          ),
                        ),
                        SizedBox(width: compact ? 0 : 14, height: compact ? 14 : 0),
                        Expanded(
                          flex: compact ? 0 : 1,
                          child: _FramePreviewCard(
                            label: en
                                ? 'End Frame (${_fmtMs(state.endMs)})'
                                : 'إطار النهاية (${_fmtMs(state.endMs)})',
                            png: state.endFramePng,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${_fmtMs(state.startMs)} → ${_fmtMs(state.endMs)}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                              Text(
                                '${en ? 'Clip length' : 'المدة الناتجة'}: ${_fmtMs((state.endMs - state.startMs).clamp(0, state.durationMs))} · Stream Copy',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.losslessTrimAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          RangeSlider(
                            values: RangeValues(
                              state.startMs.toDouble(),
                              state.endMs.toDouble(),
                            ),
                            min: 0,
                            max: (state.durationMs > 200 ? state.durationMs : 200)
                                .toDouble(),
                            activeColor: AppColors.losslessTrimAccent,
                            onChanged: state.isTrimming
                                ? null
                                : (vals) => controller.setRange(
                                      vals.start.round(),
                                      vals.end.round(),
                                    ),
                          ),
                          const SizedBox(height: 12),
                          if (state.isTrimming)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                LinearProgressIndicator(
                                  value: state.progress > 0 ? state.progress : null,
                                  color: AppColors.losslessTrimAccent,
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: controller.cancel,
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(44, 44),
                                    side: const BorderSide(color: AppColors.danger),
                                  ),
                                  child: Text(
                                    AppStrings.cancelLabel,
                                    style: const TextStyle(color: AppColors.danger),
                                  ),
                                ),
                              ],
                            )
                          else
                            FilledButton(
                              onPressed: controller.trim,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(44, 48),
                                backgroundColor: AppColors.losslessTrimAccent,
                                foregroundColor: AppColors.onAccent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                en
                                    ? 'Export Trimmed Clip (Lossless)'
                                    : 'تصدير المقطع فوراً بدون فقد جودة',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          if (state.outputPath != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              '${state.outputPath} (${formatByteSize(state.outputSizeBytes)})',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.mutedText,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FramePreviewCard extends StatelessWidget {
  const _FramePreviewCard({required this.label, required this.png});

  final String label;
  final Uint8List? png;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      decoration: BoxDecoration(
        color: const Color(0xFF111317),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: AppColors.card,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.losslessTrimAccent,
              ),
            ),
          ),
          Expanded(
            child: png != null && png!.isNotEmpty
                ? Image.memory(
                    png!,
                    fit: BoxFit.contain,
                  )
                : const Center(
                    child: Icon(Icons.movie_outlined, color: AppColors.mutedText),
                  ),
          ),
        ],
      ),
    );
  }
}
