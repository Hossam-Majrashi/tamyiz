import 'package:material_ui/material_ui.dart';

import '../core/navigation/app_route.dart';
import '../features/compare/widgets/compare_screen.dart';
import '../features/cover_editor/widgets/cover_editor_screen.dart';
import '../features/deep_search/widgets/deep_search_screen.dart';
import '../features/dual_player/widgets/dual_player_screen.dart';
import '../features/duplicates/widgets/duplicates_screen.dart';
import '../features/laqtat/widgets/laqtat_screen.dart';
import '../features/settings/widgets/settings_screen.dart';
import 'home_screen.dart';

/// Hosts all routes inside the same window while preserving each screen's state.
class RouteContentView extends StatelessWidget {
  const RouteContentView({
    super.key,
    required this.activeRoute,
    required this.compactHome,
    required this.onSelectRoute,
    required this.onBackHome,
  });

  final AppRoute activeRoute;
  final bool compactHome;
  final ValueChanged<AppRoute> onSelectRoute;
  final VoidCallback onBackHome;

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: activeRoute.index,
      children: [
        HomeScreen(compact: compactHome, onSelectRoute: onSelectRoute),
        CompareScreen(onBack: onBackHome),
        DualPlayerScreen(onBack: onBackHome),
        LaqtatScreen(onBack: onBackHome),
        CoverEditorScreen(onBack: onBackHome),
        DeepSearchScreen(onBack: onBackHome),
        DuplicatesScreen(onBack: onBackHome),
        SettingsScreen(onBack: onBackHome),
      ],
    );
  }
}
