import 'dart:math';
import 'dart:ui';

import 'cantonese.dart';
import 'language.dart';

/// The edge of a sign, taken for a letter.
final _edge = RegExp(r'^[|｜]\s*(?=[\u3040-\u30FF\u3400-\u9FFF\uAC00-\uD7A3])');

/// One line of text found in a photo.
class PhotoLine {
  PhotoLine(String text, this.corners, {this.language})
    : text = text.replaceFirst(_edge, '');
  final String text;

  /// Clockwise from the start of the first letter's top, so a tilted line has
  /// tilted corners. In pixels of the upright photo.
  final List<Offset> corners;

  /// What the reader took it for, such as `en`, or null.
  final String? language;

  /// In radians, clockwise.
  double get angle => (corners[1] - corners[0]).direction;
  double get height =>
      ((corners[3] - corners[0]).distance +
          (corners[2] - corners[1]).distance) /
      2;

  double get width =>
      ((corners[1] - corners[0]).distance +
          (corners[2] - corners[3]).distance) /
      2;
  Offset get center => corners.fold(Offset.zero, (sum, c) => sum + c) / 4;

  /// The reader gives short words that it didn't measure an angle of exactly
  /// zero, however tilted they are.
  bool get isMeasured => angle != 0 || width > height * 5;

  Map<String, Object?> toJson() => {
    't': text,
    'c': [
      for (final p in corners) ...[p.dx, p.dy],
    ],
    'l': ?language,
  };

  factory PhotoLine.fromJson(Map<String, dynamic> m) {
    final c = [for (final v in m['c'] as List) (v as num).toDouble()];
    return PhotoLine(m['t'] as String, [
      for (var i = 0; i < 8; i += 2) Offset(c[i], c[i + 1]),
    ], language: m['l'] as String?);
  }
}

/// Everything read in a photo. Lines that sit together are in one block.
class PhotoText {
  const PhotoText(this.size, this.blocks);
  final Size size;
  final List<List<PhotoLine>> blocks;

  Iterable<PhotoLine> get lines => blocks.expand((b) => b);
  bool get isEmpty => blocks.isEmpty;

  /// How far the photo is tilted: the middle of all its lines.
  double get angle => middleAngle(lines);

  Map<String, Object?> toJson() => {
    'size': [size.width, size.height],
    'blocks': [
      for (final b in blocks) [for (final l in b) l.toJson()],
    ],
  };

  factory PhotoText.fromJson(Map<String, dynamic> m) {
    final [w, h] = m['size'] as List;
    return PhotoText(Size((w as num).toDouble(), (h as num).toDouble()), [
      for (final b in m['blocks'] as List)
        [for (final l in b as List) PhotoLine.fromJson(l)],
    ]);
  }
}

/// Longer lines give a steadier angle, so they count for more.
double middleAngle(Iterable<PhotoLine> lines) {
  final measured = lines.where((l) => l.isMeasured);
  final sorted = [
    for (final l in measured) (angle: l.angle, weight: max(1, l.text.length)),
  ]..sort((a, b) => a.angle.compareTo(b.angle));
  final half = sorted.fold(0, (sum, l) => sum + l.weight) / 2;
  var seen = 0;
  for (final l in sorted) {
    seen += l.weight;
    if (seen >= half) return l.angle;
  }
  return 0;
}

/// [p] as it would be if the photo were turned back by [angle].
Offset straighten(Offset p, double angle) => Offset(
  p.dx * cos(angle) + p.dy * sin(angle),
  p.dy * cos(angle) - p.dx * sin(angle),
);

/// Something to translate in one go: a single line, or a sentence that runs
/// over several. Sits in a box at [angle].
class PhotoPiece {
  PhotoPiece(this.lines, double photoAngle)
    : text = _join(lines),
      angle = lines.any((l) => l.isMeasured) ? middleAngle(lines) : photoAngle;
  final List<PhotoLine> lines;
  final String text;
  final double angle;

