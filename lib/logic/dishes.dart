/// Reads Chinese menus. Google's small model takes 叉烧饭 (barbecue pork rice)
/// for a forklift, so the app knows the dishes itself: the ones on a list, and
/// the many that menus put together from a way of cooking, what's in it, and
/// what it comes with, as in 番茄 牛腩 饭.
///
/// The words are in assets/chinese/dishes.txt.
class Dishes {
  factory Dishes(String list) {
    final sections = <String, Map<String, String>>{};
    var section = <String, String>{};
    for (final line in list.split('\n')) {
      if (line.startsWith('[')) {
        section = sections[line.substring(1, line.length - 1)] = {};
      } else if (line.isNotEmpty && !line.startsWith('#')) {
        final at = line.indexOf('=');
        for (final name in line.substring(0, at).split(' ')) {
          section[name] = line.substring(at + 1);
        }
      }
    }
    return Dishes._(sections);
  }

  Dishes._(this._sections);
  final Map<String, Map<String, String>> _sections;

  Map<String, String> _words(String section) => _sections[section]!;
  late final _first = _words('first'), _last = _words('last');
  late final _temperature = _words('temperature'), _drinks = _words('drinks');
  late final _dishes = _words('dishes'), _sizes = _words('sizes');

  static final _number = RegExp(
    r'^(?:[A-Za-z]?\d{1,3}\s*[.、)）．]\s*|[•·*★☆●▪-]\s*)',
  );
  static final _price = RegExp(
    r'[\s.…·:：—_-]*((?:HK|RMB|NT)?[$¥￥]?\s*\d+(?:\.\d{1,2})?)\s*([元圆块蚊])?'
    r'(?:\s*[/每]\s*([份位只斤杯瓶碗例串个]))?$',
  );
  static final _brackets = RegExp(r'\s*[（(【\[]([^（）()【】\[\]]+)[)）】\]]$');
  static final _between = RegExp(r'\s*([/／|]|[、,，]|[+＋&]|\s)\s*');

  /// What a line of a menu says in English, or null when it's anything else.
  /// Takes simplified characters.
  String? read(String line) {
    // Photos often have 又 where the menu has 叉.
    line = line.trim().replaceAll('又烧', '叉烧');
    final number = _number.firstMatch(line)?[0] ?? '';
    line = line.substring(number.length);
    var after = '';
    if (_price.firstMatch(line) case final price? when price.start > 0) {
      line = line.substring(0, price.start);
      after = ' ${price[1]!.trim()}';
      if (price[2] != null) after += price[2] == '蚊' ? ' dollars' : ' yuan';
      if (price[3] != null) after += ' ${_sizes[price[3]] ?? 'each'}';
    }
    if (_brackets.firstMatch(line) case final brackets?) {
      final inside = _several(brackets[1]!, sizes: true);
      if (inside == null) return null;
      line = line.substring(0, brackets.start);
      after = ' (${_lower(inside)})$after';
    }
    final name = _several(line);
    return name == null ? null : '$number$name$after';
  }

  /// Names that aren't likely to be part of something else.
  late final _inside = () {
    final names = [
      for (final name in [..._dishes.keys, ..._drinks.keys])
        if (name.length > 2) name,
    ]..sort((a, b) => b.length - a.length);
    return RegExp(names.join('|'));
  }();

  /// Puts the English names of dishes into a sentence that goes to Google. It
  /// leaves them as they are, where 我不要夫妻肺片 by itself becomes I don't
  /// want to be a husband and wife. Also says which names it used.
  (String, List<String>) forGoogle(String sentence) {
    final names = <String>[];
    final text = sentence.replaceAllMapped(_inside, (m) {
      final dish = _dishes[m[0]] ?? _drinks[m[0]]!;
      final name = _lower(dish.replaceFirst(RegExp(r' \(.*\)$'), ''));
      names.add(name);
      return name;
    });
    if (names.isEmpty) return (sentence, names);
    // 点 is to order here, which Google takes for pointing.
    final order = RegExp('(?:想要|想|要)点(?=[一两二三四五六七八九十几个份碗杯盘碟a-zA-Z])');
    return (text.replaceAll(order, '想要'), names);
  }

