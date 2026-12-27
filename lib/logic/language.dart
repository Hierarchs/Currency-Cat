import 'dart:ui';

/// Kinds of writing the photo reader can be asked for. Each also reads Latin.
enum Script { latin, chinese, japanese, korean }

/// The languages the translator knows, in the order they're listed.
enum Language {
  english('en', 'English', 'English', 0),
  spanish('es', 'Spanish', 'Español', 36),
  mandarin('zh', 'Mandarin', '普通话', 35),
  cantonese('yue', 'Cantonese', '廣東話', 35),
  french('fr', 'French', 'Français', 36),
  german('de', 'German', 'Deutsch', 36),
  korean('ko', 'Korean', '한국어', 41),
  japanese('ja', 'Japanese', '日本語', 48);

  const Language(this.code, this.label, this.native, this.megabytes);
  final String code, label;

  /// Its own name for itself.
  final String native;

  /// Size of the download, as of December 2026. English comes with the app.
  final int megabytes;

  /// The language to download for this one. Google only has Mandarin, and the
  /// app gets from there to Cantonese by itself.
  Language get pack => this == cantonese ? mandarin : this;

  /// Every download.
  static final packs = [
    for (final l in values)
      if (l.pack == l) l,
  ];

  /// What to call the download.
  String get packLabel => pack == mandarin ? 'Chinese' : label;

  /// Chinese and Japanese share characters that are drawn differently, so text
  /// needs to say which one it is. Google translates to simplified characters,
  /// and Cantonese is written in traditional ones.
  Locale get locale => switch (this) {
    mandarin => const Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hans',
    ),
    cantonese => const Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hant',
      countryCode: 'HK',
    ),
    _ => Locale(code),
  };

  Script get script => switch (this) {
    mandarin || cantonese => Script.chinese,
    japanese => Script.japanese,
    korean => Script.korean,
    _ => Script.latin,
  };

  static Language fromCode(String code) =>
      values.firstWhere((l) => l.code == code, orElse: () => english);
}
