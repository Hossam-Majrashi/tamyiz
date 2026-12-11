import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/navigation/app_route.dart';
import '../../core/theme/app_colors.dart';
import 'app_icons.dart';

/// Home screen card for launching one of the three tools.
class ToolCard extends StatelessWidget {
  const ToolCard({
    super.key,
    required this.route,
    required this.compact,
    required this.onOpen,
  });

  final AppRoute route;
  final bool compact;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return _CompactToolCard(route: route, onOpen: onOpen);
    }
    return _DesktopToolCard(route: route, onOpen: onOpen);
  }
}

class _DesktopToolCard extends StatelessWidget {
  const _DesktopToolCard({required this.route, required this.onOpen});

  final AppRoute route;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ToolAccentBadge(route: route),
              const SizedBox(height: 12),
              Text(
                route.sidebarLabel,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Text(
                  route.description,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.mutedText,
                    height: 1.6,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton(
                  onPressed: onOpen,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(AppStrings.openTool),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactToolCard extends StatelessWidget {
  const _CompactToolCard({required this.route, required this.onOpen});

  final AppRoute route;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              _ToolAccentBadge(route: route),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      route.sidebarLabel,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      route.description,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.mutedText,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolAccentBadge extends StatelessWidget {
  const _ToolAccentBadge({required this.route});

  final AppRoute route;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: route.accentColor,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: AppRouteIcon(route: route, color: AppColors.onAccent, size: 24),
    );
  }
}
