/// Turns Cantonese into Mandarin and back, a few characters at a time.
/// Google's translator on the phone only knows Mandarin.
///
/// Not a translation in its own right: it swaps words and characters, and
/// leaves the order as it is, which the two mostly share in writing.
class Cantonese {
  Cantonese._(
    this._simplified,
    this._traditional,
    this._toMandarin,
    this._toCantonese,
  );

  /// Reads characters.txt, cantonese.txt and ordinary.txt in assets/chinese.
  factory Cantonese(String characters, String words, [String ordinary = '']) {
    final simplified = _Swaps(), traditional = _Swaps();
    for (final line in characters.split('\n')) {
      if (line.startsWith('s ')) simplified.addAll(line.substring(2));
      if (line.startsWith('t ')) traditional.addAll(line.substring(2));
    }
    final toMandarin = _Swaps(), toCantonese = _Swaps();
    var list = toMandarin;
    for (final line in words.split('\n')) {
      if (line.startsWith('#')) continue;
      if (line.startsWith('[')) {
        list = line.startsWith('[Cantonese') ? toMandarin : toCantonese;
      } else {
        list.addAll(line);
      }
    }
    // Left alone, unless they're in the lists after all.
    for (final line in ordinary.split('\n')) {
      final list = line.startsWith('m ') ? toMandarin : toCantonese;
      for (final word in line.split(' ').skip(1)) {
        final same = list == toMandarin ? word : traditional.apply(word);
        if (!list.has(word)) list.add(word, same);
      }
    }
    return Cantonese._(
      simplified,
      traditional,
      // Matched after going to simplified characters, so that Cantonese typed
      // in either kind works.
      toMandarin.withKeys(simplified.apply),
      toCantonese,
    );
  }

  final _Swaps _simplified, _traditional, _toMandarin, _toCantonese;

  /// Only the characters, for Chinese from Hong Kong or Taiwan.
  String toSimplified(String text) => _simplified.apply(text);

  String toMandarin(String text) {
    for (final (pattern, change) in _grammar) {
      text = text.replaceAllMapped(pattern, change);
    }
    return _toMandarin.apply(_simplified.apply(text));
  }

  /// What takes more than swapping words. Run on the Cantonese, before the
  /// words are swapped, and matched in both kinds of characters.
  static final _grammar = <(RegExp, String Function(Match))>[
    // After a number 點 is the time, as in 三點去. By itself 點去 is how to go.
    (RegExp('(?<=[0-9０-９一二兩两三四五六七八九十])[點点](?![鐘钟])'), (_) => '點鐘'),
    // Google turns 麻煩, the usual word for 唔該, into trouble.
    (RegExp('唔[該该](?=(?!借|[晒哂曬嗮]|[你您])$_han)'), (_) => '請'),
    // By itself it is thanks, or a way to start talking to someone.
    (RegExp('唔[該该](?=[！!。.]|\$)'), (_) => '多謝'),
    (RegExp('唔[該该](?=[，,])'), (_) => '你好'),
    // Its 可不可以 comes out as can you not.
    (RegExp('可唔可以([^$_stops]*?)[呀啊]?(?=[？?])'), (m) => '可以${m[1]}嗎'),
    // Both are tables, and 台 is also a stage or a station.
    (RegExp('檯'), (_) => '枱'),
    // 個老師 on its own means that teacher, and 啲人 those people.
    (
      RegExp(
        '(^|(?<![0-9])[$_stops])([個个隻啲]|件(?=事))(?![個个隻啲別别體体性股子數数]|人[資资物財财護护情信用意觀观])',
      ),
      (m) => '${m[1]}嗰${m[2]}',
    ),
    // 你個花樽 is your vase.
    (
      RegExp(
        '([我你佢哋])(?:[個个](?!人|個|个)|[隻啲架條条張张件]|本(?![來来身人地能])'
        '|部(?![分門门])|[間间](?![中接])|份)(?=$_han)',
      ),
      (m) => '${m[1]}嘅',
    ),
    // 高過我 is taller than me.
    (
      RegExp('([大細细高矮快慢叻靚靓平貴贵重輕轻長长短老好多少])[過过]([我你佢]哋?)'),
      (m) => '比${m[2]}${m[1]}',
    ),
    // 俾杯水我 is give me a glass of water.
    (
      RegExp(
        '[俾畀]([一兩两三]?[杯個个張张支枝碗份啲本件隻條条罐樽包對对]$_han{1,5}?)'
        '([我你佢]哋?)(?=[$_stops呀啦吖]|\$)',
      ),
      (m) => '俾${m[2]}${m[1]}',
    ),
    // 俾我走 is let me go.
    (
      RegExp('(?<![交賣卖送寄借還还])[俾畀]([我你佢]哋?)(?=[走去入出瞓試试知睇休過过同])'),
      (m) => '讓${m[1]}',
    ),
    // 但係個細路 is but that child.
    (
      RegExp('(但係|但系|不過|不过|因為|因为|所以|睇完|食完|搞到)([個个隻套])(?=$_han)'),
      (m) => '${m[1]}嗰${m[2]}',
    ),
    // 好似美國人咁流利 is as fluent as an American.
    (RegExp('好似([^$_stops]{1,8}?)咁'), (m) => '像${m[1]}一樣'),
    // 喺學校度 and 喺學校到 are both at school.
    (
      RegExp('喺([^$_stops喺嗰呢邊边點点月號号年]{2,6})[度到](?=$_han)(?![達达底期])'),
      (m) => '喺${m[1]}',
    ),
    // 未食 is haven't eaten yet, but 未必 is not necessarily.
    (RegExp('(?<![從从尚並并])未(?=[食飲饮到返嚟買买睇開开做講讲試试聽听搵收起瞓識识去夠够])'), (_) => '仲未'),
    // 我點做 is how do I do it, but 我點菜 is I'm ordering.
    (RegExp('([我你佢]哋?)[點点](?=$_han)(?![菜餐頭头鐘钟咗解樣样名呀啊吖呢])'), (m) => '${m[1]}怎麼'),
    // 食咗飯未 asks whether you have eaten yet.
    (RegExp('(?<![尚並并從从])未[呀啊]?(?=[？?]|\$)'), (_) => '了吗'),
    (RegExp('做[乜咩][嘢野]?(?=[$_stops]|\$)'), (_) => '做什么'),
    // 做咩唔出聲 is why don't you say anything.
    (RegExp('做[乜咩](?=[唔冇無咁要會会仲成])'), (_) => '点解'),
    // In Hong Kong 敏感 is allergic.
    (RegExp('([對对][^$_stops]{1,8})敏感'), (m) => '${m[1]}過敏'),
    // 你認真㗎？ needs a word for the question, but not beside one like 乜.
    (
      RegExp('([^$_stops]*?)(?:(?<=係[^唔咪].*|係.係.+|係咪.+)嚟)?[㗎噶](?=[？?])'),
      (m) => RegExp('[乜咩邊边點点幾几]|有冇|係咪|系咪|(.)唔\\1').hasMatch(m[1]!)
          ? m[1]!
          : '${m[1]}的吗',
    ),
    (RegExp('嚟?(?:[㗎噶]|(?<=[係系嚟嘅好靚靓平貴贵得去食])架)(?=[$_stops喎]|\$)'), (_) => ''),
    // Typed without the Cantonese characters.
    (RegExp('([呢嗰有])[Dd](?![A-Za-z])'), (m) => '${m[1]}啲'),
    (RegExp('([我你佢哋唔真都])系'), (m) => '${m[1]}係'),
    (RegExp('(?<=$_han)既(?![然是有要能不])'), (_) => '嘅'),
  ];

