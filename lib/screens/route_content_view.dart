import 'package:material_ui/material_ui.dart';

import '../core/navigation/app_route.dart';
import '../features/batch_rename/widgets/batch_rename_screen.dart';
import '../features/compare/widgets/compare_screen.dart';
import '../features/cover_editor/widgets/cover_editor_screen.dart';
import '../features/deep_search/widgets/deep_search_screen.dart';
import '../features/dual_player/widgets/dual_player_screen.dart';
import '../features/duplicates/widgets/duplicates_screen.dart';
import '../features/folder_diff/widgets/folder_diff_screen.dart';
import '../features/image_compare/widgets/image_compare_screen.dart';
import '../features/laqtat/widgets/laqtat_screen.dart';
import '../features/lossless_trim/widgets/lossless_trim_screen.dart';
import '../features/media_health/widgets/media_health_screen.dart';
import '../features/metadata_cleaner/widgets/metadata_cleaner_screen.dart';
import '../features/settings/widgets/settings_screen.dart';
import '../features/space_analyzer/widgets/space_analyzer_screen.dart';
import '../features/visual_similarity/widgets/visual_similarity_screen.dart';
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
        ImageCompareScreen(onBack: onBackHome),
        LaqtatScreen(onBack: onBackHome),
        LosslessTrimScreen(onBack: onBackHome),
        CoverEditorScreen(onBack: onBackHome),
        MetadataCleanerScreen(onBack: onBackHome),
        MediaHealthScreen(onBack: onBackHome),
        DeepSearchScreen(onBack: onBackHome),
        BatchRenameScreen(onBack: onBackHome),
        DuplicatesScreen(onBack: onBackHome),
        VisualSimilarityScreen(onBack: onBackHome),
        FolderDiffScreen(onBack: onBackHome),
        SpaceAnalyzerScreen(onBack: onBackHome),
        SettingsScreen(onBack: onBackHome),
      ],
    );
  }
}
