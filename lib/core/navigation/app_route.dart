import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';

/// Top-level destinations in the Tamyiz app shell.
enum AppRoute {
  home,
  compare,
  dualPlayer,
  laqtat,
  coverEditor,
  deepSearch,
  duplicates,
  settings;

  String get sidebarLabel => switch (this) {
    AppRoute.home => AppStrings.navHome,
    AppRoute.compare => AppStrings.navCompareFull,
    AppRoute.dualPlayer => AppStrings.navDualPlayerFull,
    AppRoute.laqtat => AppStrings.navLaqtat,
    AppRoute.coverEditor => AppStrings.navCoverEditorFull,
    AppRoute.deepSearch => AppStrings.navDeepSearchFull,
    AppRoute.duplicates => AppStrings.navDuplicatesFull,
    AppRoute.settings => AppStrings.navSettings,
  };

  String get bottomNavLabel => switch (this) {
    AppRoute.home => AppStrings.navHome,
    AppRoute.compare => AppStrings.navCompareShort,
    AppRoute.dualPlayer => AppStrings.navDualPlayerShort,
    AppRoute.laqtat => AppStrings.navLaqtat,
    AppRoute.coverEditor => AppStrings.navCoverEditorShort,
    AppRoute.deepSearch => AppStrings.navDeepSearchShort,
    AppRoute.duplicates => AppStrings.navDuplicatesShort,
    AppRoute.settings => AppStrings.navSettings,
  };

  String get description => switch (this) {
    AppRoute.home => AppStrings.homeSubtitle,
    AppRoute.compare => AppStrings.compareDescription,
    AppRoute.dualPlayer => AppStrings.dualPlayerDescription,
    AppRoute.laqtat => AppStrings.laqtatDescription,
    AppRoute.coverEditor => AppStrings.coverEditorDescription,
    AppRoute.deepSearch => AppStrings.deepSearchDescription,
    AppRoute.duplicates => AppStrings.duplicatesDescription,
    AppRoute.settings => AppStrings.settingsSubtitle,
  };

  Color get accentColor => switch (this) {
    AppRoute.home => AppColors.text,
    AppRoute.compare => AppColors.compareAccent,
    AppRoute.dualPlayer => AppColors.dualPlayerAccent,
    AppRoute.laqtat => AppColors.laqtatAccent,
    AppRoute.coverEditor => AppColors.coverEditorAccent,
    AppRoute.deepSearch => AppColors.deepSearchAccent,
    AppRoute.duplicates => AppColors.duplicatesAccent,
    AppRoute.settings => AppColors.mutedText,
  };

  bool get isTool =>
      this == AppRoute.compare ||
      this == AppRoute.dualPlayer ||
      this == AppRoute.laqtat ||
      this == AppRoute.coverEditor ||
      this == AppRoute.deepSearch ||
      this == AppRoute.duplicates;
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
