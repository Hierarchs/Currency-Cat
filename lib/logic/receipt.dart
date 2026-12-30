import 'dart:math';

import 'photo_text.dart';

class ReceiptItem {
  const ReceiptItem(this.name, this.amount);
  final String name;

  /// Below zero for a discount.
  final double amount;
}

/// What could be made out on a receipt. The user checks it before it's used.
class Receipt {
  const Receipt({
    this.title = '',
    this.currency,
    this.items = const [],
    this.tax = 0,
    this.tip = 0,
    this.total,
  });

  /// The shop or restaurant.
  final String title;

  /// Null when the receipt doesn't say.
  final String? currency;
  final List<ReceiptItem> items;

  /// Added on top of the items. Zero when prices already include it.
  final double tax, tip;

  /// As printed, or null when it wasn't found.
  final double? total;

  bool get isEmpty => items.isEmpty && total == null;
}

/// Makes sense of the text on a receipt. [usual] is the currency to assume
/// when there's only a `$`, or nothing at all.
Receipt readReceipt(PhotoText photo, {required String usual}) {
  var rows = photoRows(photo).map(_tidy).toList();
  final text = rows.map((r) => r.join(' ')).join('\n');
  final currency = _currency(text, usual);
  rows = [
    for (final row in rows)
      [...row.take(row.length - 1), _fixSign(row.last, currency)],
  ];
  final cents = _countsCents(rows);
  final scale = cents ? 100 : 1;

  final yen = currency == 'JPY' || currency == 'CNY';
  var (:prices, :header) = _prices(rows, cents: cents);
  var found = _addUp(prices, yen: yen);
  if (cents && !found.exact) {
    // "Burger  14" could be a price too, if it makes more sense that way.
    final whole = _addUp(
      _prices(rows, cents: true, whole: true).prices,
      yen: yen,
    );
    final r = whole.sums;
    final most = (r.total ?? 0) - r.tax - r.tip;
    if (whole.exact ||
        r.items.length > found.sums.items.length && _sum(r.items) <= most) {
      found = whole;
    }
  }
  final r = found.sums;
  // With nothing to share out, the whole bill is one item.
  final everything = r.items.isEmpty && r.total != null
      ? r.total! - r.tax - r.tip
      : 0;
  return Receipt(
    title: _title(header),
    currency: currency,
    items: [
      for (final (i, p) in r.items.indexed)
        ReceiptItem(
          p.name.isEmpty ? 'Item ${i + 1}' : p.name,
          p.amount / scale,
        ),
      if (everything > 0) ReceiptItem('Everything', everything / scale),
    ],
    tax: r.tax / scale,
    tip: r.tip / scale,
    total: r.total == null ? null : r.total! / scale,
  );
}

/// The rows with a price, and the ones above them. With [whole], a bare number
/// in a column of its own counts as a price without cents.
({List<_Price> prices, List<String> header}) _prices(
  List<List<String>> rows, {
  required bool cents,
  bool whole = false,
}) {
  final header = <String>[];
  final prices = <_Price>[];
  String? unpriced;
  for (final row in rows) {
    final line = row.join(' ').trim();
    if (_date.hasMatch(line) || _quantityOnly.hasMatch(line)) continue;
    final found = _amountAtEnd(row, cents) ?? (whole ? _wholeAtEnd(row) : null);
    if (found == null) {
      final known = const {_Kind.subtotal, _Kind.tax, _Kind.total, _Kind.skip};
      if (known.contains(_kind(line))) continue;
      if (prices.isEmpty) header.add(line);
      unpriced = _letters.allMatches(line).length > 1 ? line : null;
      continue;
    }
    // "AVOCADO" can be on the line above "4 EA @ 0.99   3.96".
    var name = _unitPrice.hasMatch(found.before) && unpriced != null
        ? ''
        : _itemName(found.before);
    if (name.isEmpty) name = _itemName(unpriced ?? '');
    unpriced = null;
    if (found.amount == 0) continue;
    prices.add(_Price(_kind(found.before), name, found.amount, found.signed));
  }

  return (prices: prices, header: header);
}

