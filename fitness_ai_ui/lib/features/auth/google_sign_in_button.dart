import 'package:flutter/material.dart';

class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.isLoading, required this.onPressed});

  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: SizedBox(
        width: 20,
        height: 20,
        child: isLoading
            ? CircularProgressIndicator(
                strokeWidth: 2,
                color: Theme.of(context).colorScheme.primary,
              )
            : const CustomPaint(painter: _GoogleLogoPainter()),
      ),
      label: const Text('Continue with Google'),
    );
  }
}

/// Vector CustomPainter drawing the official multi-color Google "G" logo
class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Offset center = Offset(w / 2, h / 2);
    final double radius = w / 2;
    final double strokeWidth = w * 0.22;

    final Rect rect = Rect.fromCircle(center: center, radius: radius - strokeWidth / 2);

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    // Red Top Arc (#EA4335)
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -0.785, 2.1, false, paint);

    // Yellow Left Arc (#FBBC05)
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 1.315, 1.05, false, paint);

    // Green Bottom Arc (#34A853)
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 2.365, 1.35, false, paint);

    // Blue Right Arc (#4285F4)
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, 3.715, 1.0, false, paint);

    // Blue Center Horizontal Bar (#4285F4)
    final Paint fillPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;

    final Path barPath = Path()
      ..addRect(Rect.fromLTWH(center.dx - strokeWidth / 4, center.dy - strokeWidth / 2, radius + strokeWidth / 4, strokeWidth));
    canvas.drawPath(barPath, fillPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
