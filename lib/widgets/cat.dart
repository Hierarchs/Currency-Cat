import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'motion.dart';

enum Outfit {
  plain,
  travel,
  miner,
  chef,
  gym,
  runner,
  waiter,
  archivist,
  interpreter,
  captain,
  friend,
  mechanic,
}

/// Placeholder mascot. The base cat is drawn once and each outfit is a layer
/// on top, so final artwork can replace either without touching the screens.
class Cat extends StatelessWidget {
  const Cat(
    this.outfit, {
    super.key,
    this.size = 96,
    this.asleep = false,
    this.faceOnly = false,
  });
  final Outfit outfit;
  final double size;
  final bool asleep;

  /// Zooms in on the head and hat, for icons.
  final bool faceOnly;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: faceOnly || asleep ? _paint(0) : Blink(builder: _paint),
  );

  Widget _paint(double closed) => CustomPaint(
    size: Size.square(size),
    painter: _CatPainter(outfit, asleep, faceOnly, closed),
  );
}

const _fur = Color(0xFFF59A45);
const _stripe = Color(0xFFD06F1F);
const _cream = Color(0xFFFFE9CF);
const _ink = Color(0xFF3A2519);
const _pink = Color(0xFFF08C8C);
const _balloon = Color(0xFFE85D8A);

class _CatPainter extends CustomPainter {
  _CatPainter(this.outfit, this.asleep, this.faceOnly, this.closed);
  final Outfit outfit;
  final bool asleep, faceOnly;

  /// How far through a blink, from 0 to 1.
  final double closed;