  double get lineHeight =>
      lines.fold(0.0, (sum, l) => sum + l.height) / lines.length;

  /// Around all the lines, in a photo turned back by [angle].
  late final Rect box = () {
    final p = [
      for (final l in lines)
        for (final c in l.corners) straighten(c, angle),
    ];
    return Rect.fromLTRB(
      p.map((p) => p.dx).reduce(min),
      p.map((p) => p.dy).reduce(min),
      p.map((p) => p.dx).reduce(max),
      p.map((p) => p.dy).reduce(max),
    );
  }();
}

/// How far the text in [piece] can run to the right, before it would cover
/// something else or leave the photo. Up to 1.6 times as wide as it is.
double roomFor(PhotoPiece piece, PhotoText photo) {
  final box = piece.box, middle = box.center.dy;
  Offset at(Offset p) => straighten(p, piece.angle);
  var right = min(
    box.left + box.width * 1.6,
    at(Offset(photo.size.width, middle)).dx - piece.lineHeight,
  );
  for (final l in photo.lines) {
    if (piece.lines.contains(l)) continue;
    final c = [for (final p in l.corners) at(p)];
    final top = min(c[0].dy, c[1].dy), bottom = max(c[2].dy, c[3].dy);
    final left = min(c[0].dx, c[3].dx);
    if (bottom < box.top || top > box.bottom || left < box.center.dx) continue;
    right = min(right, left - piece.lineHeight * .5);
  }
  return max(box.width, right - box.left);
}

final _letter = RegExp(r'\p{L}', unicode: true);

/// Written without spaces between words.
final _dense = RegExp('[\u3041-\u30FF\u3400-\u9FFF]');

/// Words cut in two by a hyphen are put back together.
String _join(List<PhotoLine> lines) {
  var text = lines.first.text;
  for (final l in lines.skip(1)) {
    if (RegExp(r'\p{L}-$', unicode: true).hasMatch(text) &&
        RegExp(r'^\p{Ll}', unicode: true).hasMatch(l.text)) {
      text = text.substring(0, text.length - 1) + l.text;
    } else if (_dense.hasMatch(text[text.length - 1]) &&
        _dense.hasMatch(l.text[0])) {
      text += l.text;
    } else {
      text += ' ${l.text}';
    }
  }
  return text;
}

/// Splits a photo into pieces that make sense by themselves. Prices and other
/// things without letters are left out: they need no translating.
List<PhotoPiece> photoPieces(PhotoText photo) {
  final turn = photo.angle;
  final lines = photo.lines.toList();
  // Which line each one carries on in, by place in the list.
  final next = <int, int>{};
  for (final (i, a) in lines.indexed) {
    var closest = double.infinity;
    for (final (j, b) in lines.indexed) {
      if (i == j || next.containsValue(j)) continue;
      final gap = _gapBelow(a, b, turn);
      if (gap == null || gap >= closest || !_goesOn(a, b)) continue;
      closest = gap;
      next[i] = j;
    }
  }
  return [
        for (final i in List.generate(lines.length, (i) => i))
          if (!next.containsValue(i))
            [for (int? j = i; j != null; j = next[j]) lines[j]],
      ]
      .where((l) => l.any((l) => _letter.hasMatch(l.text)))
      .map((l) => PhotoPiece(l, turn))
      .toList();
}

/// The space between [a] and [b], or null when [b] isn't the next line of the
/// same text: right under it, and lined up on the left or in the middle.
double? _gapBelow(PhotoLine a, PhotoLine b, double turn) {
  Offset at(Offset p) => straighten(p, turn);
  final top = [at(a.corners[3]), at(a.corners[2])];
  final under = [at(b.corners[0]), at(b.corners[1])];
  final gap = (under[0].dy + under[1].dy - top[0].dy - top[1].dy) / 2;
  final height = min(a.height, b.height);
  if (gap < -height * .5 || gap > height * 1.1) return null;
  final left = (under[0].dx - top[0].dx).abs();
  final middle = (under[0].dx + under[1].dx - top[0].dx - top[1].dx).abs() / 2;
  return min(left, middle) < height * 1.5 ? gap : null;
}

