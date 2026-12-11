import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_icons.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../models/duplicates_models.dart';
import '../services/duplicates_controller.dart';

/// Duplicate Finder screen scanning a selected folder for identical videos, images, and files.
class DuplicatesScreen extends ConsumerWidget {
  const DuplicatesScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  Future<void> _confirmAndDelete(
    BuildContext context,
    DuplicatesController controller,
    DuplicateGroup group,
    DuplicateFileEntry file,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(
          AppStrings.duplicatesDeleteConfirmTitle,
          style: const TextStyle(color: AppColors.text),
        ),
        content: Text(
          AppStrings.duplicatesDeleteConfirmBody(file.fullPath),
          style: const TextStyle(color: AppColors.mutedText, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppStrings.cancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: AppColors.onAccent,
            ),
            child: Text(AppStrings.deleteLabel),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteDuplicateEntry(group, file);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(duplicatesProvider);
    final controller = ref.read(duplicatesProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 820;
        final folder = state.folder;
        final groups = state.filteredGroups;

        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 20 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ToolHeaderBar(
                    title: AppStrings.navDuplicatesFull,
                    onBack: onBack,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (folder != null && !state.isScanning && !compact) ...[
                          OutlinedButton(
                            onPressed: controller.rescan,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(44, 44),
                              side: const BorderSide(color: AppColors.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(AppStrings.duplicatesRescan),
                          ),
                          const SizedBox(width: 8),
                        ],
                        FilledButton(
                          onPressed: controller.pickFolderAndScan,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.duplicatesAccent,
                            foregroundColor: AppColors.onAccent,
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            compact
                                ? AppStrings.deepSearchPickFolderShort
                                : AppStrings.deepSearchPickFolder,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (folder == null)
                    _EmptyDuplicatesPrompt(onPick: controller.pickFolderAndScan)
                  else ...[
                    _DuplicatesSummaryCard(
                      folderPath: folder.path,
                      state: state,
                      compact: compact,
                      onCancel: controller.cancelScan,
                      onFilterChanged: controller.setFilter,
                    ),
                    if (state.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      _StatusBanner(
                        message: state.errorMessage!,
                        color: AppColors.danger,
                      ),
                    ] else if (state.statusMessage != null) ...[
                      const SizedBox(height: 12),
                      _StatusBanner(
                        message: state.statusMessage!,
                        color: AppColors.duplicatesAccent,
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (!state.isScanning && groups.isEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        padding: const EdgeInsets.all(24),
                        alignment: Alignment.center,
                        child: Text(
                          AppStrings.duplicatesNoneFound,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.mutedText,
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < groups.length; i++) ...[
                        _DuplicateGroupCard(
                          group: groups[i],
                          compact: compact,
                          canDelete: !kIsWeb,
                          onOpenLocation: controller.openFileLocation,
                          onDeleteFile: (file) => _confirmAndDelete(
                            context,
                            controller,
                            groups[i],
                            file,
                          ),
                        ),
                        if (i < groups.length - 1) const SizedBox(height: 12),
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
}

class _DuplicatesSummaryCard extends StatelessWidget {
  const _DuplicatesSummaryCard({
    required this.folderPath,
    required this.state,
    required this.compact,
    required this.onCancel,
    required this.onFilterChanged,
  });

  final String folderPath;
  final DuplicatesState state;
  final bool compact;
  final VoidCallback onCancel;
  final ValueChanged<DuplicateFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final summaryText = state.isScanning
        ? AppStrings.duplicatesScanning(
            state.scannedFiles,
            state.candidateFiles,
            state.hashedFiles,
          )
        : AppStrings.duplicatesSummary(
            state.groups.length,
            formatByteSize(state.totalWastedBytes),
          );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: EdgeInsets.all(compact ? 14 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Text(
                  folderPath,
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
              ),
              Text(
                summaryText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: state.isScanning
                      ? AppColors.mutedText
                      : AppColors.duplicatesAccent,
                ),
              ),
            ],
          ),
          if (state.isScanning) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: state.candidateFiles > 0
                        ? (state.hashedFiles / state.candidateFiles)
                            .clamp(0.0, 1.0)
                        : null,
                    color: AppColors.duplicatesAccent,
                    backgroundColor: AppColors.surfacePlaceholder,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 40,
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in DuplicateFilter.values)
                _FilterPill(
                  label: '${f.label} (${state.countFor(f)})',
                  selected: state.filter == f,
                  onTap: () => onFilterChanged(f),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: selected
            ? BorderSide.none
            : const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
              color: selected ? AppColors.background : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _DuplicateGroupCard extends StatelessWidget {
  const _DuplicateGroupCard({
    required this.group,
    required this.compact,
    required this.canDelete,
    required this.onOpenLocation,
    required this.onDeleteFile,
  });

  final DuplicateGroup group;
  final bool compact;
  final bool canDelete;
  final ValueChanged<DuplicateFileEntry> onOpenLocation;
  final ValueChanged<DuplicateFileEntry> onDeleteFile;

  Color _badgeColor() => switch (group.category) {
        DuplicateCategory.video => AppColors.compareAccent,
        DuplicateCategory.image => AppColors.coverEditorAccent,
        DuplicateCategory.file => AppColors.deepSearchAccent,
      };

  @override
  Widget build(BuildContext context) {
    final badgeColor = _badgeColor();
    final repName = group.files.isNotEmpty ? group.files.first.name : '';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      group.category.badgeLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onAccent,
                      ),
                    ),
                  ),
                  Text(
                    repName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  Text(
                    '· ${AppStrings.duplicatesGroupMeta(group.files.length, formatByteSize(group.sizeBytes))}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.mutedText,
                    ),
                  ),
                ],
              ),
              Text(
                AppStrings.duplicatesWastedBadge(
                  formatByteSize(group.wastedBytes),
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.duplicatesAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < group.files.length; i++)
            Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onDoubleTap: () => onOpenLocation(group.files[i]),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          group.files[i].relativePath,
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: i == 0 ? AppColors.text : AppColors.mutedText,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 40,
                    child: OutlinedButton(
                      onPressed: () => onOpenLocation(group.files[i]),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        AppStrings.deepSearchOpenLocation,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  if (canDelete && i > 0) ...[
                    const SizedBox(width: 6),
                    SizedBox(
                      height: 40,
                      child: OutlinedButton(
                        onPressed: () => onDeleteFile(group.files[i]),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: AppColors.danger),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          AppStrings.deleteLabel,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyDuplicatesPrompt extends StatelessWidget {
  const _EmptyDuplicatesPrompt({required this.onPick});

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
                  color: AppColors.duplicatesAccent,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const AppRouteIcon(
                  route: AppRoute.duplicates,
                  color: AppColors.onAccent,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.duplicatesEmptyTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.duplicatesEmptyBody,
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
                    backgroundColor: AppColors.duplicatesAccent,
                    foregroundColor: AppColors.onAccent,
                  ),
                  child: Text(AppStrings.deepSearchPickFolder),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, required this.color});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Text(message, style: TextStyle(fontSize: 13, color: color)),
    );
  }
}