/// A row with a price on it.
class _Price {
  const _Price(this.kind, this.name, this.amount, this.signed);
  final _Kind kind;
  final String name;

  /// In cents, or whole yen and won.
  final int amount;

  /// Whether it had a currency sign.
  final bool signed;

  /// Without its first digit, which can be a sign that was misread: "23.75"
  /// for £3.75.
  _Price? get withoutFirst {
    final rest = int.parse(
      '$amount'.replaceFirst('-', '').substring(1).padLeft(1, '0'),
    );
    final whole = '$rest'.length == '${amount.abs()}'.length - 1;
    return whole && rest > 0 ? withAmount(rest) : null;
  }

  _Price withAmount(int amount) => _Price(kind, name, amount, signed);
}

typedef _Sums = ({List<_Price> items, int tax, int tip, int? total});

int _sum(Iterable<_Price> prices) => prices.fold(0, (sum, p) => sum + p.amount);

typedef _Found = ({bool exact, _Sums sums});

/// Sorts the prices into items, tax, tip and total.
_Found _addUp(List<_Price> prices, {required bool yen}) {
  final first = _sort(prices);
  if (first.exact) return first;
  // Something was misread. See if a currency sign that was taken for a digit
  // explains it: a yen sign looks like a 4. Changes as few prices as it can.
  final signs = prices.any((p) => p.signed);
  final doubtful = [
    for (final (i, p) in prices.indexed)
      if (!p.signed && (signs || yen && '${p.amount}'.startsWith('4')))
        if (p.withoutFirst case final fixed?) (i, fixed),
  ].take(10).toList();
  int bits(int mask) => mask.toRadixString(2).replaceAll('0', '').length;
  final masks = List.generate((1 << doubtful.length) - 1, (i) => i + 1)
    ..sort((a, b) => bits(a) != bits(b) ? bits(a) - bits(b) : a - b);
  for (final mask in masks) {
    final fixed = [...prices];
    for (final (bit, (i, price)) in doubtful.indexed) {
      if (mask & (1 << bit) != 0) fixed[i] = price;
    }
    final again = _sort(fixed);
    if (again.exact) return again;
  }
  return first;
}

typedef _Match = ({int tax, int tip, int? total, bool exact});

_Found _sorted(List<_Price> items, _Match m) => (
  exact: m.exact,
  sums: (items: items, tax: m.tax, tip: m.tip, total: m.total),
);

_Found _sort(List<_Price> prices) {
  List<int> amounts(_Kind kind) => [
    for (final p in prices)
      if (p.kind == kind) p.amount,
  ];
  final subtotals = amounts(_Kind.subtotal), totals = amounts(_Kind.total);
  final taxes = amounts(_Kind.tax), tips = amounts(_Kind.tip);

  // Payments and small print come after the sums, items before.
  const sums = {_Kind.subtotal, _Kind.tax, _Kind.total};
  const goods = {_Kind.other, _Kind.discount, _Kind.payment};
  final items = [
    for (final p in prices.takeWhile((p) => !sums.contains(p.kind)))
      if (goods.contains(p.kind))
        p.kind == _Kind.discount ? p.withAmount(-p.amount.abs()) : p,
  ];
  // Discounts can come after the subtotal, or even the total.
  final late = [
    for (final p in prices.skipWhile((p) => !sums.contains(p.kind)))
      if (p.kind == _Kind.discount) p.withAmount(-p.amount.abs()),
  ];
  _Match match(List<_Price> bought) =>
      _reconcile(_sum(bought), subtotals, taxes, tips, totals);

  // A cover charge can be one of the items, if the subtotal counts it.
  final early = prices.takeWhile((p) => !sums.contains(p.kind)).toList();
  if (early.any((p) => p.kind == _Kind.tip)) {
    final bought = [
      for (final p in early)
        if (p.kind == _Kind.tip || goods.contains(p.kind))
          p.kind == _Kind.discount ? p.withAmount(-p.amount.abs()) : p,
    ];
    final sum = _sum(bought);
    if (subtotals.contains(sum)) {
      final later = [
        for (final p in prices.skip(early.length))
          if (p.kind == _Kind.tip) p.amount,
      ];
      final r = _reconcile(sum, subtotals, taxes, later, totals);
      if (r.exact) return _sorted(bought, r);
    }
  }

  if (late.isNotEmpty) {
    final bought = [...items, ...late];
    final r = match(bought);
    if (r.exact) return _sorted(bought, r);
  }
  final all = match(items);
  if (all.exact) return _sorted(items, all);

  // The last ones may not be items, but sums like "Food" and "Drinks".
  for (var n = items.length - 1; n > 0; n--) {
    final bought = items.sublist(0, n);
    final r = match(bought);
    if (r.exact) return _sorted(bought, r);
  }
  // If the word for the total was misread, there's still a price that is the
  // sum of the ones before it.
  if (subtotals.isEmpty && totals.isEmpty) {
    for (var n = 2; n < items.length; n++) {
      final sum = _sum(items.take(n));
      if (items[n].amount != sum) continue;
      final rest = [for (final p in items.skip(n)) p.amount];
      final added = [...taxes, ...tips].fold(sum, (a, b) => a + b);
      final total = rest.contains(added) ? added : sum;
      return _sorted(
        items.sublist(0, n),
        _reconcile(sum, [sum], taxes, tips, [total]),
      );
    }
  }
  return _sorted(items, all);
}

