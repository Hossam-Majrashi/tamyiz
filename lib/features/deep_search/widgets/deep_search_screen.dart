import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_icons.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../models/deep_search_models.dart';
import '../services/deep_search_controller.dart';

/// Deep Search screen supporting recursive folder, filename, and content matching
/// with Arabic normalization and double-click to open containing folder.
class DeepSearchScreen extends ConsumerStatefulWidget {
  const DeepSearchScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<DeepSearchScreen> createState() => _DeepSearchScreenState();
}

class _DeepSearchScreenState extends ConsumerState<DeepSearchScreen> {
  final TextEditingController _queryController = TextEditingController();

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deepSearchProvider);
    final controller = ref.read(deepSearchProvider.notifier);

    if (_queryController.text != state.query) {
      _queryController.value = TextEditingValue(
        text: state.query,
        selection: TextSelection.collapsed(offset: state.query.length),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 820;
        final folder = state.folder;
        final filteredHits = state.filteredHits;

        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 20 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ToolHeaderBar(
                    title: AppStrings.navDeepSearchFull,
                    onBack: widget.onBack,
                    trailing: FilledButton(
                      onPressed: controller.pickFolder,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.deepSearchAccent,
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
                  ),
                  const SizedBox(height: 16),
                  if (folder == null)
                    _EmptyFolderPromptCard(onPick: controller.pickFolder)
                  else ...[
                    _SearchControlsCard(
                      folder: folder,
                      queryController: _queryController,
                      state: state,
                      compact: compact,
                      onQueryChanged: controller.setQuery,
                      onSearch: controller.startSearch,
                      onCancel: controller.cancelSearch,
                      onFilterChanged: controller.setFilter,
                    ),
                    if (state.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      _StatusCard(
                        message: state.errorMessage!,
                        color: AppColors.danger,
                      ),
                    ] else if (state.statusMessage != null) ...[
                      const SizedBox(height: 12),
                      _StatusCard(
                        message: state.statusMessage!,
                        color: AppColors.deepSearchAccent,
                      ),
                    ],
                    if (state.truncated) ...[
                      const SizedBox(height: 12),
                      _StatusCard(
                        message: AppStrings.deepSearchTruncatedNotice,
                        color: AppColors.mutedText,
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (!state.hasSearched && state.query.trim().isEmpty)
                      _InfoPlaceholderCard(
                        message: AppStrings.deepSearchReadyPrompt,
                      )
                    else if (!state.isSearching && filteredHits.isEmpty)
                      _InfoPlaceholderCard(
                        message: AppStrings.deepSearchNoResults,
                      )
                    else
                      for (var i = 0; i < filteredHits.length; i++) ...[
                        _SearchResultCard(
                          hit: filteredHits[i],
                          compact: compact,
                          onOpenLocation: () =>
                              controller.openLocation(filteredHits[i]),
                        ),
                        if (i < filteredHits.length - 1)
                          const SizedBox(height: 10),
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

class _SearchControlsCard extends StatelessWidget {
  const _SearchControlsCard({
    required this.folder,
    required this.queryController,
    required this.state,
    required this.compact,
    required this.onQueryChanged,
    required this.onSearch,
    required this.onCancel,
    required this.onFilterChanged,
  });

  final PickedSearchFolder folder;
  final TextEditingController queryController;
  final DeepSearchState state;
  final bool compact;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onSearch;
  final VoidCallback onCancel;
  final ValueChanged<DeepSearchFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final statsText = state.isSearching
        ? AppStrings.deepSearchSearchingStats(
            state.scannedFiles,
            state.scannedDirs,
          )
        : state.hasSearched
            ? AppStrings.deepSearchScannedStats(
                state.scannedFiles,
                state.scannedDirs,
              )
            : AppStrings.deepSearchNormHint;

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
                constraints: const BoxConstraints(maxWidth: 620),
                child: Text(
                  folder.path,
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
                statsText,
                style: const TextStyle(fontSize: 12, color: AppColors.mutedText),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: queryController,
                  onChanged: onQueryChanged,
                  onSubmitted: (_) => onSearch(),
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 14, color: AppColors.text),
                  decoration: InputDecoration(
                    hintText: AppStrings.deepSearchHint,
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: AppColors.mutedText,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF1A1C20),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.deepSearchAccent,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (state.isSearching)
                SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(AppStrings.cancelLabel),
                  ),
                )
              else
                SizedBox(
                  height: 46,
                  child: FilledButton(
                    onPressed:
                        state.query.trim().isNotEmpty ? onSearch : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.text,
                      foregroundColor: AppColors.background,
                      disabledBackgroundColor: AppColors.surfacePlaceholder,
                      disabledForegroundColor: AppColors.mutedText,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(AppStrings.deepSearchButton),
                  ),
                ),
            ],
          ),
          if (state.isSearching) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              color: AppColors.deepSearchAccent,
              backgroundColor: AppColors.surfacePlaceholder,
              minHeight: 4,
              borderRadius: BorderRadius.circular(4),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in DeepSearchFilter.values)
                    _FilterChip(
                      label: state.hasSearched
                          ? '${f.label} (${state.countFor(f)})'
                          : f.label,
                      selected: state.filter == f,
                      onTap: () => onFilterChanged(f),
                    ),
                ],
              ),
              if (!compact)
                Text(
                  AppStrings.deepSearchNormHint,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.mutedText,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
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

class _SearchResultCard extends StatelessWidget {
  const _SearchResultCard({
    required this.hit,
    required this.compact,
    required this.onOpenLocation,
  });

  final DeepSearchHit hit;
  final bool compact;
  final VoidCallback onOpenLocation;

  Color _badgeColor() => switch (hit.kind) {
        DeepSearchMatchKind.folder => AppColors.deepSearchAccent,
        DeepSearchMatchKind.fileName => AppColors.compareAccent,
        DeepSearchMatchKind.fileContent => AppColors.coverEditorAccent,
      };

  @override
  Widget build(BuildContext context) {
    final badgeColor = _badgeColor();

    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: onOpenLocation,
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                            hit.kind.badgeLabel,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onAccent,
                            ),
                          ),
                        ),
                        Text(
                          hit.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        if (hit.kind == DeepSearchMatchKind.fileContent &&
                            hit.lineNumber > 0)
                          Text(
                            AppStrings.deepSearchLineNumber(hit.lineNumber),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.mutedText,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hit.relativePath,
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.mutedText,
                      ),
                    ),
                    if (hit.snippet.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1C20),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          hit.snippet,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.text,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: onOpenLocation,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 10 : 14,
                    ),
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    AppStrings.deepSearchOpenLocation,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyFolderPromptCard extends StatelessWidget {
  const _EmptyFolderPromptCard({required this.onPick});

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
                  color: AppColors.deepSearchAccent,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const AppRouteIcon(
                  route: AppRoute.deepSearch,
                  color: AppColors.onAccent,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.deepSearchEmptyFolderTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.deepSearchEmptyFolderBody,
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
                    backgroundColor: AppColors.deepSearchAccent,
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

class _InfoPlaceholderCard extends StatelessWidget {
  const _InfoPlaceholderCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(24),
      alignment: Alignment.center,
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 14, color: AppColors.mutedText),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.message, required this.color});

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
