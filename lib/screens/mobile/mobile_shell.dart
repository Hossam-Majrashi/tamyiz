import 'package:material_ui/material_ui.dart';

import '../../core/navigation/app_route.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../route_content_view.dart';

/// Mobile shell for Android and iOS with bottom navigation and system back handling.
class MobileShell extends StatelessWidget {
  const MobileShell({
    super.key,
    required this.activeRoute,
    required this.onSelectRoute,
    required this.onBackHome,
  });

  final AppRoute activeRoute;
  final ValueChanged<AppRoute> onSelectRoute;
  final VoidCallback onBackHome;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: activeRoute == AppRoute.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && activeRoute != AppRoute.home) {
          onBackHome();
        }
      },
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: RouteContentView(
                  activeRoute: activeRoute,
                  compactHome: true,
                  onSelectRoute: onSelectRoute,
                  onBackHome: onBackHome,
                ),
              ),
            ),
            AppBottomNav(
              activeRoute: activeRoute,
              onSelectRoute: onSelectRoute,
            ),
          ],
        ),
      ),
    );
  }
}