/// Lines side by side on the paper, top to bottom and left to right. Photos
/// are never quite straight, so this follows the tilt of the text, which can
/// change from the top of the paper to the bottom.
List<List<String>> photoRows(PhotoText photo) {
  if (photo.isEmpty) return const [];
  final turn = photo.angle;
  final lines = [
    for (final l in photo.lines)
      (
        text: l.text,
        middle: straighten(l.center, turn),
        half: l.width / 2,
        height: l.height,
        // What tilt is left, if known.
        tilt: l.isMeasured ? tan(l.angle - turn) : null,
      ),
  ];
  final heights = [for (final l in lines) l.height]..sort();
  final height = heights[heights.length ~/ 2];
  final ys = [for (final l in lines) l.middle.dy],
      xs = lines.map((l) => l.middle.dx);
  final top = ys.reduce(min), tall = max(1.0, ys.reduce(max) - top);
  final across = (xs.reduce(min) + xs.reduce(max)) / 2;

  // Where each line would be on a straight photo, if the rest of the tilt
  // goes from [start] at the top to [start] + [change] at the bottom.
  double tiltAt(double y, double start, double change) =>
      start + change * (y - top) / tall;
  List<double> levels(double start, double change) => [
    for (final l in lines)
      l.middle.dy + tiltAt(l.middle.dy, start, change) * (across - l.middle.dx),
  ];

  // The best tilt puts prices level with their names, and agrees with the
  // angles that were measured. Longer lines are measured better.
  final leftOf = [
    for (final l in lines)
      [
        for (final (j, o) in lines.indexed)
          if (o.middle.dx + o.half < l.middle.dx - l.half + height * .5) j,
      ],
  ];
  final paired = max(1, leftOf.where((l) => l.isNotEmpty).length);
  final measured = lines.fold(
    0.0,
    (sum, l) => sum + (l.tilt == null ? 0 : l.half * l.half),
  );
  var best = levels(0, 0), bestScore = double.negativeInfinity;
  const step = pi / 180;
  for (var a = -10; a <= 10; a++) {
    for (var c = -8; c <= 8; c++) {
      final start = a * step / 4, change = c * step / 2;
      final y = levels(start, change);
      var score = 0.0;
      for (final (i, others) in leftOf.indexed) {
        var fit = 0.0;
        for (final j in others) {
          final off = (y[i] - y[j]) / (height * .5);
          fit = max(fit, 1 - off * off);
        }
        score += fit / paired;
      }
      for (final l in lines) {
        if (l.tilt == null) continue;
        final off = (l.tilt! - tiltAt(l.middle.dy, start, change)) / step;
        score -= .08 * off * off * l.half * l.half / measured;
      }
      if (score > bestScore) (best, bestScore) = (y, score);
    }
  }

  final level = [for (final (i, l) in lines.indexed) (line: l, y: best[i])]
    ..sort((a, b) => a.y.compareTo(b.y));
  final rows = <List<({double x, double end, double y, String text})>>[];
  for (final (:line, :y) in level) {
    final part = (
      x: line.middle.dx - line.half,
      end: line.middle.dx + line.half,
      y: y,
      text: line.text,
    );
    // The closest row that has room for it.
    final fits = rows.reversed.take(3).where((row) {
      final mean = row.fold(0.0, (sum, p) => sum + p.y) / row.length;
      return (y - mean).abs() < height * .55 &&
          row.every(
            (p) => p.end < part.x + height * .5 || p.x > part.end - height * .5,
          );
    }).firstOrNull;
    fits == null ? rows.add([part]) : fits.add(part);
  }
  return [
    for (final row in rows)
      [for (final p in row..sort((a, b) => a.x.compareTo(b.x))) p.text],
  ];
}

