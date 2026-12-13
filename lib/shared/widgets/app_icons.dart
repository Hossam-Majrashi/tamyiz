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

      case AppRoute.imageCompare:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 4, 18, 16),
            const Radius.circular(2),
          ),
          paint,
        );
        canvas.drawLine(const Offset(12, 4), const Offset(12, 20), paint);

      case AppRoute.losslessTrim:
        canvas.drawCircle(const Offset(6, 7), 2.5, paint);
        canvas.drawCircle(const Offset(6, 17), 2.5, paint);
        canvas.drawLine(const Offset(8.5, 8.5), const Offset(20, 17), paint);
        canvas.drawLine(const Offset(8.5, 15.5), const Offset(20, 7), paint);

      case AppRoute.metadataCleaner:
        final shield = Path()
          ..moveTo(12, 3)
          ..lineTo(19, 6)
          ..lineTo(19, 12)
          ..cubicTo(19, 16.5, 16, 19.8, 12, 21)
          ..cubicTo(8, 19.8, 5, 16.5, 5, 12)
          ..lineTo(5, 6)
          ..close();
        canvas.drawPath(shield, paint);
        final chk = Path()
          ..moveTo(9.5, 12)
          ..lineTo(11.5, 14)
          ..lineTo(15, 10);
        canvas.drawPath(chk, paint);

      case AppRoute.mediaHealth:
        final pulse = Path()
          ..moveTo(3, 12)
          ..lineTo(7, 12)
          ..lineTo(9.5, 6)
          ..lineTo(13.5, 18)
          ..lineTo(16, 12)
          ..lineTo(21, 12);
        canvas.drawPath(pulse, paint);

      case AppRoute.batchRename:
        canvas.drawLine(const Offset(4, 7), const Offset(14, 7), paint);
        canvas.drawLine(const Offset(4, 12), const Offset(11, 12), paint);
        canvas.drawLine(const Offset(4, 17), const Offset(15, 17), paint);
        final pen = Path()
          ..moveTo(16, 14)
          ..lineTo(20, 10)
          ..lineTo(21.5, 11.5)
          ..lineTo(17.5, 15.5)
          ..lineTo(16, 15.5)
          ..close();
        canvas.drawPath(pen, paint);

      case AppRoute.visualSimilarity:
        final eye = Path()
          ..moveTo(2, 12)
          ..quadraticBezierTo(12, 5, 22, 12)
          ..quadraticBezierTo(12, 19, 2, 12)
          ..close();
        canvas.drawPath(eye, paint);
        canvas.drawCircle(const Offset(12, 12), 2.5, paint);

      case AppRoute.folderDiff:
        final folder = Path()
          ..moveTo(3, 6)
          ..lineTo(9, 6)
          ..lineTo(11, 8)
          ..lineTo(21, 8)
          ..lineTo(21, 18)
          ..lineTo(3, 18)
          ..close();
        canvas.drawPath(folder, paint);
        canvas.drawLine(const Offset(9, 13.5), const Offset(15, 13.5), paint);

      case AppRoute.spaceAnalyzer:
        canvas.drawCircle(const Offset(12, 12), 8.5, paint);
        final slice = Path()
          ..moveTo(12, 12)
          ..lineTo(12, 3.5)
          ..moveTo(12, 12)
          ..lineTo(20.5, 12);
        canvas.drawPath(slice, paint);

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