  /// Google likes to change the capitals of [names].
  static String tidy(String translated, List<String> names) {
    for (final name in names) {
      translated = translated.replaceAllMapped(
        RegExp(RegExp.escape(name), caseSensitive: false),
        (m) => m.start == 0 ? name[0].toUpperCase() + name.substring(1) : name,
      );
    }
    return translated;
  }

  /// One dish, or a few of them, as in 叉烧拼烧鸭饭 or 米饭/面条. With [sizes]
  /// it can start with one, as in the brackets of 奶茶(冻/热).
  String? _several(String text, {bool sizes = false}) {
    if (text.isEmpty) return null;
    if ((sizes ? _sizes[text] : null) ?? _one(text) case final one?) return one;
    final marks = _between.allMatches(text).toList();
    if (marks.isEmpty) {
      // 炸鸡配薯条 is one dish with another.
      for (final and in ['拼', '配', '跟']) {
        final at = text.indexOf(and, 1);
        if (at < 0 || at == text.length - 1) continue;
        final a = _one(text.substring(0, at));
        final b = _one(text.substring(at + 1));
        if (a != null && b != null) return '$a with ${_lower(b)}';
      }
      return null;
    }
    final out = StringBuffer();
    var start = 0;
    for (final mark in [...marks, null]) {
      final part = text.substring(start, mark?.start);
      final size = sizes || start > 0 ? _sizes[part] : null;
      final name = size ?? _one(part);
      if (name == null) return null;
      out.write(name);
      if (mark == null) break;
      start = mark.end;
      out.write(switch (mark[1]!) {
        '/' || '／' || '|' => ' / ',
        '+' || '＋' || '&' => ' + ',
        _ => ', ',
      });
    }
    return out.toString();
  }

  String? _one(String text) {
    // Single characters could mean anything.
    if (text.length < 2 || text.length > 16) return null;
    final whole = _dishes[text] ?? _drinks[text] ?? _words('headings')[text];
    if (whole != null) return whole;
    for (final (word, name) in _starts(_temperature, text)) {
      final drink = _drinks[word] ?? _built(word, onlyDrinks: true);
      if (drink != null) return '$name ${_lower(drink)}';
    }
    if (_built(text) case final built?) return built;
    for (final (rest, name) in _starts(_first, text)) {
      if (_one(rest) case final dish?) return '$name ${_lower(dish)}';
    }
    // 加蛋 is with an extra egg.
    if (text.startsWith('加')) {
      final rest = text.substring(1);
      final extra = _words('ingredients')[rest] ?? _last[rest] ?? _one(rest);
      if (extra != null) return 'Extra ${_lower(extra)}';
    }
    for (final MapEntry(key: size, value: name) in _sizes.entries) {
      if (size.length < 2 || !text.endsWith(size)) continue;
      final dish = _one(text.substring(0, text.length - size.length));
      if (dish != null) return '$dish ($name)';
    }
    return null;
  }

  /// The words that [text] starts with, longest first, and what's after them.
  static Iterable<(String, String)> _starts(
    Map<String, String> words,
    String text,
  ) sync* {
    for (var n = text.length - 1; n > 0; n--) {
      final name = words[text.substring(0, n)];
      if (name != null) yield (text.substring(n), name);
    }
  }

  static const _drinkable = {
    'tea', 'milk tea', 'coffee', 'juice', 'milkshake', 'smoothie', //
  };