/// Wide digits to plain ones, and letters that are really numbers.
List<String> _tidy(List<String> row) => [
  for (final part in row)
    String.fromCharCodes([
          for (final c in part.runes)
            c >= 0xFF01 && c <= 0xFF5E ? c - 0xFEE0 : c,
        ])
        .replaceAll('\u3000', ' ')
        .replaceAll('￥', '¥')
        .replaceAll(RegExp('[−–—]'), '-')
        .replaceAllMapped(
          // "1O.5O" and "l4.50".
          RegExp(
            r'(?<![\p{L}\d])[\dOoIl|]+[.,][\dOoIl|]{1,2}[\dOo](?![\p{L}\d])',
            unicode: true,
          ),
          (m) => RegExp(r'\d').hasMatch(m[0]!)
              ? m[0]!
                    .replaceAll(RegExp('[Oo]'), '0')
                    .replaceAll(RegExp('[Il|]'), '1')
              : m[0]!,
        ),
];

/// Signs that are often taken for something else: "Y32.00", "4 160" for ¥160,
/// and "5,5009" for 5,500원.
String _fixSign(String price, String? currency) => switch (currency) {
  'JPY' || 'CNY' => price.replaceFirst(RegExp(r'^(?:Y\s?|4\s+)(?=\d)'), '¥'),
  'KRW' => price.replaceFirstMapped(
    RegExp(r'^(\d{1,3}(?:[.,]\d{3})+)9$'),
    (m) => '${m[1]}원',
  ),
  _ => price,
};

const _sign =
    r'(?:US\$|CA\$|A\$|[$€£¥₩]|(?:USD|EUR|GBP|CHF|CAD|AUD|MXN|'
    r'JPY|CNY|RMB|KRW)\b|[元円원])';

// A row ends in a tax letter, a star or a currency as often as in a price.
const _tail =
    r'(\s*-(?!\d))?\s*'
    '$_sign'
    r'?\s*(?:[A-Z*※#]{1,2}|軽|\(.\))?\s*$';

final _withCents = RegExp(
  r'(?<![\d.,])(-?)\s*'
  '$_sign'
  r'?\s*(-?)(?<![\d.,])'
  r"(\d{1,3}(?:[ .,'’]\d{3})+|\d{1,6})\s?[.,]\s?(\d{2})(?![\d%])(?!\s*%)",
);
final _whole = RegExp(
  r'(?<![\d.,])(-?)\s*'
  '($_sign)'
  r'?\s*(-?)(?<![\d.,/:])'
  r'(\d{1,3}(?:\s?[,.]\s?\d{3})+|\d{1,7})(?![\d%/:])(?!\s*%)',
);
final _ending = RegExp('^$_tail', unicode: true);

final _letters = RegExp(r'\p{L}', unicode: true);
final _date = RegExp(
  r'(?<!\d)\d{1,4}\s?([./-])\s?\d{1,2}\s?\1\s?\d{2,4}(?!\d)|\d年|\d년',
);

