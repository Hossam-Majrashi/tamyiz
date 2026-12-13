import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_common_widgets.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../../duplicates/models/duplicates_models.dart';
import '../models/space_analyzer_models.dart';
import '../services/space_analyzer_controller.dart';

class SpaceAnalyzerScreen extends ConsumerWidget {
  const SpaceAnalyzerScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  Future<void> _confirmAndDelete(
    BuildContext context,
    SpaceAnalyzerController controller,
    SpaceFileItemModel file,
  ) async {
    if (await showSafeDeleteDialog(context, filePath: file.fullPath)) {
      await controller.deleteLargeFile(file);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(spaceAnalyzerProvider);
    final controller = ref.read(spaceAnalyzerProvider.notifier);
    final en = AppStrings.isEnglish;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 780;
        final total = state.totalBytes > 0 ? state.totalBytes : 1;
        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 16 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ToolHeaderBar(
                    title: AppStrings.navSpaceAnalyzerFull,
                    onBack: onBack,
                    trailing: FilledButton(
                      onPressed: state.isAnalyzing
                          ? controller.cancel
                          : controller.pickFolderAndAnalyze,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        backgroundColor: state.isAnalyzing
                            ? AppColors.danger
                            : AppColors.spaceAnalyzerAccent,
                        foregroundColor: AppColors.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        state.isAnalyzing
                            ? AppStrings.cancelLabel
                            : AppStrings.deepSearchPickFolder,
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
                  if (state.folder == null)
                    ToolEmptyStateCard(
                      route: AppRoute.spaceAnalyzer,
                      title: en
                          ? 'Analyze Storage Usage & Largest Media Files'
                          : 'تحليل توزيع المساحة واكتشاف أكبر المجلدات والملفات',
                      body: AppStrings.spaceAnalyzerDescription,
                      ctaLabel: AppStrings.deepSearchPickFolder,
                      onPressed: controller.pickFolderAndAnalyze,
                    )
                  else ...[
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
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text(
                                '${en ? 'Total' : 'الإجمالي'}: ${formatByteSize(state.totalBytes)} (${state.scannedFiles} ${en ? 'files' : 'ملف'})',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.spaceAnalyzerAccent,
                                ),
                              ),
                              Text(
                                '${en ? 'Video' : 'فيديو'} ${formatByteSize(state.videoBytes)} · ${en ? 'Images' : 'صور'} ${formatByteSize(state.imageBytes)} · ${en ? 'Audio' : 'صوت'} ${formatByteSize(state.audioBytes)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              height: 12,
                              child: Row(
                                children: [
                                  _BarSeg(
                                    flex: ((state.videoBytes * 1000) ~/ total).clamp(0, 1000),
                                    color: AppColors.compareAccent,
                                  ),
                                  _BarSeg(
                                    flex: ((state.imageBytes * 1000) ~/ total).clamp(0, 1000),
                                    color: AppColors.coverEditorAccent,
                                  ),
                                  _BarSeg(
                                    flex: ((state.audioBytes * 1000) ~/ total).clamp(0, 1000),
                                    color: AppColors.deepSearchAccent,
                                  ),
                                  _BarSeg(
                                    flex: (((state.docBytes + state.otherBytes) * 1000) ~/ total).clamp(1, 1000),
                                    color: AppColors.mutedText,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (state.isAnalyzing) ...[
                            const SizedBox(height: 10),
                            const LinearProgressIndicator(
                              color: AppColors.spaceAnalyzerAccent,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (state.folders.isNotEmpty) ...[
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
                            Text(
                              en ? 'Folders Breakdown' : 'توزيع المجلدات الفرعية',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final f in state.folders.take(15))
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            f.name,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.text,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${formatByteSize(f.totalBytes)} (${f.sharePct.toStringAsFixed(1)}%) · ${f.fileCount} ${en ? 'files' : 'ملف'}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.mutedText,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    LinearProgressIndicator(
                                      value: (f.sharePct / 100.0).clamp(0.0, 1.0),
                                      backgroundColor: AppColors.background,
                                      color: AppColors.spaceAnalyzerAccent,
                                      minHeight: 5,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (state.largestFiles.isNotEmpty)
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
                            Text(
                              en ? 'Largest Files' : 'أكبر الملفات',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final lf in state.largestFiles) ...[
                              const Divider(color: AppColors.border, height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onDoubleTap: () =>
                                          controller.openFileLocation(lf),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            lf.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.text,
                                            ),
                                          ),
                                          Text(
                                            '${lf.relativePath} · ${formatByteSize(lf.sizeBytes)}',
                                            textDirection: TextDirection.ltr,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: () =>
                                        controller.openFileLocation(lf),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(44, 38),
                                    ),
                                    child: Text(
                                      AppStrings.deepSearchOpenLocation,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  OutlinedButton(
                                    onPressed: () => _confirmAndDelete(
                                      context,
                                      controller,
                                      lf,
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(44, 38),
                                      side: const BorderSide(
                                        color: AppColors.danger,
                                      ),
                                    ),
                                    child: Text(
                                      AppStrings.deleteLabel,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.danger,
                                      ),
                                    ),
                                  ),
                                ],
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

class _BarSeg extends StatelessWidget {
  const _BarSeg({required this.flex, required this.color});
  final int flex;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (flex <= 0) return const SizedBox.shrink();
    return Expanded(
      flex: flex,
      child: Container(color: color),
    );
  }
}
