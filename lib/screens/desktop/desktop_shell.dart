import 'package:material_ui/material_ui.dart';

import '../../core/navigation/app_route.dart';
import '../../platform/platform_info.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../../shared/widgets/app_sidebar.dart';
import '../route_content_view.dart';

/// Desktop shell for Windows, Linux, and macOS with a right-side RTL sidebar.
class DesktopShell extends StatelessWidget {
  const DesktopShell({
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = PlatformInfo.usesCompactNavigation(
          constraints.maxWidth,
        );
        if (compact) {
          return Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: RouteContentView(
                    activeRoute: activeRoute,
                    compactHome: true,
                    onSelectRoute: onSelectRoute,
                    onBackHome: onBackHome,
                  ),
                ),
                AppBottomNav(
                  activeRoute: activeRoute,
                  onSelectRoute: onSelectRoute,
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSidebar(
                activeRoute: activeRoute,
                onSelectRoute: onSelectRoute,
              ),
              Expanded(
                child: RouteContentView(
                  activeRoute: activeRoute,
                  compactHome: false,
                  onSelectRoute: onSelectRoute,
                  onBackHome: onBackHome,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