/// "2 @ 3.50", with the price of all of them on another line.
final _quantityOnly = RegExp(
  '$_each'
  r'\s*(?:/\s*\w+|ea)?\s*$',
  caseSensitive: false,
);
final _unitPrice = RegExp(_each, caseSensitive: false);
const _each =
    r'^\s*\d+(?:[.,]\d+)?\s*(?:kg|lbs?|g|oz|ea|pcs?|st|stk)?\s*(?:@|[x×]|[aà])\s*'
    '$_sign'
    r'?\s*\d+[.,]?\d*';

/// Whether prices here have two decimals. Yen and won don't.
bool _countsCents(List<List<String>> rows) {
  var with2 = 0, without = 0;
  for (final row in rows) {
    if (_last(_withCents, row.last) != null) {
      with2++;
    } else if (_last(_whole, row.last) case final m?
        when m[2] != null || m[4]!.contains(RegExp('[.,]'))) {
      without++;
    }
  }
  return with2 > 0 || without == 0 ? with2 * 2 >= without : false;
}

/// The last match of [amount], if nothing but small marks come after it.
RegExpMatch? _last(RegExp amount, String text) {
  final m = amount.allMatches(text).lastOrNull;
  return m != null && _ending.hasMatch(text.substring(m.end)) ? m : null;
}

/// The price at the end of a row, in cents, and what's written before it.
({int amount, String before, bool signed})? _amountAtEnd(
  List<String> row,
  bool cents,
) {
  final part = row.last;
  final m = _last(cents ? _withCents : _whole, part);
  if (m == null) return null;
  final minus =
      [m[1], cents ? m[2] : m[3]].contains('-') ||
      (_ending.firstMatch(part.substring(m.end))?[1] ?? '').isNotEmpty;
  String digits(String s) => s.replaceAll(RegExp(r'\D'), '');
  final int? amount;
  if (cents) {
    amount = int.tryParse('${digits(m[3]!)}${m[4]}');
  } else {
    // A bare number in the middle of a line could be anything.
    final alone = row.length > 1 && m.start == 0;
    final marked =
        m[2] != null ||
        m[4]!.contains(RegExp('[,.]')) ||
        RegExp(r'^\s*[元円원]').hasMatch(part.substring(m.end));
    if (!alone && !marked) return null;
    amount = int.tryParse(digits(m[4]!));
  }
  if (amount == null) return null;
  return (
    amount: minus ? -amount : amount,
    signed: RegExp(_sign).hasMatch(part.substring(m.start)),
    before: [
      ...row.take(row.length - 1),
      part.substring(0, m.start),
    ].join(' ').trim(),
  );
}

/// A price like "14", in a column of its own.
({int amount, String before, bool signed})? _wholeAtEnd(List<String> row) {
  final m = RegExp(
    '^($_sign)'
    r'?\s?(\d{1,4})$',
  ).firstMatch(row.last);
  final before = row.take(row.length - 1).join(' ');
  if (m == null || row.length < 2 || !_letters.hasMatch(before)) return null;
  if (_details.hasMatch(_plain(before))) return null;
  return (amount: int.parse(m[2]!) * 100, before: before, signed: m[1] != null);
}

/// What comes before numbers that aren't prices.
final _details = _words(
  r'table|guests?|covers?|check|order|server|cashier|reg(ister)?|store|'
      r'terminal|tisch|kasse|gaste|mesa|personas|couverts|tel|no|nr|qty',
  '#|桌|人数|人數|테이블|テーブル|名様|인원',
);

enum _Kind { subtotal, tax, tip, total, discount, payment, skip, other }

RegExp _words(String latin, String other) =>
    RegExp('(?<![a-z])(?:$latin)(?![a-z])|$other');

