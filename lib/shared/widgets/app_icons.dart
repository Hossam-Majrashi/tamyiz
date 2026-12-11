import 'package:material_ui/material_ui.dart';

import '../../core/navigation/app_route.dart';

/// Vector icons matching the exact stroke geometry in the System Design mockups.
class AppRouteIcon extends StatelessWidget {
  const AppRouteIcon({
    super.key,
    required this.route,
    required this.color,
    this.size = 20,
  });

  final AppRoute route;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _AppRouteIconPainter(route: route, color: color),
      ),
    );
  }
}

class _AppRouteIconPainter extends CustomPainter {
  const _AppRouteIconPainter({required this.route, required this.color});

  final AppRoute route;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 24.0;
    final scaleY = size.height / 24.0;
    canvas.save();
    canvas.scale(scaleX, scaleY);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (route) {
      case AppRoute.home:
        final path = Path()
          ..moveTo(3, 11)
          ..lineTo(12, 4)
          ..lineTo(21, 11)
          ..lineTo(21, 20)
          ..lineTo(3, 20)
          ..close();
        canvas.drawPath(path, paint);

      case AppRoute.compare:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 5, 8, 14),
            const Radius.circular(1.5),
          ),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(13, 5, 8, 14),
            const Radius.circular(1.5),
          ),
          paint,
        );

      case AppRoute.dualPlayer:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2.5, 5, 8.5, 14),
            const Radius.circular(1.5),
          ),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(13, 5, 8.5, 14),
            const Radius.circular(1.5),
          ),
          paint,
        );
        final tri1 = Path()
          ..moveTo(5.8, 9.5)
          ..lineTo(9.2, 12)
          ..lineTo(5.8, 14.5)
          ..close();
        final tri2 = Path()
          ..moveTo(16.2, 9.5)
          ..lineTo(19.6, 12)
          ..lineTo(16.2, 14.5)
          ..close();
        canvas.drawPath(tri1, paint);
        canvas.drawPath(tri2, paint);

      case AppRoute.laqtat:
        const rects = [
          Rect.fromLTWH(3, 3, 8, 8),
          Rect.fromLTWH(13, 3, 8, 8),
          Rect.fromLTWH(3, 13, 8, 8),
          Rect.fromLTWH(13, 13, 8, 8),
        ];
        for (final rect in rects) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(1)),
            paint,
          );
        }

      case AppRoute.coverEditor:
        final stem = Path()
          ..moveTo(9, 18)
          ..lineTo(9, 5)
          ..lineTo(20, 3)
          ..lineTo(20, 16);
        canvas.drawPath(stem, paint);
        canvas.drawCircle(const Offset(6, 18), 3, paint);
        canvas.drawCircle(const Offset(17, 16), 3, paint);

      case AppRoute.deepSearch:
        canvas.drawCircle(const Offset(11, 11), 7, paint);
        canvas.drawLine(
          const Offset(16.1, 16.1),
          const Offset(21, 21),
          paint,
        );

      case AppRoute.duplicates:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 7, 11, 13),
            const Radius.circular(2),
          ),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(9, 4, 11, 13),
            const Radius.circular(2),
          ),
          paint,
        );

      case AppRoute.settings:
        canvas.drawCircle(const Offset(12, 12), 3, paint);
        canvas.drawCircle(const Offset(12, 12), 8.5, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AppRouteIconPainter oldDelegate) {
    return oldDelegate.route != route || oldDelegate.color != color;
  }
}
