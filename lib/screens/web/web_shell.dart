import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/navigation/app_route.dart';
import '../../core/theme/app_colors.dart';
import '../../platform/platform_info.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../../shared/widgets/app_sidebar.dart';
import '../route_content_view.dart';

/// Web shell adapting between right-side sidebar and mobile bottom bar, with local privacy notice.
class WebShell extends StatelessWidget {
  const WebShell({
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
                _WebPrivacyBanner(),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: RouteContentView(
                        activeRoute: activeRoute,
                        compactHome: false,
                        onSelectRoute: onSelectRoute,
                        onBackHome: onBackHome,
                      ),
                    ),
                    _WebPrivacyBanner(),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WebPrivacyBanner extends StatelessWidget {
  const _WebPrivacyBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Text(
        AppStrings.webPrivacyNotice,
        style: const TextStyle(fontSize: 12, color: AppColors.mutedText),
      ),
    );
  }
}
