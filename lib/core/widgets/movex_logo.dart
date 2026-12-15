import 'package:material_ui/material_ui.dart';

/// Custom monochrome geometric Movex brand mark (bidirectional transfer arrows).
class MovexLogo extends StatelessWidget {
  const MovexLogo({
    super.key,
    this.size = 34,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final boxColor = isDark ? Colors.white : const Color(0xFF111114);
    final strokeColor = isDark ? const Color(0xFF0B0B0E) : Colors.white;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: boxColor,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: CustomPaint(
        painter: _MovexMarkPainter(color: strokeColor),
      ),
    );
  }
}

class _MovexMarkPainter extends CustomPainter {
  const _MovexMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    // Upper-right arrow
    final topLine = Path()
      ..moveTo(w * 0.27, h * 0.38)
      ..lineTo(w * 0.72, h * 0.38)
      ..moveTo(w * 0.58, h * 0.25)
      ..lineTo(w * 0.73, h * 0.38)
      ..lineTo(w * 0.58, h * 0.51);

    // Lower-left arrow
    final bottomLine = Path()
      ..moveTo(w * 0.73, h * 0.62)
      ..lineTo(w * 0.28, h * 0.62)
      ..moveTo(w * 0.42, h * 0.49)
      ..lineTo(w * 0.27, h * 0.62)
      ..lineTo(w * 0.42, h * 0.75);

    canvas.drawPath(topLine, paint);
    canvas.drawPath(bottomLine, paint);
  }

  @override
  bool shouldRepaint(covariant _MovexMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
