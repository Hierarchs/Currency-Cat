import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Soft hills and a low sun in a section's color, for the cat to stand in.
class Scenery extends StatelessWidget {
  const Scenery(this.color, {super.key, this.sun = const Alignment(.62, .1)});
  final Color color;
  final Alignment sun;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _SceneryPainter(
      tintFor(context, color),
      Theme.of(context).brightness == Brightness.light,
      sun,
    ),
  );
}

class _SceneryPainter extends CustomPainter {
  _SceneryPainter(this.color, this.light, this.sun);
  final Color color;
  final bool light;
  final Alignment sun;

  @override
  void paint(Canvas c, Size s) {
    final glow = light ? Colors.white : const Color(0xFFFFE2CF);
    final at = sun.alongSize(s);
    // Kept whole, since the page cuts off anything above the scene.
    final r = min(92.0, at.dy - 2);
    c.drawCircle(
      at,
      r,
      Paint()..color = glow.withValues(alpha: light ? .22 : .04),
    );
    c.drawCircle(
      at,
      r * .7,
      Paint()..color = glow.withValues(alpha: light ? .34 : .06),
    );

    // Same hue, a little richer with each hill towards the front.
    Color hill(double depth) {
      final h = HSLColor.fromColor(color);
      return h
          .withSaturation((h.saturation + depth * .5).clamp(0, 1))
          .withLightness((h.lightness - depth * (light ? 1 : -.5)).clamp(0, 1))
          .toColor();
    }

    final w = s.width, h = s.height;
    c.drawPath(
      Path()
        ..moveTo(0, h * .7)
        ..cubicTo(w * .2, h * .48, w * .34, h * .56, w * .5, h * .7)
        ..cubicTo(w * .66, h * .82, w * .8, h * .56, w, h * .62)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = hill(.05),
    );
    c.drawPath(
      Path()
        ..moveTo(0, h * .86)
        ..cubicTo(w * .26, h * .96, w * .5, h * .7, w * .74, h * .76)
        ..cubicTo(w * .86, h * .79, w * .94, h * .84, w, h * .8)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = hill(.11),
    );
  }

  @override
  bool shouldRepaint(_SceneryPainter o) =>
      o.color != color || o.light != light || o.sun != sun;
}
