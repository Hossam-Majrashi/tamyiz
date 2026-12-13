import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/tool_common_widgets.dart';
import '../../../shared/widgets/tool_header_bar.dart';
import '../services/batch_rename_controller.dart';

class BatchRenameScreen extends ConsumerStatefulWidget {
  const BatchRenameScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<BatchRenameScreen> createState() => _BatchRenameScreenState();
}

class _BatchRenameScreenState extends ConsumerState<BatchRenameScreen> {
  final _patternCtrl = TextEditingController();
  final _findCtrl = TextEditingController();
  final _replaceCtrl = TextEditingController();
  final _prefixCtrl = TextEditingController();
  final _suffixCtrl = TextEditingController();

  @override
  void dispose() {
    _patternCtrl.dispose();
    _findCtrl.dispose();
    _replaceCtrl.dispose();
    _prefixCtrl.dispose();
    _suffixCtrl.dispose();
    super.dispose();
  }

  void _syncRule() {
    final cur = ref.read(batchRenameProvider).rule;
    ref.read(batchRenameProvider.notifier).updateRule(
          cur.copyWith(
            pattern: _patternCtrl.text,
            findText: _findCtrl.text,
            replaceText: _replaceCtrl.text,
            prefix: _prefixCtrl.text,
            suffix: _suffixCtrl.text,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(batchRenameProvider);
    final controller = ref.read(batchRenameProvider.notifier);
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
                    title: AppStrings.navBatchRenameFull,
                    onBack: widget.onBack,
                    trailing: FilledButton(
                      onPressed: state.isBusy ? null : controller.pickFolder,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        backgroundColor: AppColors.batchRenameAccent,
                        foregroundColor: AppColors.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        AppStrings.deepSearchPickFolder,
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
                      route: AppRoute.batchRename,
                      title: en
                          ? 'Batch Rename Files with Live Preview & Undo'
                          : 'إعادة تسمية الملفات بالجملة مع المعاينة والتراجع',
                      body: AppStrings.batchRenameDescription,
                      ctaLabel: AppStrings.deepSearchPickFolder,
                      onPressed: controller.pickFolder,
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
                          Text(
                            state.folder!.path,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              SizedBox(
                                width: compact ? double.infinity : 260,
                                child: TextField(
                                  controller: _patternCtrl,
                                  onChanged: (_) => _syncRule(),
                                  decoration: InputDecoration(
                                    labelText: en
                                        ? 'Template ({name}, {n}, {res})'
                                        : 'النمط ({name}، {n}، {res})',
                                    hintText: 'Clip_{n}_{res}',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: compact ? double.infinity : 170,
                                child: TextField(
                                  controller: _findCtrl,
                                  onChanged: (_) => _syncRule(),
                                  decoration: InputDecoration(
                                    labelText: en ? 'Find' : 'استبدال النص',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: compact ? double.infinity : 170,
                                child: TextField(
                                  controller: _replaceCtrl,
                                  onChanged: (_) => _syncRule(),
                                  decoration: InputDecoration(
                                    labelText: en ? 'Replace' : 'بـ',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: compact ? 150 : 140,
                                child: TextField(
                                  controller: _prefixCtrl,
                                  onChanged: (_) => _syncRule(),
                                  decoration: InputDecoration(
                                    labelText: en ? 'Prefix' : 'بادئة',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: compact ? 150 : 140,
                                child: TextField(
                                  controller: _suffixCtrl,
                                  onChanged: (_) => _syncRule(),
                                  decoration: InputDecoration(
                                    labelText: en ? 'Suffix' : 'لاحقة',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilterChip(
                                label: Text(en ? 'Arabic Norm' : 'توحيد عربي'),
                                selected: state.rule.arabicNormalizeMatch,
                                onSelected: (v) => controller.updateRule(
                                  state.rule.copyWith(arabicNormalizeMatch: v),
                                ),
                              ),
                              FilterChip(
                                label: Text(en ? 'Spaces → _' : 'استبدال المسافات بـ _'),
                                selected: state.rule.replaceSpaces,
                                onSelected: (v) => controller.updateRule(
                                  state.rule.copyWith(replaceSpaces: v),
                                ),
                              ),
                              FilterChip(
                                label: Text(en ? 'Lowercase' : 'أحرف صغيرة'),
                                selected: state.rule.lowercase,
                                onSelected: (v) => controller.updateRule(
                                  state.rule.copyWith(lowercase: v),
                                ),
                              ),
                              FilterChip(
                                label: Text(en ? 'Subfolders' : 'المجلدات الفرعية'),
                                selected: state.rule.recursive,
                                onSelected: (v) => controller.updateRule(
                                  state.rule.copyWith(recursive: v),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                en
                                    ? '${state.changedCount} files ready · ${state.collisionCount} collisions'
                                    : '${state.changedCount} ملف جاهز للتعديل · ${state.collisionCount} تعارض',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: state.collisionCount > 0
                                      ? AppColors.danger
                                      : AppColors.batchRenameAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (state.lastAppliedPairs.isNotEmpty) ...[
                                    OutlinedButton(
                                      onPressed: state.isBusy ? null : controller.undoLast,
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(44, 44),
                                      ),
                                      child: Text(en ? 'Undo Last' : 'تراجع'),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  FilledButton(
                                    onPressed: state.isBusy || state.changedCount == 0
                                        ? null
                                        : controller.apply,
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(44, 44),
                                      backgroundColor: AppColors.batchRenameAccent,
                                      foregroundColor: AppColors.onAccent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    child: Text(
                                      en
                                          ? 'Apply (${state.changedCount})'
                                          : 'تطبيق التسمية (${state.changedCount})',
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          for (final item in state.preview.take(150)) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.oldName,
                                      textDirection: TextDirection.ltr,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.mutedText,
                                      ),
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 8),
                                    child: Icon(
                                      Icons.arrow_forward,
                                      size: 16,
                                      color: AppColors.mutedText,
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      item.newName,
                                      textDirection: TextDirection.ltr,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: item.changed
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        color: item.collision
                                            ? AppColors.danger
                                            : (item.changed
                                                ? AppColors.batchRenameAccent
                                                : AppColors.text),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(color: AppColors.border, height: 1),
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
