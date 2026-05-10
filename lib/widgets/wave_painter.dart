import 'package:flutter/material.dart';
import '../constants.dart';

class WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()..style = PaintingStyle.fill;

    // Layer 1 – deepest wave (most opaque)
    paint.color = AppColors.primaryYellow;
    Path path1 = Path()
      ..moveTo(0, size.height)
      ..quadraticBezierTo(
        size.width * 0.25, size.height * 0.9,
        size.width * 0.5, size.height * 0.95,
      )
      ..quadraticBezierTo(
        size.width * 0.75, size.height,
        size.width, size.height * 0.9,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path1, paint);

    // Layer 2 – middle wave (70% opacity)
    paint.color = AppColors.primaryYellow.withOpacity(0.7);
    Path path2 = Path()
      ..moveTo(0, size.height * 0.95)
      ..quadraticBezierTo(
        size.width * 0.3, size.height * 0.85,
        size.width * 0.6, size.height * 0.9,
      )
      ..quadraticBezierTo(
        size.width * 0.85, size.height * 0.95,
        size.width, size.height * 0.85,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path2, paint);

    // Layer 3 – top wave (40% opacity)
    paint.color = AppColors.primaryYellow.withOpacity(0.4);
    Path path3 = Path()
      ..moveTo(0, size.height * 0.88)
      ..quadraticBezierTo(
        size.width * 0.35, size.height * 0.8,
        size.width * 0.65, size.height * 0.85,
      )
      ..quadraticBezierTo(
        size.width * 0.9, size.height * 0.9,
        size.width, size.height * 0.8,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path3, paint);
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}