// Matched against lowercase text without accents. In order: the first that
// fits decides.
final _kinds = <(_Kind, RegExp)>[
  (
    _Kind.skip,
    _words(
      r'suggested.*|saved|savings?|you save.*|sugerid[oa].*|tip guide.*|'
          r'items?( sold| count)|(number|no|total) (of )?items?|articles?|'
          r'articulos?|artikel|points?|rounding|per person',
      r'点数|お買上.*点|您已节省|共.*件|品项|수량',
    ),
  ),
  (
    _Kind.payment,
    _words(
      r'cash|change|change due|visa|master ?card|amex|american express|'
          r'discover|debit|credit( card)?|card|tendered|payment|paid|auth.*|'
          r'approved|carte( bancaire)?|cb|especes|rendu|monnaie|bar|'
          r'bargeld|karte|kartenzahlung|ec|girocard|gegeben|ruckgeld|'
          r'wechselgeld|zuruck|efectivo|cambio|tarjeta|entregado|apple pay|'
          r'google pay|contactless',
      'お?預|お?釣|おつり|現金|現計|クレジット|電子マネー|微信|支付宝|现金|刷卡|'
          '找零|银行卡|现付|카드|현금|거스름|받은|승인',
    ),
  ),
  (
    _Kind.subtotal,
    _words(
      r'sub ?-?totals?|zwischensumme|sous ?-?total|total (ht|h\.t\.)|'
          r'hors taxes?|base imponible|base|net|netto|nettobetrag|'
          r'(total )?before tax|sin iva|taxable.*',
      r'小\s*[計计村汁討]|税抜|소\s*계|공급가액|과세',
    ),
  ),
  // Already inside the prices.
  (
    _Kind.skip,
    RegExp(
      r'^(?!.*(total|summe)).*(vat|tax|tva|iva|mwst|ust|service|servicio).*'
      r'(incl|inkl|compris|enthalten)|^(?!.*(total|summe)).*'
      r'(incl|inkl|enthalten).*(vat|tax|tva|iva|mwst|ust|service)|'
      '内税|内消費税|うち.*税|税额已含',
    ),
  ),
  (
    _Kind.tax,
    _words(
      r'(?:sales |state |city |local |food |total )?tax(?:es)?(?: ?\d)?|vat|'
          r'tva|iva|igic|mwst\.?|ust|mehrwertsteuer|umsatzsteuer|gst|hst|'
          r'pst|qst|steuer|impuestos?',
      '消費税|外税|税額|税额|增值税|^税|부가세|부가가치세|세금',
    ),
  ),
  (
    _Kind.tip,
    _words(
      r'tip|gratuity|service charge|service fee|svc.*|'
          r'service(?= ?\(?\d|$)|servicio|propina|pourboire|trinkgeld|'
          r'cover charge|coperto|cubierto|couvert',
      'サービス料|席料|お通し|服务费|服務費|小费|茶位费|봉사료',
    ),
  ),
  (
    _Kind.total,
    _words(
      r'(?:grand )?total.*|summe|gesamt.*|zu zahlen|betrag|rechnungsbetrag|'
          r'bruttobetrag|importe|importe total|a pagar|net a payer|a payer|'
          r'montant|amount due|balance( due)?|due|amount',
      r'[合台含]\s*[計计汁討]|[总總総]\s*[計计]|総額|お?会計|应付|实付|实收|'
          r'税込|합\s*계|총\s*액|총\s*금액|결제\s*금액|받을\s*금액',
    ),
  ),
  (
    _Kind.discount,
    _words(
      r'discount|coupon|promo.*|rabatt|remise|reduction|descuento|dto',
      '割引|値引|优惠|[折拆]扣|할인',
    ),
  ),
];

_Kind _kind(String label) {
  final s = _plain(label);
  for (final (kind, words) in _kinds) {
    if (words.hasMatch(s)) return kind;
  }
  return _Kind.other;
}

/// Lowercase, single spaces and no accents.
String _plain(String s) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüß', to = 'aaaaaaceeeeiiiinooooouuuus';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final at = from.indexOf(c);
    b.write(at < 0 ? c : to[at]);
  }
  return b.toString().replaceAll(RegExp(r'[\s:;]+'), ' ').trim();
}

