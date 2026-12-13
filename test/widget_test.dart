import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tamyiz/app.dart';
import 'package:tamyiz/core/l10n/app_strings.dart';
import 'package:tamyiz/core/theme/app_colors.dart';
import 'package:tamyiz/platform/platform_info.dart';
import 'package:tamyiz/shared/widgets/app_bottom_nav.dart';
import 'package:tamyiz/shared/widgets/app_sidebar.dart';

void main() {
  testWidgets(
    'Desktop shell renders RTL right-side sidebar and switches tools in-window',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: TamyizApp(shellKindOverride: PlatformShellKind.desktop),
        ),
      );
      await tester.pumpAndSettle();

      // RTL directionality & dark background
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, isNull);
      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.theme?.scaffoldBackgroundColor, AppColors.background);
      expect(materialApp.themeMode, ThemeMode.dark);

      // Sidebar is on the right side in RTL (x >= 1040 on 1280px screen)
      final sidebarFinder = find.byType(AppSidebar);
      expect(sidebarFinder, findsOneWidget);
      final sidebarTopLeft = tester.getTopLeft(sidebarFinder);
      expect(sidebarTopLeft.dx, greaterThanOrEqualTo(1040));

      // App title, home heading, and all 14 tool open buttons
      expect(find.text(AppStrings.appName), findsOneWidget);
      expect(find.text(AppStrings.homeTitle), findsOneWidget);
      expect(find.text(AppStrings.openTool), findsNWidgets(14));

      // Verify sidebar ordering: Dual Player below Quality Compare, Space Analyzer inside tools scroll area, Settings pinned at bottom
      final compareY = tester
          .getTopLeft(find.descendant(of: sidebarFinder, matching: find.text(AppStrings.navCompareFull)))
          .dy;
      final dualY = tester
          .getTopLeft(find.descendant(of: sidebarFinder, matching: find.text(AppStrings.navDualPlayerFull)))
          .dy;
      final laqtatY = tester
          .getTopLeft(find.descendant(of: sidebarFinder, matching: find.text(AppStrings.navLaqtat)))
          .dy;
      final settingsY = tester
          .getTopLeft(find.descendant(of: sidebarFinder, matching: find.text(AppStrings.navSettings)))
          .dy;
      expect(dualY, greaterThan(compareY));
      expect(laqtatY, greaterThan(dualY));
      expect(settingsY, greaterThan(laqtatY));

      final spaceSidebarItem = find.descendant(
        of: sidebarFinder,
        matching: find.text(AppStrings.navSpaceAnalyzerFull),
      );
      await tester.ensureVisible(spaceSidebarItem);
      await tester.pumpAndSettle();
      final spaceVisibleY = tester.getTopLeft(spaceSidebarItem).dy;
      expect(settingsY, greaterThan(spaceVisibleY));

      // Navigate to Cover Editor via its card button (index 5 in AppRoute.toolRoutes)
      final openBtn = find.text(AppStrings.openTool).at(5);
      await tester.ensureVisible(openBtn);
      await tester.pumpAndSettle();
      await tester.tap(openBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('اختر ملف صوت أو فيديو لتعديل غلافه وبياناته'),
        findsOneWidget,
      );

      // Navigate to Settings from sidebar
      await tester.tap(find.text(AppStrings.navSettings));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.settingsSubtitle), findsOneWidget);

      // Back button returns to Home and meets >= 44px touch target
      final backFinder = find.bySemanticsLabel(AppStrings.backLabel).last;
      final backSize = tester.getSize(backFinder);
      expect(backSize.width, greaterThanOrEqualTo(44));
      expect(backSize.height, greaterThanOrEqualTo(44));

      await tester.tap(backFinder);
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.homeTitle), findsOneWidget);
    },
  );

  testWidgets(
    'Maximized 1920x1080 desktop Home fills full available width without left dead space',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: TamyizApp(shellKindOverride: PlatformShellKind.desktop),
        ),
      );
      await tester.pumpAndSettle();

      final gridRect = tester.getRect(find.byType(GridView));
      // Available main width is 1920 - 240 sidebar = 1680; with 36px padding on each side, GridView spans ~1608px
      expect(gridRect.width, greaterThan(1500));
      expect(gridRect.left, lessThanOrEqualTo(48));
    },
  );

  testWidgets(
    'Mobile shell renders bottom navigation with >= 44px targets and switches tools',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: TamyizApp(shellKindOverride: PlatformShellKind.mobile),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppBottomNav), findsOneWidget);
      expect(find.byType(AppSidebar), findsNothing);
      expect(find.text(AppStrings.appName), findsOneWidget);
      expect(find.text(AppStrings.homeTitle), findsOneWidget);

      // Bottom nav height meets >= 44px touch target requirement
      final bottomNavSize = tester.getSize(find.byType(AppBottomNav));
      expect(bottomNavSize.height, greaterThanOrEqualTo(44));

      // All 16 destinations exist in scrollable bottom navigation
      expect(find.text(AppStrings.navHome), findsOneWidget);
      expect(find.text(AppStrings.navCompareShort), findsOneWidget);
      expect(find.text(AppStrings.navDualPlayerShort), findsOneWidget);
      expect(find.text(AppStrings.navImageCompareShort), findsOneWidget);
      expect(find.text(AppStrings.navSpaceAnalyzerShort), findsOneWidget);
      expect(find.text(AppStrings.navSettings), findsOneWidget);

      // Scroll and switch to Laqtat tab via bottom navigation
      final laqtatTab = find.descendant(
        of: find.byType(AppBottomNav),
        matching: find.text(AppStrings.navLaqtat),
      );
      await tester.ensureVisible(laqtatTab);
      await tester.pumpAndSettle();
      await tester.tap(laqtatTab);
      await tester.pumpAndSettle();
      expect(find.text('اختر فيديو لاستخراج شبكة اللقطات'), findsOneWidget);
    },
  );

  testWidgets('Web shell shows local privacy banner and adapts layout', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: TamyizApp(shellKindOverride: PlatformShellKind.web),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppSidebar), findsOneWidget);
    expect(find.text(AppStrings.webPrivacyNotice), findsOneWidget);
  });

  testWidgets(
    'Settings switches language to English (LTR) and preserves Developer info at the bottom',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => AppStrings.language = AppLanguage.ar);

      await tester.pumpWidget(
        const ProviderScope(
          child: TamyizApp(shellKindOverride: PlatformShellKind.desktop),
        ),
      );
      await tester.pumpAndSettle();

      // Open Settings
      final settingsNav = find.text('الإعدادات');
      await tester.ensureVisible(settingsNav);
      await tester.pumpAndSettle();
      await tester.tap(settingsNav);
      await tester.pumpAndSettle();

      // Language toggle & Developer card (at bottom) visible in Arabic
      expect(find.text('اللغة'), findsOneWidget);
      expect(find.text('العربية'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('المطور'), findsOneWidget);
      expect(find.text('حسام حسن مجرشي'), findsOneWidget);
      expect(find.text('Hossam.Majrashi@gmail.com'), findsOneWidget);
      expect(
        find.text('https://hossam-majrashi.github.io/Works/'),
        findsOneWidget,
      );

      // Verify Developer section sits below Platform section (last item in Settings)
      final platformY = tester.getTopLeft(find.text('المنصة الحالية')).dy;
      final developerY = tester.getTopLeft(find.text('المطور')).dy;
      expect(developerY, greaterThan(platformY));

      // Switch to English
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      // Sidebar flips to LTR left side (dx == 0) and strings become English
      expect(tester.getTopLeft(find.byType(AppSidebar)).dx, lessThan(10));
      expect(find.text('Settings'), findsWidgets);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Developer'), findsOneWidget);

      // Developer name MUST stay identical across all languages
      expect(find.text('حسام حسن مجرشي'), findsOneWidget);
      expect(find.text('Hossam.Majrashi@gmail.com'), findsOneWidget);
      expect(
        find.text('https://hossam-majrashi.github.io/Works/'),
        findsOneWidget,
      );

      // Navigate Home and verify English Home UI
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a Tool'), findsOneWidget);
      expect(find.text('Quality Compare'), findsWidgets);
    },
  );

  testWidgets(
    'Mobile Settings layout displays Language switcher and Developer card without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => AppStrings.language = AppLanguage.ar);

      await tester.pumpWidget(
        const ProviderScope(
          child: TamyizApp(shellKindOverride: PlatformShellKind.mobile),
        ),
      );
      await tester.pumpAndSettle();

      final settingsNav = find.text('الإعدادات');
      await tester.ensureVisible(settingsNav);
      await tester.pumpAndSettle();
      await tester.tap(settingsNav);
      await tester.pumpAndSettle();

      expect(find.text('اللغة'), findsOneWidget);
      expect(find.text('المطور'), findsOneWidget);
      expect(find.text('حسام حسن مجرشي'), findsOneWidget);
      expect(
        find.text('https://hossam-majrashi.github.io/Works/'),
        findsOneWidget,
      );

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      expect(find.text('Developer'), findsOneWidget);
      expect(find.text('حسام حسن مجرشي'), findsOneWidget);
    },
  );
}
