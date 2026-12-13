import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_common_widgets.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../../compare/services/compare_controller.dart';
import '../../cover_editor/models/cover_editor_models.dart';
import '../../dual_player/services/dual_player_controller.dart';
import '../../duplicates/models/duplicates_models.dart';
import '../models/visual_similarity_models.dart';
import '../services/visual_similarity_controller.dart';

class VisualSimilarityScreen extends ConsumerWidget {
  const VisualSimilarityScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  Future<void> _confirmAndDelete(
    BuildContext context,
    VisualSimilarityController controller,
    VisualSimilarGroupModel group,
    VisualSimilarEntryModel item,
  ) async {
    if (await showSafeDeleteDialog(context, filePath: item.fullPath)) {
      await controller.deleteEntry(group, item);
    }
  }

  Future<void> _openInQualityCompare(
    WidgetRef ref,
    VisualSimilarGroupModel group,
  ) async {
    if (group.items.length < 2) return;
    final a = PickedMediaFile(
      fileName: group.items[0].name,
      filePath: group.items[0].fullPath,
    );
    final b = PickedMediaFile(
      fileName: group.items[1].name,
      filePath: group.items[1].fullPath,
    );
    await ref.read(compareProvider.notifier).loadPair(a, b);
    ref.read(navigationProvider.notifier).select(AppRoute.compare);
  }

  Future<void> _openInDualPlayer(
    WidgetRef ref,
    VisualSimilarGroupModel group,
  ) async {
    if (group.items.length < 2) return;
    final a = PickedMediaFile(
      fileName: group.items[0].name,
      filePath: group.items[0].fullPath,
    );
    final b = PickedMediaFile(
      fileName: group.items[1].name,
      filePath: group.items[1].fullPath,
    );
    ref.read(navigationProvider.notifier).select(AppRoute.dualPlayer);
    await ref.read(dualPlayerProvider.notifier).loadPair(a, b);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(visualSimilarityProvider);
    final controller = ref.read(visualSimilarityProvider.notifier);
    final en = AppStrings.isEnglish;
    final groups = state.filteredGroups;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 780;
        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 16 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ToolHeaderBar(
                    title: AppStrings.navVisualSimilarityFull,
                    onBack: onBack,
                    trailing: FilledButton(
                      onPressed: state.isScanning
                          ? controller.cancelScan
                          : controller.pickFolderAndScan,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        backgroundColor: state.isScanning
                            ? AppColors.danger
                            : AppColors.visualSimilarityAccent,
                        foregroundColor: AppColors.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        state.isScanning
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
                      route: AppRoute.visualSimilarity,
                      title: en
                          ? 'Find Visually Similar Videos & Images (dHash)'
                          : 'كشف التشابه البصري رغم اختلاف الدقة أو الصيغة',
                      body: AppStrings.visualSimilarityDescription,
                      ctaLabel: AppStrings.deepSearchPickFolder,
                      onPressed: controller.pickFolderAndScan,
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
                                state.folder!.path,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.text,
                                ),
                              ),
                              Text(
                                en
                                    ? 'Hashed ${state.hashedFiles} · ${state.groups.length} similar groups'
                                    : 'تمت بصمة ${state.hashedFiles} وسائط · ${state.groups.length} مجموعة متشابهة',
                                style: const TextStyle(
                                  color: AppColors.visualSimilarityAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          if (state.isScanning) ...[
                            const SizedBox(height: 10),
                            const LinearProgressIndicator(
                              color: AppColors.visualSimilarityAccent,
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: Text('${en ? 'All' : 'الكل'} (${state.groups.length})'),
                                selected: state.filter == VisualSimilarityFilter.all,
                                onSelected: (_) =>
                                    controller.setFilter(VisualSimilarityFilter.all),
                              ),
                              ChoiceChip(
                                label: Text(en ? 'Videos' : 'فيديو'),
                                selected:
                                    state.filter == VisualSimilarityFilter.videos,
                                onSelected: (_) =>
                                    controller.setFilter(VisualSimilarityFilter.videos),
                              ),
                              ChoiceChip(
                                label: Text(en ? 'Images' : 'صور'),
                                selected:
                                    state.filter == VisualSimilarityFilter.images,
                                onSelected: (_) =>
                                    controller.setFilter(VisualSimilarityFilter.images),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!state.isScanning && groups.isEmpty)
                      ToolBanner(
                        message: en
                            ? 'No visually similar media groups found.'
                            : 'لم يتم العثور على صور أو فيديوهات متشابهة بصرياً.',
                      )
                    else
                      for (final group in groups)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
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
                                spacing: 10,
                                runSpacing: 8,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${group.isVideo ? (en ? 'Video' : 'فيديو') : (en ? 'Image' : 'صور')} · ${en ? 'Similarity' : 'تشابه'} ${group.similarityPct}% · ${group.items.length} ${en ? 'versions' : 'نسخ'}',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.visualSimilarityAccent,
                                    ),
                                  ),
                                  if (group.isVideo)
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        FilledButton(
                                          onPressed: () =>
                                              _openInQualityCompare(ref, group),
                                          style: FilledButton.styleFrom(
                                            minimumSize: const Size(44, 40),
                                            backgroundColor: AppColors.compareAccent,
                                            foregroundColor: AppColors.onAccent,
                                          ),
                                          child: Text(
                                            en
                                                ? 'Open in Compare'
                                                : 'افتح في مقارنة الجودة',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              _openInDualPlayer(ref, group),
                                          style: FilledButton.styleFrom(
                                            minimumSize: const Size(44, 40),
                                            backgroundColor:
                                                AppColors.dualPlayerAccent,
                                            foregroundColor: AppColors.onAccent,
                                          ),
                                          child: Text(
                                            AppStrings.navDualPlayerFull,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              for (final item in group.items) ...[
                                const Divider(color: AppColors.border, height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: GestureDetector(
                                        onDoubleTap: () =>
                                            controller.openLocation(item),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.text,
                                              ),
                                            ),
                                            Text(
                                              '${item.relativePath} · ${item.width}×${item.height} · ${formatByteSize(item.sizeBytes)}',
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
                                          controller.openLocation(item),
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
                                        group,
                                        item,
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
