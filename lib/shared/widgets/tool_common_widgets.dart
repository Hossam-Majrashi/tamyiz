import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/navigation/app_route.dart';
import '../../core/theme/app_colors.dart';
import 'app_icons.dart';

/// Shared empty-state card with accent icon box, headline, subtitle, and primary CTA button.
class ToolEmptyStateCard extends StatelessWidget {
  const ToolEmptyStateCard({
    super.key,
    required this.route,
    required this.title,
    required this.body,
    required this.ctaLabel,
    required this.onPressed,
    this.secondaryCta,
  });

  final AppRoute route;
  final String title;
  final String body;
  final String ctaLabel;
  final VoidCallback onPressed;
  final Widget? secondaryCta;

  @override
  Widget build(BuildContext context) {
    final accent = route.accentColor;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: AppRouteIcon(
                route: route,
                color: AppColors.onAccent,
                size: 26,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.6,
                color: AppColors.mutedText,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              FilledButton(
                onPressed: onPressed,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: AppColors.onAccent,
                  minimumSize: const Size(168, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  ctaLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              ?secondaryCta,
            ],
          ),
        ],
      ),
    );
  }
}

/// Shared status/error banner card matching Tamyiz dark palette.
class ToolBanner extends StatelessWidget {
  const ToolBanner({
    super.key,
    required this.message,
    this.isError = false,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final borderColor = isError ? AppColors.danger : AppColors.border;
    final textColor = isError ? AppColors.danger : AppColors.mutedText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        message,
        style: TextStyle(fontSize: 13, color: textColor),
      ),
    );
  }
}

/// Confirmation dialog shared across file-deletion tools.
Future<bool> showSafeDeleteDialog(
  BuildContext context, {
  required String filePath,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.card,
      title: Text(
        AppStrings.duplicatesDeleteConfirmTitle,
        style: const TextStyle(color: AppColors.text),
      ),
      content: Text(
        AppStrings.duplicatesDeleteConfirmBody(filePath),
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
  return res == true;
}
