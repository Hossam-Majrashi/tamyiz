import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';

/// Top-level destinations in the Tamyiz app shell.
enum AppRoute {
  home,
  compare,
  dualPlayer,
  imageCompare,
  laqtat,
  losslessTrim,
  coverEditor,
  metadataCleaner,
  mediaHealth,
  deepSearch,
  batchRename,
  duplicates,
  visualSimilarity,
  folderDiff,
  spaceAnalyzer,
  settings;

  String get sidebarLabel => switch (this) {
    AppRoute.home => AppStrings.navHome,
    AppRoute.compare => AppStrings.navCompareFull,
    AppRoute.dualPlayer => AppStrings.navDualPlayerFull,
    AppRoute.imageCompare => AppStrings.navImageCompareFull,
    AppRoute.laqtat => AppStrings.navLaqtat,
    AppRoute.losslessTrim => AppStrings.navLosslessTrimFull,
    AppRoute.coverEditor => AppStrings.navCoverEditorFull,
    AppRoute.metadataCleaner => AppStrings.navMetadataCleanerFull,
    AppRoute.mediaHealth => AppStrings.navMediaHealthFull,
    AppRoute.deepSearch => AppStrings.navDeepSearchFull,
    AppRoute.batchRename => AppStrings.navBatchRenameFull,
    AppRoute.duplicates => AppStrings.navDuplicatesFull,
    AppRoute.visualSimilarity => AppStrings.navVisualSimilarityFull,
    AppRoute.folderDiff => AppStrings.navFolderDiffFull,
    AppRoute.spaceAnalyzer => AppStrings.navSpaceAnalyzerFull,
    AppRoute.settings => AppStrings.navSettings,
  };

  String get bottomNavLabel => switch (this) {
    AppRoute.home => AppStrings.navHome,
    AppRoute.compare => AppStrings.navCompareShort,
    AppRoute.dualPlayer => AppStrings.navDualPlayerShort,
    AppRoute.imageCompare => AppStrings.navImageCompareShort,
    AppRoute.laqtat => AppStrings.navLaqtat,
    AppRoute.losslessTrim => AppStrings.navLosslessTrimShort,
    AppRoute.coverEditor => AppStrings.navCoverEditorShort,
    AppRoute.metadataCleaner => AppStrings.navMetadataCleanerShort,
    AppRoute.mediaHealth => AppStrings.navMediaHealthShort,
    AppRoute.deepSearch => AppStrings.navDeepSearchShort,
    AppRoute.batchRename => AppStrings.navBatchRenameShort,
    AppRoute.duplicates => AppStrings.navDuplicatesShort,
    AppRoute.visualSimilarity => AppStrings.navVisualSimilarityShort,
    AppRoute.folderDiff => AppStrings.navFolderDiffShort,
    AppRoute.spaceAnalyzer => AppStrings.navSpaceAnalyzerShort,
    AppRoute.settings => AppStrings.navSettings,
  };

  String get description => switch (this) {
    AppRoute.home => AppStrings.homeSubtitle,
    AppRoute.compare => AppStrings.compareDescription,
    AppRoute.dualPlayer => AppStrings.dualPlayerDescription,
    AppRoute.imageCompare => AppStrings.imageCompareDescription,
    AppRoute.laqtat => AppStrings.laqtatDescription,
    AppRoute.losslessTrim => AppStrings.losslessTrimDescription,
    AppRoute.coverEditor => AppStrings.coverEditorDescription,
    AppRoute.metadataCleaner => AppStrings.metadataCleanerDescription,
    AppRoute.mediaHealth => AppStrings.mediaHealthDescription,
    AppRoute.deepSearch => AppStrings.deepSearchDescription,
    AppRoute.batchRename => AppStrings.batchRenameDescription,
    AppRoute.duplicates => AppStrings.duplicatesDescription,
    AppRoute.visualSimilarity => AppStrings.visualSimilarityDescription,
    AppRoute.folderDiff => AppStrings.folderDiffDescription,
    AppRoute.spaceAnalyzer => AppStrings.spaceAnalyzerDescription,
    AppRoute.settings => AppStrings.settingsSubtitle,
  };

  Color get accentColor => switch (this) {
    AppRoute.home => AppColors.text,
    AppRoute.compare => AppColors.compareAccent,
    AppRoute.dualPlayer => AppColors.dualPlayerAccent,
    AppRoute.imageCompare => AppColors.imageCompareAccent,
    AppRoute.laqtat => AppColors.laqtatAccent,
    AppRoute.losslessTrim => AppColors.losslessTrimAccent,
    AppRoute.coverEditor => AppColors.coverEditorAccent,
    AppRoute.metadataCleaner => AppColors.metadataCleanerAccent,
    AppRoute.mediaHealth => AppColors.mediaHealthAccent,
    AppRoute.deepSearch => AppColors.deepSearchAccent,
    AppRoute.batchRename => AppColors.batchRenameAccent,
    AppRoute.duplicates => AppColors.duplicatesAccent,
    AppRoute.visualSimilarity => AppColors.visualSimilarityAccent,
    AppRoute.folderDiff => AppColors.folderDiffAccent,
    AppRoute.spaceAnalyzer => AppColors.spaceAnalyzerAccent,
    AppRoute.settings => AppColors.mutedText,
  };

  bool get isTool => this != AppRoute.home && this != AppRoute.settings;

  static List<AppRoute> get toolRoutes =>
      values.where((r) => r.isTool).toList(growable: false);
}

/// Manages active route selection and navigation back to home.
class NavigationController extends Notifier<AppRoute> {
  @override
  AppRoute build() => AppRoute.home;

  void select(AppRoute route) {
    if (state != route) {
      state = route;
    }
  }

  void goHome() => select(AppRoute.home);
}

final navigationProvider = NotifierProvider<NavigationController, AppRoute>(
  NavigationController.new,
);
