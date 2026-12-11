import 'package:material_ui/material_ui.dart';

import '../core/l10n/app_strings.dart';
import '../core/navigation/app_route.dart';
import '../core/theme/app_colors.dart';
import '../shared/widgets/tool_card.dart';

/// Home screen displaying the three tool cards for desktop/web or mobile layouts.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.compact,
    required this.onSelectRoute,
  });

  final bool compact;
  final ValueChanged<AppRoute> onSelectRoute;

  static const List<AppRoute> _toolRoutes = [
    AppRoute.compare,
    AppRoute.dualPlayer,
    AppRoute.laqtat,
    AppRoute.coverEditor,
    AppRoute.deepSearch,
    AppRoute.duplicates,
  ];

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppStrings.appName,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.mutedText,
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                AppStrings.homeTitle,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < _toolRoutes.length; i++) ...[
              ToolCard(
                route: _toolRoutes[i],
                compact: true,
                onOpen: () => onSelectRoute(_toolRoutes[i]),
              ),
              if (i < _toolRoutes.length - 1) const SizedBox(height: 14),
            ],
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(40),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppStrings.homeTitle,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppStrings.homeSubtitle,
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.mutedText,
                ),
              ),
              const SizedBox(height: 24),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final crossAxisCount = width >= 760
                      ? 3
                      : width >= 500
                      ? 2
                      : 1;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _toolRoutes.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      mainAxisExtent: 236,
                    ),
                    itemBuilder: (context, index) {
                      final route = _toolRoutes[index];
                      return ToolCard(
                        route: route,
                        compact: false,
                        onOpen: () => onSelectRoute(route),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