/// Works out which numbers belong together, by trying which ones add up.
_Match _reconcile(
  int items,
  List<int> subtotals,
  List<int> taxes,
  List<int> tips,
  List<int> totals,
) {
  int all(List<int> l) => l.fold(0, (a, b) => a + b);
  final byAmount = totals.toSet().toList()..sort((a, b) => b - a);
  // More than one tip is a list of suggestions, unless it all adds up.
  final tax = [all(taxes), ...taxes, 0], tip = [all(tips), ...tips, 0];
  for (final base in [items, ...subtotals.reversed]) {
    if (base <= 0) continue;
    for (final total in byAmount) {
      // Prices that already add up to the total include the tax.
      for (final x in base == items ? [0, ...tax] : tax) {
        for (final p in tip) {
          if ((base + x + p - total).abs() <= 1) {
            final off = total - base - x - p;
            // A total that's a cent out was rounded in the tax or tip.
            return (
              tax: x > 0 ? x + off : x,
              tip: x == 0 && p > 0 ? p + off : p,
              total: total,
              exact: base == items,
            );
          }
        }
      }
    }
  }
  final base = subtotals.lastOrNull ?? items;
  final plausible = all(taxes) * 3 < base;
  return (
    tax: totals.isEmpty && plausible ? all(taxes) : 0,
    tip: totals.isEmpty && tips.length == 1 ? tips.single : 0,
    exact: false,
    total:
        byAmount.firstOrNull ??
        (subtotals.isEmpty
            ? null
            : subtotals.last +
                  (plausible ? all(taxes) : 0) +
                  (tips.length == 1 ? tips.single : 0)),
  );
}

