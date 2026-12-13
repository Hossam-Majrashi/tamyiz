import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_common_widgets.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../../duplicates/models/duplicates_models.dart';
import '../models/folder_diff_models.dart';
import '../services/folder_diff_controller.dart';

class FolderDiffScreen extends ConsumerWidget {
  const FolderDiffScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(folderDiffProvider);
    final controller = ref.read(folderDiffProvider.notifier);
    final en = AppStrings.isEnglish;
    final list = state.filteredEntries;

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
                    title: AppStrings.navFolderDiffFull,
                    onBack: onBack,
                    trailing: Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () => controller.pickFolder(1),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          child: Text(
                            state.folderA?.displayName ??
                                (en ? 'Folder A' : 'المجلد أ'),
                          ),
                        ),
                        FilledButton(
                          onPressed: () => controller.pickFolder(2),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            backgroundColor: AppColors.folderDiffAccent,
                            foregroundColor: AppColors.onAccent,
                          ),
                          child: Text(
                            state.folderB?.displayName ??
                                (en ? 'Folder B' : 'المجلد ب'),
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
                  if (state.statusMessage != null) ...[
                    ToolBanner(message: state.statusMessage!),
                    const SizedBox(height: 12),
                  ],
                  if (!state.hasCompared && !state.isComparing)
                    ToolEmptyStateCard(
                      route: AppRoute.folderDiff,
                      title: en
                          ? 'Compare Two Folders by Path & SHA-256 Content'
                          : 'مقارنة مجلدين لاكتشاف الناقص والمعدل والمتطابق',
                      body: AppStrings.folderDiffDescription,
                      ctaLabel: en ? 'Select Folder A' : 'اختيار المجلد أ',
                      onPressed: () => controller.pickFolder(1),
                      secondaryCta: OutlinedButton(
                        onPressed: () => controller.pickFolder(2),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(148, 46),
                        ),
                        child: Text(en ? 'Select Folder B' : 'اختيار المجلد ب'),
                      ),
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
                          if (state.isComparing) ...[
                            const LinearProgressIndicator(
                              color: AppColors.folderDiffAccent,
                            ),
                            const SizedBox(height: 10),
                          ],
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: Text('${en ? 'All' : 'الكل'} (${state.entries.length})'),
                                selected: state.filter == FolderDiffFilter.all,
                                onSelected: (_) =>
                                    controller.setFilter(FolderDiffFilter.all),
                              ),
                              ChoiceChip(
                                label: Text('${en ? 'Only A' : 'في أ فقط'} (${state.onlyInACount})'),
                                selected: state.filter == FolderDiffFilter.onlyInA,
                                onSelected: (_) =>
                                    controller.setFilter(FolderDiffFilter.onlyInA),
                              ),
                              ChoiceChip(
                                label: Text('${en ? 'Only B' : 'في ب فقط'} (${state.onlyInBCount})'),
                                selected: state.filter == FolderDiffFilter.onlyInB,
                                onSelected: (_) =>
                                    controller.setFilter(FolderDiffFilter.onlyInB),
                              ),
                              ChoiceChip(
                                label: Text('${en ? 'Different' : 'معدل'} (${state.differentCount})'),
                                selected: state.filter == FolderDiffFilter.different,
                                onSelected: (_) =>
                                    controller.setFilter(FolderDiffFilter.different),
                              ),
                              ChoiceChip(
                                label: Text('${en ? 'Renamed/Moved' : 'نفس البصمة باسم آخر'} (${state.movedCount})'),
                                selected: state.filter == FolderDiffFilter.moved,
                                onSelected: (_) =>
                                    controller.setFilter(FolderDiffFilter.moved),
                              ),
                              ChoiceChip(
                                label: Text('${en ? 'Identical' : 'متطابق'} (${state.identicalCount})'),
                                selected: state.filter == FolderDiffFilter.identical,
                                onSelected: (_) =>
                                    controller.setFilter(FolderDiffFilter.identical),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final item in list.take(300))
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: switch (item.status) {
                                  FolderDiffStatus.onlyInA =>
                                    AppColors.folderDiffAccent,
                                  FolderDiffStatus.onlyInB =>
                                    AppColors.deepSearchAccent,
                                  FolderDiffStatus.different => AppColors.danger,
                                  FolderDiffStatus.moved =>
                                    AppColors.visualSimilarityAccent,
                                  FolderDiffStatus.identical =>
                                    AppColors.coverEditorAccent,
                                },
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                switch (item.status) {
                                  FolderDiffStatus.onlyInA =>
                                    en ? 'Only A' : 'في أ فقط',
                                  FolderDiffStatus.onlyInB =>
                                    en ? 'Only B' : 'في ب فقط',
                                  FolderDiffStatus.different =>
                                    en ? 'Modified' : 'مختلف',
                                  FolderDiffStatus.moved =>
                                    en ? 'Renamed' : 'باسم آخر',
                                  FolderDiffStatus.identical =>
                                    en ? 'Same' : 'متطابق',
                                },
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.onAccent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: GestureDetector(
                                onDoubleTap: () => controller.openLocation(item),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.status == FolderDiffStatus.moved
                                          ? '${item.relativePath} ↔ ${item.otherRelativePath}'
                                          : item.relativePath,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    Text(
                                      'A: ${formatByteSize(item.sizeA)} · B: ${formatByteSize(item.sizeB)}',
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
                              onPressed: () => controller.openLocation(item),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(44, 38),
                              ),
                              child: Text(
                                AppStrings.deepSearchOpenLocation,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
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
