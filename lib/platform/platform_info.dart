import 'package:flutter/foundation.dart';

import '../core/l10n/app_strings.dart';

/// Platform shell category used to adapt layout and engine metadata.
enum PlatformShellKind { desktop, mobile, web }

/// Platform detection helpers safe to call across native and web targets.
abstract final class PlatformInfo {
  static PlatformShellKind currentShellKind({double? viewportWidth}) {
    if (kIsWeb) {
      return PlatformShellKind.web;
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => PlatformShellKind.mobile,
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.fuchsia => PlatformShellKind.desktop,
    };
  }

  static bool usesCompactNavigation(double viewportWidth) {
    if (kIsWeb) {
      return viewportWidth < 760;
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => viewportWidth < 760,
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.fuchsia => viewportWidth < 680,
    };
  }

  static String currentPlatformLabel() {
    if (kIsWeb) {
      return AppStrings.isEnglish
          ? 'Web (WebAssembly)'
          : 'الويب (WebAssembly)';
    }
    final desktopSuffix = AppStrings.isEnglish ? 'Desktop' : 'سطح المكتب';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.linux => 'Linux ($desktopSuffix)',
      TargetPlatform.macOS => 'macOS ($desktopSuffix)',
      TargetPlatform.windows => 'Windows ($desktopSuffix)',
      TargetPlatform.fuchsia => 'Fuchsia',
    };
  }

  static String currentPlatformArabicLabel() => currentPlatformLabel();
}