String _itemName(String s) {
  var name = s
      .replaceAll(RegExp(r'(?<!\d)\d{6,}(?!\d)'), '') // Product codes.
      .replaceAll(
        RegExp(
          // Not "0,75", which is more likely the size of a bottle, unless a
          // currency follows.
          r'(?:\d+(?=[.,]\d{2}\s?'
          '$_sign'
          r')|(?:@|[xX×]|(?<![\p{L}])[aà])\s*(?:'
          '$_sign'
          r')?\s*\d+|'
          '$_sign'
          r'\s*\d+|(?<!\d)[1-9]\d*)[.,]\d{2}(?!\d)',
          unicode: true,
        ),
        '',
      )
      .replaceAll(RegExp(r'(?:[.·…_-]\s?){3,}'), ' ')
      .replaceAll(RegExp(r'(?<=\d)\|'), 'l') // "0,5|".
      .replaceAll(
        RegExp(
          '$_sign'
          r'\s*$',
        ),
        '',
      )
      .replaceAll(RegExp(r'^[\s.,:*|\-]+|[\s.,:*|@\-]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  if (!_letters.hasMatch(name.replaceAll(RegExp(r'\b[xX]\b'), ''))) return '';
  if (name.length > 60) name = name.substring(0, 60).trim();
  return _calm(_letterI(_zeros(name)));
}

/// "lced Tea" and "lPA" start with a small L where they mean a capital i.
String _letterI(String s) => s.replaceAll(
  RegExp(
    r"(?<![\p{L}\d'’])l(?=\p{Lu}|[bcdfghjkmnpqrstvwxz]\p{Ll}{2})",
    unicode: true,
  ),
  'I',
);

/// "AVOCAD0" and "0AT MILK" have letters where they say zero.
String _zeros(String s) => s.replaceAllMapped(
  RegExp(r'(?<=\p{L}{2})0(?!\d)|(?<!\d)0(?=\p{Lu}{2})', unicode: true),
  (m) =>
      m.start > 0 && s[m.start - 1] != s[m.start - 1].toUpperCase() ? 'o' : 'O',
);

/// "BLUE DOOR DINER" is easier to read as "Blue Door Diner".
String _calm(String s) {
  // "CROISSANT x4" and "BANANAS 0.8kg" are in capitals too.
  final words = s.replaceAll(
    RegExp(r'\bx(?=\s?\d)|\d\s?(?:kg|g|ml|cl|l|oz|lbs?)\b'),
    '',
  );
  if (words != words.toUpperCase() || words == words.toLowerCase()) return s;
  return s.replaceAllMapped(
    RegExp(r"\p{L}[\p{L}'’]+", unicode: true),
    (m) => m[0]![0] + m[0]!.substring(1).toLowerCase(),
  );
}

/// The first line that reads like a name.
String _title(List<String> header) {
  for (final line in header.take(6)) {
    final letters = _letters.allMatches(line).length;
    final digits = RegExp(r'\d').allMatches(line).length;
    if (letters < 2 || digits > letters / 2) continue;
    if (RegExp('receipt|invoice|welcome|領収|レシート|영수증|收据')
        .hasMatch(_plain(line))) {
      continue;
    }
    final name = _calm(
      _zeros(line.replaceAll(RegExp(r'^[^\p{L}\d]+', unicode: true), '')),
    );
    return name.length > 60 ? name.substring(0, 60).trim() : name;
  }
  return '';
}

String? _currency(String text, String usual) {
  for (final (code, sign) in [
    ('EUR', r'€|\bEUR\b'),
    ('GBP', r'£|\bGBP\b'),
    ('KRW', r'₩|\bKRW\b|\d\s*원|[\uAC00-\uD7A3]{2}'),
    ('CAD', r'CA\$|\bCAD\b'),
    ('AUD', r'A\$|\bAUD\b'),
    ('MXN', r'\bMXN\b'),
    ('CHF', r'\bCHF\b'),
    ('CNY', r'\bCNY\b|\bRMB\b|\d\s*元'),
    ('JPY', r'\bJPY\b|\d\s*円|[\u3041-\u30FA]{2}'),
    ('CNY', r'¥|[\u4E00-\u9FFF]{2}'),
    ('USD', r'\bUSD\b|US\$'),
  ]) {
    if (RegExp(sign).hasMatch(text)) return code;
  }
  if (!text.contains(r'$')) return null;
  return _dollars.contains(usual) ? usual : 'USD';
}

const _dollars = {
  'USD', 'CAD', 'AUD', 'NZD', 'SGD', 'HKD', 'TWD', 'MXN', 'ARS', 'CLP', //
  'COP', 'JMD', 'TTD', 'BSD', 'BBD', 'BZD', 'FJD', 'XCD', 'BND', 'GYD',
};

/// The shortest percent that gives exactly [part] of [whole], both in cents,
/// so 6.32 on 71.25 reads as 8.87 and not 8.870175438596491.
double percentFor(int part, int whole) {
  if (part <= 0 || whole <= 0) return 0;
  final exact = part * 100 / whole;
  for (var decimals = 0; decimals < 10; decimals++) {
    final p = double.parse(exact.toStringAsFixed(decimals));
    if ((whole * p / 100).round() == part) return p;
  }
  return exact;
}

/// What each of [people] had, in whole cents that add up to exactly the items.
/// [who] has the people that shared each item, or nobody when it was for
/// everyone. Discounts for everyone come off in proportion.
List<double> receiptShares(
  List<double> amounts,
  List<Set<int>> who,
  int people,
  double scale,
) {
  final had = List.filled(people, 0.0);
  var discount = 0.0;
  for (final (i, amount) in amounts.indexed) {
    final cents = (amount * scale).roundToDouble();
    final by = who[i].where((p) => p < people).toSet();
    if (by.isEmpty && cents < 0) {
      discount += cents;
      continue;
    }
    final all = by.isEmpty ? {for (var p = 0; p < people; p++) p} : by;
    for (final p in all) {
      had[p] += cents / all.length;
    }
  }
  final sum = had.fold(0.0, (a, b) => a + b);
  if (sum > 0) {
    for (var p = 0; p < people; p++) {
      had[p] += discount * had[p] / sum;
    }
  }
  // Leftover cents go to whoever was rounded down the most.
  final whole = [for (final h in had) (h + 1e-6).floor()];
  final left = (sum + discount).round() - whole.fold(0, (a, b) => a + b);
  int lost(int p) => ((had[p] - whole[p]) * 1e6).round();
  final order = List.generate(people, (p) => p)
    ..sort((a, b) => lost(a) != lost(b) ? lost(b) - lost(a) : a - b);
  for (var i = 0; i < left; i++) {
    whole[order[i % people]]++;
  }
  return [for (final c in whole) c / scale];
}