  static const _han = '[\u3400-\u9fff]';
  static const _stops = r'\s，。！？；、：「」（）,.!?;:()';

  /// From simplified Mandarin into Cantonese as it's written in Hong Kong.
  String toCantonese(String text) => _toCantonese.apply(
    // At the end, 了 is 咗 for what someone did, and 喇 for how things are now.
    text.replaceAllMapped(_isNow, (m) => '${m[1]}喇'),
    otherwise: _traditional,
  );

  static final _isNow = RegExp(
    '((?:[太快要已不]|了)[^$_stops了]{1,8}'
    '|[岁點点年月天累饿饱贵大小多晚够冷热雨雪忙老胖瘦高])了(?=[$_stops]|\$)',
  );
}

/// Whether Chinese [text] has words or characters that only Cantonese uses,
/// or that are only said that way in Hong Kong, as on a café menu. Traditional
/// characters alone don't say, because Mandarin is written in them in Taiwan.
bool looksCantonese(String text) => _cantonese.hasMatch(text);

final _cantonese = RegExp(
  '[嘅唔喺咗冇哋佢啲嗰乜嘢噉㗎瞓攞諗喎嘥冚搵揸畀嚟嘥啱餸㩒撳曱𨋢]'
  '|咁|呢[個啲度間]|邊[個度]|而家|尋日|琴日|聽日|係[咪唔]|[我你都]係|鍾意|多謝晒|埋單'
  '|隔籬|[乾濕炒]牛河|雲吞|凍檸|檸[茶樂水]|多士|鴛鴦|走冰|走青|例湯|絲襪|茶餐廳|冰室|沙律'
  '|巴士|的士(?![兵官氣气大])|港鐵|八達通|車厘子|士多啤梨|豬扒|牛扒|雞翼|雞髀|公仔麵|老細|屋企|細路',
);

/// Whether Chinese [text] is in the simplified characters of mainland China,
/// which Cantonese is hardly ever written in. Only has common ones that aren't
/// also used as traditional characters.
bool looksSimplified(String text) => _simplified.hasMatch(text);

final _simplified = RegExp(
  '[这们说请国对时为来个过还没进边让谢车东门问间关开钱块从两书见觉话语谁'
  '读认识务单价营业饭馆饮鸡鸭鱼猪条红绿蓝银铁电视机场员学习欢楼层厅厕卫吗]',
);

/// Pairs of text to swap. The longest match goes first.
class _Swaps {
  final _pairs = <String, String>{};
  int _longest = 1;

  void add(String from, String to) {
    _pairs[from] = to;
    if (from.length > _longest) _longest = from.length;
  }

  bool has(String from) => _pairs.containsKey(from);

  void addAll(String line) {
    for (final pair in line.trim().split(' ')) {
      final i = pair.indexOf('=');
      if (i > 0) add(pair.substring(0, i), pair.substring(i + 1));
    }
  }

  _Swaps withKeys(String Function(String) change) {
    final changed = _Swaps();
    _pairs.forEach((from, to) => changed.add(change(from), to));
    return changed;
  }

  (int, String)? _match(String text, int at) {
    for (var n = _longest; n > 0; n--) {
      if (at + n > text.length) continue;
      final to = _pairs[text.substring(at, at + n)];
      if (to != null) return (n, to);
    }
    return null;
  }

  /// [otherwise] is used where it has a longer match.
  String apply(String text, {_Swaps? otherwise}) {
    final out = StringBuffer();
    for (var i = 0; i < text.length;) {
      var match = _match(text, i);
      final other = otherwise?._match(text, i);
      if (other != null && other.$1 > (match?.$1 ?? 0)) match = other;
      out.write(match?.$2 ?? text[i]);
      i += match?.$1 ?? 1;
    }
    return out.toString();
  }
}
