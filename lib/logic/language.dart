import 'dart:ui';

/// Kinds of writing the photo reader can be asked for. Each also reads Latin.
enum Script { latin, chinese, japanese, korean }

/// The languages the translator knows, in the order they're listed.
enum Language {
  english('en', 'English', 'English', 0),
  spanish('es', 'Spanish', 'Español', 36),
  chinese('zh', 'Chinese', '中文', 35),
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

  /// Chinese and Japanese share characters that are drawn differently, so text
  /// needs to say which one it is. Google translates to Simplified Chinese.
  Locale get locale => this == chinese
      ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans')
      : Locale(code);

  Script get script => switch (this) {
    chinese => Script.chinese,
    japanese => Script.japanese,
    korean => Script.korean,
    _ => Script.latin,
  };

  static Language fromCode(String code) =>
      values.firstWhere((l) => l.code == code, orElse: () => english);
}
