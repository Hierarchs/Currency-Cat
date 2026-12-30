import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../logic/split.dart';
import '../theme.dart';

/// A bill as an arc, with one block for each person, sized by what they pay.
/// The first block is the user's own.
class ShareArc extends StatelessWidget {
  const ShareArc(this.split, this.shares, {super.key, required this.child});
  final BillSplit split;
  final List<double> shares;

  /// Sits inside the arc.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final paid = shares.fold(0.0, (a, b) => a + b);
    final whole = max(split.total, paid);
    final parts = [
      for (final s in shares) whole > 0 ? s / whole : 1 / shares.length,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final radius = min(box.maxWidth / 2, 180.0);
        return Center(
          child: SizedBox(
            width: radius * 2,
            height: radius * 1.12,
            child: TweenAnimationBuilder(
              tween: _PartsTween(begin: const [], end: parts),
              duration: const Duration(milliseconds: 520),
              curve: easeOut,
              builder: (_, parts, child) => CustomPaint(
                painter: _ArcPainter(parts, lit: whole > 0),
                child: child,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  radius * .4,
                  radius * .5,
                  radius * .4,
                  0,
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: radius * 1.1),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// People who join grow from nothing, and people who leave shrink away.
class _PartsTween extends Tween<List<double>> {
  _PartsTween({super.begin, super.end});

  @override
  List<double> lerp(double t) {
    final a = begin!, b = end!;
    double at(List<double> l, int i) => i < l.length ? l[i] : 0;
    return [
      for (var i = 0; i < (t == 1 ? b.length : max(a.length, b.length)); i++)
        at(a, i) + (at(b, i) - at(a, i)) * t,
    ];
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.parts, {required this.lit});
  final List<double> parts;
  final bool lit;

  static const _empty = Color(0xFF3B3934);
  static const _others = [Color(0xFFD9D4C8), Color(0xFFB3ADA0)];

  @override
  void paint(Canvas c, Size s) {
    final center = Offset(s.width / 2, s.width / 2);
    final outer = s.width / 2, inner = outer * .68;
    // A little more than half a circle.
    const start = pi - .16, full = pi + .32;
    final gap = min(.05, full / max(parts.length, 1) * .22);

    void block(double from, double sweep, Color color) {
      final a0 = from + gap / 2, a1 = from + sweep - gap / 2;
      if (a1 - a0 < .004) return;
      // Fill a smaller block, then outline it with round joins, which rounds
      // off the corners.
      final r = min(10.0, (a1 - a0) * inner / 2.4);
      final ro = outer - r, ri = inner + r;
      final path = Path()
        ..addArc(
          Rect.fromCircle(center: center, radius: ro),
          a0 + r / ro,
          max(0.0, a1 - a0 - 2 * r / ro),
        )
        ..arcTo(
          Rect.fromCircle(center: center, radius: ri),
          a1 - r / ri,
          -max(0.0, a1 - a0 - 2 * r / ri),
          false,
        )
        ..close();
      final paint = Paint()..color = color;
      c.drawPath(path, paint);
      c.drawPath(
        path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = r * 2,
      );
    }

    var at = start;
    for (final (i, p) in parts.indexed) {
      final sweep = full * p;
      block(
        at,
        sweep,
        !lit ? _empty : (i == 0 ? peach : _others[i.isOdd ? 0 : 1]),
      );
      at += sweep;
    }
    final left = start + full - at;
    if (left > .01) block(at, left, _empty);
  }

  @override
  bool shouldRepaint(_ArcPainter o) => o.parts != parts || o.lit != lit;
}
