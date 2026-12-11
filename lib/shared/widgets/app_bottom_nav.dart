import 'package:material_ui/material_ui.dart';

import '../../core/navigation/app_route.dart';
import '../../core/theme/app_colors.dart';
import 'app_icons.dart';

/// Bottom navigation bar for Mobile and compact Web viewports.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.activeRoute,
    required this.onSelectRoute,
  });

  final AppRoute activeRoute;
  final ValueChanged<AppRoute> onSelectRoute;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              for (final route in AppRoute.values)
                Expanded(
                  child: _BottomNavItem(
                    route: route,
                    selected: activeRoute == route,
                    onTap: () => onSelectRoute(route),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.route,
    required this.selected,
    required this.onTap,
  });

  final AppRoute route;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.white : AppColors.mutedText;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppRouteIcon(route: route, color: color, size: 20),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                route.bottomNavLabel,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
