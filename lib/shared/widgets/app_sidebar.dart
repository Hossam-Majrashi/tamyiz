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
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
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
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
            child: Text(
              AppStrings.navToolsSection,
              style: const TextStyle(fontSize: 12, color: AppColors.mutedText),
            ),
          ),
          _SidebarItem(
            route: AppRoute.compare,
            selected: activeRoute == AppRoute.compare,
            onTap: () => onSelectRoute(AppRoute.compare),
          ),
          const SizedBox(height: 4),
          _SidebarItem(
            route: AppRoute.dualPlayer,
            selected: activeRoute == AppRoute.dualPlayer,
            onTap: () => onSelectRoute(AppRoute.dualPlayer),
          ),
          const SizedBox(height: 4),
          _SidebarItem(
            route: AppRoute.laqtat,
            selected: activeRoute == AppRoute.laqtat,
            onTap: () => onSelectRoute(AppRoute.laqtat),
          ),
          const SizedBox(height: 4),
          _SidebarItem(
            route: AppRoute.coverEditor,
            selected: activeRoute == AppRoute.coverEditor,
            onTap: () => onSelectRoute(AppRoute.coverEditor),
          ),
          const SizedBox(height: 4),
          _SidebarItem(
            route: AppRoute.deepSearch,
            selected: activeRoute == AppRoute.deepSearch,
            onTap: () => onSelectRoute(AppRoute.deepSearch),
          ),
          const SizedBox(height: 4),
          _SidebarItem(
            route: AppRoute.duplicates,
            selected: activeRoute == AppRoute.duplicates,
            onTap: () => onSelectRoute(AppRoute.duplicates),
          ),
          const Spacer(),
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
