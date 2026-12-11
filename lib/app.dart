import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/l10n/app_strings.dart';
import 'core/navigation/app_route.dart';
import 'core/theme/app_theme.dart';
import 'platform/platform_info.dart';
import 'screens/desktop/desktop_shell.dart';
import 'screens/mobile/mobile_shell.dart';
import 'screens/web/web_shell.dart';

/// Root application widget configuring Arabic RTL localization, dark theme, and platform shells.
class TamyizApp extends ConsumerWidget {
  const TamyizApp({super.key, this.shellKindOverride});

  /// Optional override used by tests to exercise Desktop, Mobile, and Web shells.
  final PlatformShellKind? shellKindOverride;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeRoute = ref.watch(navigationProvider);
    final controller = ref.read(navigationProvider.notifier);
    final language = ref.watch(languageProvider);
    AppStrings.language = language;
    final shellKind = shellKindOverride ?? PlatformInfo.currentShellKind();

    return MaterialApp(
      title: AppStrings.appWindowTitle,
      debugShowCheckedModeBanner: false,
      locale: Locale(language.code),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: ThemeMode.dark,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      builder: (context, child) {
        return Directionality(
          textDirection: language.isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: switch (shellKind) {
        PlatformShellKind.desktop => DesktopShell(
          activeRoute: activeRoute,
          onSelectRoute: controller.select,
          onBackHome: controller.goHome,
        ),
        PlatformShellKind.mobile => MobileShell(
          activeRoute: activeRoute,
          onSelectRoute: controller.select,
          onBackHome: controller.goHome,
        ),
        PlatformShellKind.web => WebShell(
          activeRoute: activeRoute,
          onSelectRoute: controller.select,
          onBackHome: controller.goHome,
        ),
      },
    );
  }
}