/// Whether the sentence in [a] carries on in [b], the line under it. A menu
/// has one dish per line, so when in doubt they stay apart.
bool _goesOn(PhotoLine a, PhotoLine b) {
  final before = a.text, after = b.text;
  if (!_letter.hasMatch(before) || !_letter.hasMatch(after)) return false;
  if (RegExp(r'[.!?:。！？：…]$').hasMatch(before)) return false;
  // Different sizes are a heading and what's under it.
  final ratio = a.height / b.height;
  if (ratio > 1.35 || ratio < .74) return false;
  if (RegExp(r'^[\d•*·\-–]').hasMatch(after)) return false;
  if (RegExp(r'[,;、，&+]$|\p{L}-$', unicode: true).hasMatch(before)) return true;
  if (RegExp(r'^\p{Ll}', unicode: true).hasMatch(after)) return true;
  if (RegExp(r'[\u1100-\u11FF\u3041-\u30FF\u3400-\u9FFF\uAC00-\uD7A3]')
      .hasMatch(before)) {
    // No capitals to go by, so only long lines that fill the width.
    return before.length >= 12 && a.width > b.width * .9;
  }
  // "Museum of", "Bitte die".
  return RegExp(r'(?:^|\s)\p{Ll}{1,3}$', unicode: true).hasMatch(before);
}

({int latin, int kana, int hangul, int han, int digits}) _count(
  PhotoText photo,
) {
  final text = photo.lines.map((l) => l.text).join();
  int count(String letters) =>
      RegExp('[$letters]', unicode: true).allMatches(text).length;
  return (
    latin: count(r'\p{sc=Latin}'),
    kana: count('\u3041-\u30FA'),
    hangul: count('\uAC00-\uD7A3'),
    han: count('\u3400-\u9FFF'),
    digits: count(r'\d'),
  );
}

/// Whether hardly any letters were found, as when Japanese is read as Latin.
bool mostlyNumbers(PhotoText photo) {
  final n = _count(photo);
  return n.latin < n.digits * .6;
}

/// How much of [photo] makes sense as [script].
int lettersIn(PhotoText photo, Script script) {
  final n = _count(photo);
  return switch (script) {
    Script.latin => n.latin,
    Script.chinese => n.han,
    // With hardly any kana it's Chinese.
    Script.japanese => n.kana * 8 > n.han ? n.kana + n.han : 0,
    Script.korean => n.hangul,
  };
}

/// What the words in a photo seem to be written in, or null when it can't be
/// told. Many signs say the same thing in English too, so when [expected] is
/// an Asian kind of writing, a little of it is enough.
Language? photoLanguage(PhotoText photo, {Script expected = Script.latin}) {
  final (:latin, :kana, :hangul, :han, digits: _) = _count(photo);
  // Latin names and brands are common on Asian signs, but not the reverse.
  if ((kana + hangul + han) * 4 > latin ||
      expected != Script.latin && lettersIn(photo, expected) > 1) {
    if (hangul > kana + han) return Language.korean;
    if (kana * 8 > han) return Language.japanese;
    return photo.lines.any((l) => looksCantonese(l.text))
        ? Language.cantonese
        : Language.mandarin;
  }
  final letters = <Language, int>{};
  for (final l in photo.lines) {
    final known = Language.values.where((x) => x.code == l.language);
    if (known.isEmpty) continue;
    letters.update(
      known.first,
      (n) => n + l.text.length,
      ifAbsent: () => l.text.length,
    );
  }
  if (letters.isEmpty) return null;
  final best = letters.entries.reduce((a, b) => b.value > a.value ? b : a);
  return best.value * 2 > latin ? best.key : null;
}