  /// Puts the name of a dish together from its parts.
  String? _built(String text, {bool onlyDrinks = false}) {
    final parts = _parts(text, 0, {});
    if (parts == null) return null;
    final cooked = <String>[], sauces = <String>[];
    // What's in it. Whatever comes before 炒 goes with what comes after it.
    var before = <String>[], main = <String>[];
    String? last;
    for (final (kind, name) in parts) {
      switch (kind) {
        case _Kind.cooked:
          if (!cooked.contains(name)) cooked.add(name);
          before = [...before, ...main];
          main = [];
        case _Kind.sauce:
          sauces.add(name);
        case _Kind.food:
          main.add(name);
        case _Kind.cut:
          if (name.isNotEmpty) main.add('$name ${main.removeLast()}');
        case _Kind.last:
          last = name;
      }
    }
    if (onlyDrinks && !_drinkable.contains(last)) return null;
    if (main.isEmpty) (before, main) = ([], before);
    final words = <String>[...cooked];
    if (last != null) {
      final all = [...before, ...main];
      if (all.isEmpty && cooked.isEmpty && text.length < 2) return null;
      // Barbecue pork rice, but Kung Pao chicken with peanuts, with rice.
      if (all.any((f) => f.contains(RegExp(r' (?:with|in) |\(')))) {
        words.add('${_and(all)}, with $last');
      } else {
        words.addAll([if (all.isNotEmpty) _and(all.map(_single)), last]);
      }
    } else {
      if (main.isEmpty) return null;
      // 青椒肉片 is pork with green pepper.
      if (before.isEmpty && cooked.isEmpty && main.length > 1) {
        before = main.sublist(0, main.length - 1);
        main = [main.last];
      }
      words.add(_and(main));
      if (before.isNotEmpty) words.add('with ${_and(before)}');
    }
    for (final sauce in sauces) {
      words.add(
        words.any((w) => w.startsWith('with ')) && sauce.startsWith('with ')
            ? 'and ${sauce.substring(5)}'
            : sauce,
      );
    }
    final name = words.join(' ');
    return name[0].toUpperCase() + name.substring(1);
  }

  /// Splits all of [text] into words, as few as possible. Null if it can't be
  /// done, which is how other lines are told from dishes.
  List<(_Kind, String)>? _parts(
    String text,
    int at,
    Map<int, List<(_Kind, String)>?> known,
  ) {
    if (at == text.length) return const [];
    if (known.containsKey(at)) return known[at];
    List<(_Kind, String)>? best;
    for (var end = text.length; end > at; end--) {
      final word = text.substring(at, end);
      final kinds = [
        if (end == text.length && _last[word] != null)
          (_Kind.last, _last[word]!),
        if (_words('ingredients')[word] ?? (at == 0 ? _dish(word) : null)
            case final food?)
          (_Kind.food, food),
        if (_words('cooked')[word] case final cooked?) (_Kind.cooked, cooked),
        if (_words('sauces')[word] case final sauce?) (_Kind.sauce, sauce),
        if (_words('cuts')[word] case final cut? when at > 0) (_Kind.cut, cut),
      ];
      if (kinds.isEmpty) continue;
      final rest = _parts(text, end, known);
      if (rest == null || best != null && rest.length + 1 >= best.length) {
        continue;
      }
      for (final kind in kinds) {
        // Only food can be cut.
        if (rest.firstOrNull?.$1 == _Kind.cut && kind.$1 != _Kind.food) {
          continue;
        }
        best = [kind, ...rest];
        break;
      }
    }
    return known[at] = best;
  }

  String? _dish(String word) => switch (_dishes[word]) {
    final name? => _lower(name),
    null => null,
  };

  static String _and(Iterable<String> words) {
    final all = words.toList();
    if (all.length < 2) return all.join();
    return '${all.sublist(0, all.length - 1).join(', ')} and ${all.last}';
  }

  /// Mushroom soup, not mushrooms soup.
  static String _single(String food) {
    if (food.endsWith('ies')) return '${food.substring(0, food.length - 3)}y';
    return food.endsWith('s') && !food.endsWith('greens')
        ? food.substring(0, food.length - 1)
        : food;
  }

  static final _name = RegExp(
    '^(?:Kung|Peking|General|Hainan|Buddha|Sichuan|Chin|Sing|Portug|Hong|Guilin'
    '|Beijing|Shanghai|Taiwan|Thai|Japan|Korea|Viet|America|Hunan|Xinjiang|Chao'
    '|Northeast|Chongqing|Canton|Moutai|Erguotou|Shaoxing|Tsingtao|Snow beer'
    '|Coke|Pepsi|Sprite|7 Up|Fanta|Horlicks|Ovaltine|French|Pu.er'
    '|Longjing|Shoumei|Tieguanyin)',
  );

  static String _lower(String name) =>
      _name.hasMatch(name) ? name : name[0].toLowerCase() + name.substring(1);
}

enum _Kind { cooked, sauce, food, cut, last }
