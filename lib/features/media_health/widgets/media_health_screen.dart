import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_common_widgets.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../models/media_health_models.dart';
import '../services/media_health_controller.dart';

class MediaHealthScreen extends ConsumerWidget {
  const MediaHealthScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(mediaHealthProvider);
    final controller = ref.read(mediaHealthProvider.notifier);
    final en = AppStrings.isEnglish;
    final items = state.filteredItems;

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
                    title: AppStrings.navMediaHealthFull,
                    onBack: onBack,
                    trailing: FilledButton(
                      onPressed: state.isScanning
                          ? controller.cancelScan
                          : controller.pickFolderAndScan,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        backgroundColor: state.isScanning
                            ? AppColors.danger
                            : AppColors.mediaHealthAccent,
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
                      route: AppRoute.mediaHealth,
                      title: en
                          ? 'Scan Media Folders for Corrupted Files'
                          : 'فحص سلامة الفيديوهات والصور واكتشاف الملفات المعطوبة',
                      body: AppStrings.mediaHealthDescription,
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
                                    ? 'Scanned ${state.scannedFiles} · Healthy ${state.healthyCount} · Issues ${state.warningCount + state.corruptCount}'
                                    : 'تم فحص ${state.scannedFiles} · سليم ${state.healthyCount} · مشاكل ${state.warningCount + state.corruptCount}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.mediaHealthAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          if (state.isScanning) ...[
                            const SizedBox(height: 10),
                            const LinearProgressIndicator(
                              color: AppColors.mediaHealthAccent,
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _HealthChip(
                                label: '${en ? 'All' : 'الكل'} (${state.items.length})',
                                active: state.filter == MediaHealthFilter.all,
                                onTap: () => controller.setFilter(MediaHealthFilter.all),
                              ),
                              _HealthChip(
                                label: '${en ? 'Issues' : 'معطوب / تحذير'} (${state.warningCount + state.corruptCount})',
                                active: state.filter == MediaHealthFilter.issues,
                                onTap: () => controller.setFilter(MediaHealthFilter.issues),
                              ),
                              _HealthChip(
                                label: '${en ? 'Healthy' : 'سليم'} (${state.healthyCount})',
                                active: state.filter == MediaHealthFilter.healthy,
                                onTap: () => controller.setFilter(MediaHealthFilter.healthy),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!state.isScanning && items.isEmpty)
                      ToolBanner(
                        message: en
                            ? 'No media files match this filter.'
                            : 'لا توجد ملفات مطابقة لهذا التصنيف.',
                      )
                    else
                      for (final item in items) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: item.status == MediaHealthStatus.healthy
                                      ? AppColors.coverEditorAccent
                                      : (item.status == MediaHealthStatus.warning
                                          ? AppColors.deepSearchAccent
                                          : AppColors.danger),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  switch (item.status) {
                                    MediaHealthStatus.healthy => en ? 'Healthy' : 'سليم',
                                    MediaHealthStatus.warning => en ? 'Warning' : 'تحذير',
                                    MediaHealthStatus.corrupt => en ? 'Corrupt' : 'تالف',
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
                                        item.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.text,
                                        ),
                                      ),
                                      Text(
                                        '${item.relativePath} · ${item.detectedFormat} · ${item.detail}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () => controller.openLocation(item),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(44, 40),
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
                            ],
                          ),
                        ),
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

class _HealthChip extends StatelessWidget {
  const _HealthChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.text : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: active ? AppColors.text : AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AppColors.background : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }
}
