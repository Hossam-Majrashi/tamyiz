import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/navigation/app_route.dart';
import '../../core/theme/app_colors.dart';
import 'app_icons.dart';

/// Right-side (RTL start) navigation sidebar used on Desktop and wide Web viewports.
class AppSidebar extends StatelessWidget {
  const AppSidebar({
    super.key,
    required this.activeRoute,
    required this.onSelectRoute,
  });

  final AppRoute activeRoute;
  final ValueChanged<AppRoute> onSelectRoute;

  @override
  Widget build(BuildContext context) {
    final toolRoutes = AppRoute.toolRoutes;
    return Container(
      width: 240,
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: BorderDirectional(end: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: Text(
              AppStrings.appName,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ),
          _SidebarItem(
            route: AppRoute.home,
            selected: activeRoute == AppRoute.home,
            onTap: () => onSelectRoute(AppRoute.home),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
            child: Text(
              AppStrings.navToolsSection,
              style: const TextStyle(fontSize: 12, color: AppColors.mutedText),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < toolRoutes.length; i++) ...[
                    _SidebarItem(
                      route: toolRoutes[i],
                      selected: activeRoute == toolRoutes[i],
                      onTap: () => onSelectRoute(toolRoutes[i]),
                    ),
                    if (i < toolRoutes.length - 1) const SizedBox(height: 3),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _SidebarItem(
            route: AppRoute.settings,
            selected: activeRoute == AppRoute.settings,
            onTap: () => onSelectRoute(AppRoute.settings),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.route,
    required this.selected,
    required this.onTap,
  });

  final AppRoute route;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppColors.white : AppColors.mutedText;
    return Material(
      color: selected ? AppColors.navSelected : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: AppColors.navSelected.withValues(alpha: 0.6),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              AppRouteIcon(route: route, color: foreground, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  route.sidebarLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: foreground,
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
