import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../platform/platform_info.dart';
import '../../../shared/widgets/tool_header_bar.dart';

/// Settings screen showing language toggle, app metadata, privacy info, and developer card.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  Future<void> _copyValue(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppStrings.copiedToClipboard(value)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLanguage = ref.watch(languageProvider);
    final languageNotifier = ref.read(languageProvider.notifier);
    final engineBody = kIsWeb
        ? AppStrings.settingsEngineWeb
        : AppStrings.settingsEngineNative;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ToolHeaderBar(title: AppStrings.settingsTitle, onBack: onBack),
              const SizedBox(height: 8),
              Text(
                AppStrings.settingsSubtitle,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.mutedText,
                ),
              ),
              const SizedBox(height: 20),
              _LanguageCard(
                selected: currentLanguage,
                onSelect: languageNotifier.setLanguage,
              ),
              const SizedBox(height: 12),
              _SettingsCard(
                title: AppStrings.appWindowTitle,
                body: AppStrings.settingsAppearanceValue,
                trailingLabel: AppStrings.settingsAppearanceTitle,
              ),
              const SizedBox(height: 12),
              _SettingsCard(
                title: AppStrings.settingsEngineTitle,
                body: engineBody,
              ),
              const SizedBox(height: 12),
              _SettingsCard(
                title: AppStrings.settingsPrivacyTitle,
                body: AppStrings.settingsPrivacyBody,
              ),
              const SizedBox(height: 12),
              _SettingsCard(
                title: AppStrings.settingsPlatformTitle,
                body: PlatformInfo.currentPlatformLabel(),
              ),
              const SizedBox(height: 12),
              _DeveloperCard(
                onCopyEmail: () =>
                    _copyValue(context, AppStrings.developerEmail),
                onCopyWebsite: () =>
                    _copyValue(context, AppStrings.developerWebsite),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguageCard extends StatelessWidget {
  const _LanguageCard({
    required this.selected,
    required this.onSelect,
  });

  final AppLanguage selected;
  final ValueChanged<AppLanguage> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.settingsLanguageTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppStrings.settingsLanguageSubtitle,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.mutedText,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < AppLanguage.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _LanguagePill(
                  label: AppLanguage.values[i].displayLabel,
                  selected: selected == AppLanguage.values[i],
                  onTap: () => onSelect(AppLanguage.values[i]),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _LanguagePill extends StatelessWidget {
  const _LanguagePill({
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
        borderRadius: BorderRadius.circular(12),
        side: selected
            ? BorderSide.none
            : const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minWidth: 96, minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? AppColors.background : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.title,
    required this.body,
    this.trailingLabel,
  });

  final String title;
  final String body;
  final String? trailingLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              if (trailingLabel != null)
                Text(
                  trailingLabel!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.mutedText,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.mutedText,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeveloperCard extends StatelessWidget {
  const _DeveloperCard({
    required this.onCopyEmail,
    required this.onCopyWebsite,
  });

  final VoidCallback onCopyEmail;
  final VoidCallback onCopyWebsite;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppStrings.settingsDeveloperTitle,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 10),
          _DeveloperRow(
            label: AppStrings.settingsDeveloperNameLabel,
            value: AppStrings.developerName,
            valueColor: AppColors.text,
            forceLtrValue: false,
          ),
          _DeveloperRow(
            label: AppStrings.settingsDeveloperEmailLabel,
            value: AppStrings.developerEmail,
            valueColor: AppColors.text,
            forceLtrValue: true,
            onTap: onCopyEmail,
          ),
          _DeveloperRow(
            label: AppStrings.settingsDeveloperWebsiteLabel,
            value: AppStrings.developerWebsite,
            valueColor: AppColors.compareAccent,
            forceLtrValue: true,
            onTap: onCopyWebsite,
          ),
        ],
      ),
    );
  }
}

class _DeveloperRow extends StatelessWidget {
  const _DeveloperRow({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.forceLtrValue,
    this.onTap,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool forceLtrValue;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final valueWidget = Text(
      value,
      textDirection: forceLtrValue ? TextDirection.ltr : null,
      textAlign: TextAlign.end,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: valueColor,
      ),
    );

    final rowContent = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.mutedText,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: onTap != null
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(child: valueWidget),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: valueColor.withValues(alpha: 0.75),
                      ),
                    ],
                  )
                : valueWidget,
          ),
        ],
      ),
    );

    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  alignment: AlignmentDirectional.center,
                  child: rowContent,
                ),
              ),
            )
          : rowContent,
    );
  }
}
