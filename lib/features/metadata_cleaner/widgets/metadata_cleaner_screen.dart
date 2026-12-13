import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_common_widgets.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../../duplicates/models/duplicates_models.dart';
import '../services/metadata_cleaner_controller.dart';

class MetadataCleanerScreen extends ConsumerWidget {
  const MetadataCleanerScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(metadataCleanerProvider);
    final controller = ref.read(metadataCleanerProvider.notifier);
    final info = state.inspection;
    final en = AppStrings.isEnglish;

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
                    title: AppStrings.navMetadataCleanerFull,
                    onBack: onBack,
                    trailing: FilledButton(
                      onPressed: state.isBusy ? null : controller.pickFile,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        backgroundColor: AppColors.metadataCleanerAccent,
                        foregroundColor: AppColors.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        info == null
                            ? (en ? 'Pick File' : 'اختيار ملف')
                            : (en ? 'Other File' : 'ملف آخر'),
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
                  if (info == null && !state.isBusy)
                    ToolEmptyStateCard(
                      route: AppRoute.metadataCleaner,
                      title: en
                          ? 'Inspect & Strip Privacy Metadata (EXIF / GPS / Tags)'
                          : 'افحص وامسح بيانات الخصوصية والـ EXIF قبل المشاركة',
                      body: AppStrings.metadataCleanerDescription,
                      ctaLabel: en ? 'Pick Media or Image' : 'اختيار صورة أو فيديو أو صوت',
                      onPressed: controller.pickFile,
                    )
                  else if (state.isBusy)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (info != null) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                info.fileName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${info.formatName.toUpperCase()} · ${formatByteSize(info.sizeBytes)} · ${info.tags.length} ${en ? 'tags' : 'حقل'} (${info.sensitiveCount} ${en ? 'sensitive' : 'حساس للخصوصية'})',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: info.sensitiveCount > 0
                                      ? AppColors.danger
                                      : AppColors.metadataCleanerAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          if (info.cleanSupported)
                            FilledButton(
                              onPressed: controller.cleanMetadata,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(44, 44),
                                backgroundColor: AppColors.metadataCleanerAccent,
                                foregroundColor: AppColors.onAccent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                en
                                    ? 'Strip Metadata & Save Copy'
                                    : 'مسح بيانات الخصوصية وحفظ نسخة نظيفة',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: info.tags.isEmpty
                          ? Text(
                              en
                                  ? 'No embedded metadata tags were found in this file.'
                                  : 'هذا الملف نظيف تماماً ولا يحتوي على بيانات وصفية مخفية.',
                              style: const TextStyle(color: AppColors.metadataCleanerAccent),
                            )
                          : Column(
                              children: [
                                for (var i = 0; i < info.tags.length; i++) ...[
                                  if (i > 0)
                                    const Divider(color: AppColors.border, height: 16),
                                  Row(
                                    children: [
                                      if (info.tags[i].isSensitive)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          margin: const EdgeInsetsDirectional.only(end: 8),
                                          decoration: BoxDecoration(
                                            color: AppColors.danger,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            en ? 'Private' : 'حساس',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.onAccent,
                                            ),
                                          ),
                                        ),
                                      SizedBox(
                                        width: 140,
                                        child: Text(
                                          '${info.tags[i].scope}: ${info.tags[i].key}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.text,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          info.tags[i].value,
                                          textDirection: TextDirection.ltr,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: info.tags[i].isSensitive
                                                ? AppColors.danger
                                                : AppColors.mutedText,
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