  Paint _f(Color c) => Paint()..color = c;
  Paint _s(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  Rect _oval(double cx, double cy, double w, double h) =>
      Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
  RRect _box(double l, double t, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r));
  Path _poly(List<double> p) {
    final path = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i < p.length; i += 2) {
      path.lineTo(p[i], p[i + 1]);
    }
    return path..close();
  }

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 100);
    if (faceOnly) {
      c.scale(1.22);
      c.translate(-9, 6);
      _head(c);
      _headOutfit(c);
      return;
    }
    if (outfit == Outfit.travel) {
      c.drawRRect(_box(20, 62, 60, 31, 10), _f(const Color(0xFF2F7F86)));
    }
    _body(c);
    _bodyOutfit(c);
    _head(c);
    _headOutfit(c);
  }

  void _body(Canvas c) {
    c.drawPath(
      Path()
        ..moveTo(70, 92)
        ..cubicTo(98, 96, 98, 70, 88, 66),
      _s(_fur, 8),
    );
    c.drawPath(
      Path()
        ..moveTo(91, 71)
        ..lineTo(88, 66),
      _s(_stripe, 8),
    );
    c.drawOval(_oval(50, 80, 50, 38), _f(_fur));
    c.drawOval(_oval(50, 83, 27, 28), _f(_cream));
    for (final x in [38.0, 62.0]) {
      c.drawOval(_oval(x, 96, 16, 8), _f(_cream));
    }
  }

  void _head(Canvas c) {
    for (final m in [1.0, -1.0]) {
      c.save();
      c.translate(50, 0);
      c.scale(m, 1);
      c.drawPath(_poly([-31, 40, -29, 15, -9, 27]), _s(_fur, 4));
      c.drawPath(_poly([-31, 40, -29, 15, -9, 27]), _f(_fur));
      c.drawPath(_poly([-26, 32, -25.5, 21, -16, 27]), _f(_pink));
      c.restore();
    }
    c.drawOval(_oval(50, 47, 70, 52), _f(_fur));
    for (final (x, y) in [(42.0, 30.0), (50.0, 32.0), (58.0, 30.0)]) {
      c.drawLine(Offset(x, y - 5), Offset(x, y + 1), _s(_stripe, 3.4));
    }
    for (final (a, b) in [(18.0, 24.0), (82.0, 76.0)]) {
      c.drawLine(Offset(a, 45), Offset(b, 46), _s(_stripe, 3));
      c.drawLine(
        Offset(a + (a < 50 ? 1 : -1), 53),
        Offset(b, 52.5),
        _s(_stripe, 3),
      );
    }
    c.drawOval(_oval(50, 59, 27, 19), _f(_cream));
    for (final x in [35.0, 65.0]) {
      if (asleep) {
        c.drawArc(_oval(x, 47, 10, 7), 0.2, 2.75, false, _s(_ink, 2.4));
      } else {
        c.drawOval(_oval(x, 48 + closed, 9, 11 - 8.6 * closed), _f(_ink));
        if (closed < .4) {
          c.drawCircle(Offset(x + 1.6, 45.6), 1.9, _f(Colors.white));
        }
      }
      c.drawOval(
        _oval(x < 50 ? 28 : 72, 58, 9, 5),
        _f(_pink.withValues(alpha: .55)),
      );
    }
    c.drawPath(_poly([47, 53.5, 53, 53.5, 50, 56.5]), _s(_pink, 1.6));
    c.drawPath(_poly([47, 53.5, 53, 53.5, 50, 56.5]), _f(_pink));
    c.drawPath(
      Path()
        ..moveTo(43.5, 59.5)
        ..quadraticBezierTo(47, 63.5, 50, 59)
        ..quadraticBezierTo(53, 63.5, 56.5, 59.5),
      _s(_ink, 1.9),
    );
  }

  void _label(Canvas c, String text, Color color, double top) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'DM Sans',
          fontSize: 13,
          height: 1,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(50 - tp.width / 2, top));
  }

  void _bodyOutfit(Canvas c) {
    switch (outfit) {
      case Outfit.mechanic:
        // Overalls, and a spanner in one paw.
        const denim = Color(0xFF4A6FA5);
        c.drawRRect(_box(35, 77, 30, 19, 5), _f(denim));
        for (final x in [38.0, 62.0]) {
          c.drawLine(Offset(x, 69), Offset(x, 80), _s(denim, 4.5));
          c.drawCircle(Offset(x, 79), 1.7, _f(const Color(0xFFF7C32E)));
        }
        c.drawRRect(_box(43, 84, 14, 7, 2), _s(const Color(0xFF35527D), 1.4));
        const steel = Color(0xFF8D979F);
        c.drawLine(const Offset(18, 93), const Offset(18, 68), _s(steel, 5));
        c.drawArc(
          Rect.fromCircle(center: const Offset(18, 60), radius: 6.5),
          -pi / 4,
          pi * 1.5,
          false,
          _s(steel, 5)..strokeCap = StrokeCap.butt,
        );
        c.drawOval(_oval(20, 83, 11, 8), _f(_cream));
      case Outfit.friend:
        // Holding a balloon.
        c.drawPath(
          Path()
            ..moveTo(24, 86)
            ..cubicTo(20, 76, 13, 78, 12, 62),
          _s(_ink, 1.2),
        );
        c.drawPath(_poly([12, 59, 8.5, 64, 15.5, 64]), _f(_balloon));
        c.drawOval(_oval(12, 47, 21, 26), _f(_balloon));
        c.drawOval(_oval(8, 41, 4.5, 7), _f(Colors.white70));
        c.drawOval(_oval(27, 86, 9, 7), _f(_cream));
      case Outfit.captain:
        // Holding a life ring.
        const middle = Offset(50, 85);
        c.drawCircle(middle, 11, _s(Colors.white, 7.5));
        for (var i = 0; i < 4; i++) {
          c.drawArc(
            Rect.fromCircle(center: middle, radius: 11),
            i * pi / 2 + pi / 4 - .38,
            .76,
            false,
            _s(const Color(0xFFE0483E), 7.5)..strokeCap = StrokeCap.butt,
          );
        }
        for (final r in [7.2, 14.8]) {
          c.drawCircle(middle, r, _s(const Color(0xFFCFC3B6), .8));
        }
        for (final x in [35.0, 65.0]) {
          c.drawOval(_oval(x, 85, 9, 7), _f(_cream));
        }
      case Outfit.interpreter:
        // A speech bubble, coming from the mouth.
        final bubble = Path.combine(
          PathOperation.union,
          Path()..addRRect(_box(29, 75, 42, 20, 7)),
          _poly([51, 70, 48, 78, 59, 78]),
        );
        c.drawPath(bubble, _f(Colors.white));
        c.drawPath(bubble, _s(const Color(0xFFC9D6E2), 1.2));
        _label(c, '¡Hola!', const Color(0xFF2B5C8A), 79);
      case Outfit.archivist:
        // Hugging a folder with papers sticking out.
        c.drawPath(_poly([35, 73, 63, 71, 64, 82, 36, 84]), _f(Colors.white));
        c.drawRRect(_box(31, 75, 15, 8, 2.5), _f(const Color(0xFFD9A441)));
        c.drawRRect(_box(31, 78, 38, 18, 3), _f(const Color(0xFFF2C25B)));
        c.drawRRect(_box(42, 84, 16, 5, 1.5), _f(Colors.white));
        for (final x in [32.0, 68.0]) {
          c.drawOval(_oval(x, 87, 9, 7), _f(_cream));
        }
      case Outfit.waiter:
        // Shirt front, bow tie, and the bill in one paw.
        c.drawPath(_poly([39, 72, 61, 72, 57, 96, 43, 96]), _f(Colors.white));
        for (final y in [84.0, 90.0]) {
          c.drawCircle(Offset(50, y), 1.3, _f(_ink));
        }
        c.drawPath(_poly([50, 76, 39, 70, 39, 82]), _f(_ink));
        c.drawPath(_poly([50, 76, 61, 70, 61, 82]), _f(_ink));
        c.drawCircle(const Offset(50, 76), 2.6, _f(const Color(0xFF6B4A38)));
        c.drawPath(
          _poly([
            70, 72, 88, 70, 90, 92, 87, 90.5, 84, 93, //
            81, 91.2, 78, 94, 75, 92, 72, 94.5,
          ]),
          _f(Colors.white),
        );
        c.drawPath(
          _poly([
            70, 72, 88, 70, 90, 92, 87, 90.5, 84, 93, //
            81, 91.2, 78, 94, 75, 92, 72, 94.5,
          ]),
          _s(const Color(0xFFCFC3B6), 1.2),
        );
        for (final y in [76.0, 80.0, 84.0]) {
          c.drawLine(
            Offset(73.5, y + .4),
            Offset(y == 84 ? 80 : 85.5, y - .8),
            _s(const Color(0xFF9A8B7D), 1.5),
          );
        }
      case Outfit.plain:
        break;
      case Outfit.travel:
        for (final x in [33.0, 67.0]) {
          c.drawLine(
            Offset(x, 68),
            Offset(x, 90),
            _s(const Color(0xFF1F5E64), 5),
          );
        }
      case Outfit.miner:
        c.drawPath(
          _poly([38, 84, 45, 76, 57, 77, 63, 85, 57, 93, 43, 92]),
          _f(const Color(0xFFF7C32E)),
        );
        c.drawPath(
          _poly([45, 76, 57, 77, 52, 84]),
          _f(const Color(0xFFFFE27A)),
        );
      case Outfit.chef:
        c.drawRRect(_box(35, 74, 30, 22, 5), _f(Colors.white));
        c.drawRRect(_box(42, 83, 16, 8, 2.5), _s(const Color(0xFFD9CFC4), 1.5));
      case Outfit.gym:
        c.drawLine(
          const Offset(26, 86),
          const Offset(74, 86),
          _s(const Color(0xFF6A7178), 4),
        );
        for (final x in [18.0, 74.0]) {
          c.drawRRect(_box(x, 76, 8, 20, 3), _f(const Color(0xFF353C44)));
        }
      case Outfit.runner:
        c.drawRRect(_box(33, 72, 34, 16, 4), _f(Colors.white));
        _label(c, '09', const Color(0xFF3B4A8C), 74);
        for (final x in [29.0, 54.0]) {
          c.drawRRect(_box(x, 90, 18, 9, 4), _f(const Color(0xFFE0483E)));
          c.drawRRect(_box(x, 96, 18, 3, 1.5), _f(Colors.white));
        }
    }
    if (outfit == Outfit.plain) {
      c.drawArc(
        _oval(50, 66, 36, 16),
        0.3,
        2.55,
        false,
        _s(const Color(0xFF2F7F86), 4),
      );
      c.drawCircle(const Offset(50, 78), 5.5, _f(const Color(0xFFF7C32E)));
      c.drawCircle(const Offset(50, 78), 3.3, _s(const Color(0xFFC98F0E), 1.2));
    }
  }

  void _headOutfit(Canvas c) {
    switch (outfit) {
      case Outfit.mechanic:
        // A soft cap with its peak to one side.
        c.drawPath(
          Path()
            ..moveTo(28, 25)
            ..cubicTo(28, 2, 72, 2, 72, 25)
            ..close(),
          _f(const Color(0xFF4A6FA5)),
        );
        c.drawRRect(_box(60, 20, 27, 6.5, 3.2), _f(const Color(0xFF35527D)));
        c.drawRRect(_box(28, 20, 44, 6.5, 2), _f(const Color(0xFF3F6194)));
        c.drawCircle(const Offset(50, 14), 4, _f(const Color(0xFFF7C32E)));
      case Outfit.friend:
        // A striped party hat.
        final hat = _poly([50, 1, 35, 27, 65, 27]);
        c.drawPath(hat, _s(const Color(0xFF3F9C95), 3));
        c.drawPath(hat, _f(const Color(0xFF3F9C95)));
        c.save();
        c.clipPath(hat);
        for (final y in [9.0, 18.0, 27.0]) {
          c.drawLine(
            Offset(30, y + 4),
            Offset(70, y - 4),
            _s(const Color(0xFFFFE08A), 3.4),
          );
        }
        c.restore();
        c.drawCircle(const Offset(50, 2.5), 4.6, _f(_balloon));
      case Outfit.captain:
        // A white cap with a gold badge.
        c.drawPath(
          Path()
            ..moveTo(31, 21)
            ..cubicTo(16, 12, 26, 3, 50, 3)
            ..cubicTo(74, 3, 84, 12, 69, 21)
            ..close(),
          _f(Colors.white),
        );
        c.drawPath(
          Path()
            ..moveTo(30, 27)
            ..quadraticBezierTo(50, 40, 70, 27)
            ..quadraticBezierTo(50, 22, 30, 27)
            ..close(),
          _f(const Color(0xFF1C2333)),
        );
        c.drawRRect(_box(30, 18, 40, 9.5, 2.5), _f(const Color(0xFF2B3768)));
        c.drawCircle(const Offset(50, 17), 5, _f(const Color(0xFFF7C32E)));
        c.drawCircle(
          const Offset(50, 17),
          2.6,
          _s(const Color(0xFFC98F0E), 1.3),
        );
      case Outfit.interpreter:
        // A headset with a microphone.
        c.drawPath(
          Path()
            ..moveTo(15, 46)
            ..cubicTo(15, 12, 85, 12, 85, 46),
          _s(const Color(0xFF353C44), 5),
        );
        c.drawPath(
          Path()
            ..moveTo(15, 54)
            ..quadraticBezierTo(17, 69, 34, 66),
          _s(const Color(0xFF353C44), 2.6),
        );
        c.drawOval(_oval(36, 65.5, 8, 5.5), _f(const Color(0xFF353C44)));
        for (final x in [15.0, 85.0]) {
          c.drawRRect(
            _box(x - 6, 39, 12, 19, 5.5),
            _f(const Color(0xFF353C44)),
          );
          c.drawRRect(_box(x - 3, 43, 6, 11, 3), _f(const Color(0xFF4E8FC7)));
        }
      case Outfit.archivist:
        final frame = _s(const Color(0xFF7A2E3A), 2.8);
        for (final x in [35.0, 65.0]) {
          c.drawCircle(
            Offset(x, 48),
            10.5,
            _f(Colors.white.withValues(alpha: .28)),
          );
          c.drawCircle(Offset(x, 48), 10.5, frame);
        }
        c.drawLine(const Offset(45.5, 47), const Offset(54.5, 47), frame);
        c.drawLine(const Offset(24.5, 46), const Offset(16.5, 43), frame);
        c.drawLine(const Offset(75.5, 46), const Offset(83.5, 43), frame);
      case Outfit.waiter:
        // A curled moustache, so the outfit still reads in small icons.
        for (final m in [1.0, -1.0]) {
          c.save();
          c.translate(50, 0);
          c.scale(m, 1);
          c.drawPath(
            Path()
              ..moveTo(0, 57)
              ..cubicTo(5, 54.5, 12, 58, 14, 61)
              ..cubicTo(17, 62, 19.5, 59.5, 18.5, 56.5)
              ..cubicTo(24, 60.5, 19, 67, 13, 65.5)
              ..cubicTo(8, 65, 3, 62.5, 0, 60.5)
              ..close(),
            _f(_ink),
          );
          c.restore();
        }
      case Outfit.plain:
        break;
      case Outfit.travel:
        c.drawOval(_oval(50, 26, 66, 13), _f(const Color(0xFFE8C889)));
        c.drawPath(
          Path()
            ..moveTo(32, 25)
            ..cubicTo(32, 2, 68, 2, 68, 25)
            ..close(),
          _f(const Color(0xFFF2D9A4)),
        );
        c.drawRect(
          const Rect.fromLTWH(32, 19.5, 36, 5.5),
          _f(const Color(0xFFD9503F)),
        );
      case Outfit.miner:
        c.drawPath(
          Path()
            ..moveTo(27, 29)
            ..cubicTo(27, 3, 73, 3, 73, 29)
            ..close(),
          _f(const Color(0xFFF2B01E)),
        );
        c.drawRRect(_box(22, 26, 56, 6, 3), _f(const Color(0xFFC98706)));
        c.drawCircle(const Offset(50, 18), 7, _f(const Color(0xFF4B5258)));
        c.drawCircle(const Offset(50, 18), 4.8, _f(const Color(0xFFFFF6C4)));
      case Outfit.chef:
        for (final (x, y, r) in [
          (38.0, 13.0, 9.0),
          (50.0, 10.0, 10.0),
          (62.0, 13.0, 9.0),
        ]) {
          c.drawCircle(Offset(x, y), r + .8, _f(const Color(0xFFD9CFC4)));
        }
        for (final (x, y, r) in [
          (38.0, 13.0, 9.0),
          (50.0, 10.0, 10.0),
          (62.0, 13.0, 9.0),
        ]) {
          c.drawCircle(Offset(x, y), r, _f(Colors.white));
        }
        c.drawRRect(_box(34, 16, 32, 14, 3), _f(Colors.white));
        c.drawLine(
          const Offset(36, 25),
          const Offset(64, 25),
          _s(const Color(0xFFD9CFC4), 1.5),
        );
      case Outfit.gym:
        c.drawPath(
          Path()
            ..moveTo(20, 36)
            ..quadraticBezierTo(50, 25, 80, 36),
          _s(const Color(0xFFE0483E), 7),
        );
        c.drawPath(
          Path()
            ..moveTo(21, 36)
            ..quadraticBezierTo(50, 25, 79, 36),
          _s(Colors.white, 1.6),
        );
      case Outfit.runner:
        c.drawPath(
          Path()
            ..moveTo(28, 29)
            ..cubicTo(30, 7, 66, 5, 71, 28)
            ..close(),
          _f(const Color(0xFF3B4A8C)),
        );
        c.drawPath(
          Path()
            ..moveTo(52, 25)
            ..quadraticBezierTo(80, 20, 90, 31)
            ..quadraticBezierTo(74, 31, 52, 30.5)
            ..close(),
          _f(const Color(0xFF2B3768)),
        );
    }
  }

  @override
  bool shouldRepaint(_CatPainter o) =>
      o.outfit != outfit ||
      o.asleep != asleep ||
      o.faceOnly != faceOnly ||
      o.closed != closed;
}
