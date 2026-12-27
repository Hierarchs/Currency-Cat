import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'cantonese.dart';
import 'photo_text.dart';

/// Google's reader doesn't know 冇, "there isn't any", and takes it for 有,
/// "there is", which turns "no fish today" into "fish today". They only differ
/// in the two strokes inside, so this looks for those in the picture.
///
/// [pixels] are red, green, blue and alpha, for a picture of [size].
PhotoText fixMou(PhotoText photo, ByteData pixels, Size size) {
  // 冇 isn't used in Mandarin.
  if (photo.lines.any((l) => looksSimplified(l.text))) return photo;
  return PhotoText(photo.size, [
    for (final b in photo.blocks)
      [
        for (final l in b)
          if (l.text.contains('有'))
            PhotoLine(
              [
                for (final (i, c) in l.text.split('').indexed)
                  c == '有' && isHollow(l, i, pixels, size) ? '冇' : c,
              ].join(),
              l.corners,
              language: l.language,
            )
          else
            l,
      ],
  ]);
}

/// Whether character [at] of [line] has nothing inside its lower half.
bool isHollow(PhotoLine line, int at, ByteData pixels, Size size) =>
    emptiness(line, at, pixels, size) > .35;

/// The height of the largest gap inside character [at] of [line], where 1 is
/// the height of the character. 0 when the picture isn't clear enough to tell.
double emptiness(PhotoLine line, int at, ByteData pixels, Size size) {
  final w = size.width.toInt(), h = size.height.toInt();
  double light(Offset p) {
    final x = p.dx.round().clamp(0, w - 1), y = p.dy.round().clamp(0, h - 1);
    final i = (y * w + x) * 4;
    return pixels.getUint8(i) * .3 +
        pixels.getUint8(i + 1) * .59 +
        pixels.getUint8(i + 2) * .11;
  }

  // Chinese characters are all as wide as each other. Others are about half.
  double wide(String s) => s.split('').fold(0, (sum, c) {
    return sum + (c.codeUnitAt(0) < 0x2E80 ? .55 : 1);
  });
  final all = wide(line.text);
  final from = wide(line.text.substring(0, at)) / all;
  final to = wide(line.text.substring(0, at + 1)) / all;
  final [a, b, c, d] = line.corners;
  // Reading downward, the characters still stand upright.
  final vertical = (line.angle - pi / 2).abs() < pi / 4;
  Offset cell(double x, double y) {
    final along = from + (to - from) * (vertical ? y : x);
    final across = vertical ? 1 - x : y;
    return Offset.lerp(
      Offset.lerp(a, b, along),
      Offset.lerp(d, c, along),
      across,
    )!;
  }

  const n = 48;
  final grid = [
    for (var y = 0; y < n; y++)
      [for (var x = 0; x < n; x++) light(cell((x + .5) / n, (y + .5) / n))],
  ];
  // The paper is whatever is just outside the line.
  final outside = [
    for (var i = 0; i <= 12; i++)
      for (final (p, q) in [(a, d), (d, a)])
        light(Offset.lerp(p, p == a ? b : c, i / 12)! + (p - q) * .06),
  ]..sort();
  final paper = outside[outside.length ~/ 2];
  final contrast = [
    for (final row in grid)
      for (final v in row) (v - paper).abs(),
  ]..sort();
  final ink = contrast[(contrast.length * .95).toInt()];
  if (ink < 30) return 0;
  bool inked(int x, int y) => (grid[y][x] - paper).abs() > ink * .45;

  // The character's own top and bottom.
  final rows = [
    for (var y = 0; y < n; y++)
      if ([
            for (var x = n ~/ 4; x < n * 4 ~/ 5; x++)
              if (inked(x, y)) x,
          ].length >
          1)
        y,
  ];
  if (rows.isEmpty) return 0;
  final top = rows.first, bottom = rows.last + 1;
  if (bottom - top < n / 2) return 0;
  // Thin strokes can be faint, but they go all the way across. The sides can
  // be anywhere when the line wasn't measured well, so this tries three places.
  double gapNear(double middle) {
    final x = [
      for (var x = 0; x < n; x++)
        if ((x / n - middle).abs() < .07) x,
    ];
    final inside = [
      for (var y = top; y < bottom; y++)
        x.fold(0.0, (sum, x) => sum + (grid[y][x] - paper).abs()) / x.length,
    ];
    final blank = ([...inside]..sort())[inside.length ~/ 10];
    var longest = 0, gap = 0;
    for (final v in inside) {
      gap = v - blank > ink * .17 ? 0 : gap + 1;
      longest = max(longest, gap);
    }
    return longest / inside.length;
  }

  return [.46, .54, .62].map(gapNear).reduce(max);
}
