import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../logic/cantonese.dart';
import '../logic/dishes.dart';
import '../logic/language.dart';

/// What does the translating, so tests can stand in for it. Only asked about
/// languages that are a [Language.pack].
abstract interface class TranslationEngine {
  Future<bool> has(Language language);
  Future<void> download(Language language);
  Future<void> delete(Language language);
  Future<String> translate(String text, Language from, Language to);
}

/// Google's translator, running on the phone. Each language is a download of
/// 35 to 48 MB, and after that it works offline.
class GoogleEngine implements TranslationEngine {
  final _models = OnDeviceTranslatorModelManager();
  OnDeviceTranslator? _translator;

  static TranslateLanguage _google(Language l) =>
      BCP47Code.fromRawValue(l.code)!;

  @override
  Future<bool> has(Language language) =>
      _models.isModelDownloaded(language.code);

  @override
  Future<void> download(Language language) async {
    // The button says how big it is, so mobile data is the user's choice.
    if (!await _models.downloadModel(language.code, isWifiRequired: false)) {
      throw StateError('${language.label} was not downloaded');
    }
  }

  @override
  Future<void> delete(Language language) => _models.deleteModel(language.code);

  @override
  Future<String> translate(String text, Language from, Language to) {
    var t = _translator;
    if (t == null ||
        t.sourceLanguage != _google(from) ||
        t.targetLanguage != _google(to)) {
      t?.close();
      t = _translator = OnDeviceTranslator(
        sourceLanguage: _google(from),
        targetLanguage: _google(to),
      );
    }
    return t.translateText(text);
  }
}

/// Whether a language is on the phone.
enum Pack { checking, missing, downloading, failed, ready }

Future<String> _read(String name) async => utf8.decode(
  Uint8List.sublistView(await rootBundle.load('assets/chinese/$name.txt')),
);

Future<Cantonese> _loadCantonese() async => Cantonese(
  await _read('characters'),
  await _read('cantonese'),
  await _read('ordinary'),
);

/// Keeps track of the languages on the phone, and translates between them.
class Translator extends ChangeNotifier {
  Translator(this._engine);
  final TranslationEngine _engine;

  final _packs = <Language, Pack>{};
  Pack pack(Language l) => _packs[l.pack] ?? Pack.checking;

  /// Only loaded for Chinese.
  late final Future<Cantonese> _cantonese = _loadCantonese();
  late final Future<Dishes> _dishes = _read('dishes').then(Dishes.new);

  void _set(Language l, Pack p) {
    if (_packs[l] == p) return;
    _packs[l] = p;
    notifyListeners();
  }

  /// What still has to be downloaded for this pair. Google goes through
  /// English to get from one language to another.
  List<Language> needed(Language from, Language to) => [
    if (usesGoogle(from, to))
      for (final l in {from.pack, to.pack, Language.english})
        if (pack(l) != Pack.ready) l,
  ];

  /// Mandarin and Cantonese go straight from one to the other.
  bool usesGoogle(Language from, Language to) => from.pack != to.pack;

  /// Looks at what's on the phone. Downloads in progress carry on.
  Future<void> check() => Future.wait([
    for (final l in Language.packs)
      if (pack(l) != Pack.downloading) _check(l),
  ]);

  Future<void> _check(Language l) async {
    var has = false;
    try {
      has = await _engine.has(l);
    } catch (e) {
      debugPrint('Could not check ${l.label}: $e');
    }
    if (pack(l) == Pack.downloading) return; // Started in the meantime.
    if (has || pack(l) != Pack.failed) _set(l, has ? Pack.ready : Pack.missing);
  }

  Future<void> download(Language l) async {
    if (pack(l) == Pack.downloading) return;
    _set(l, Pack.downloading);
    try {
      await _engine.download(l);
      _set(l, Pack.ready);
    } catch (e) {
      debugPrint('Could not download ${l.label}: $e');
      _set(l, Pack.failed);
    }
  }

  Future<void> delete(Language l) async {
    try {
      await _engine.delete(l);
    } catch (e) {
      debugPrint('Could not delete ${l.label}: $e');
    }
    await _check(l);
  }

  /// Line by line, so that line breaks stay where they were.
  Future<String> translate(String text, Language from, Language to) async {
    final lines = [
      for (final line in text.trim().split('\n'))
        line.trim().isEmpty
            ? Future.value('')
            : _translateLine(line.trim(), from, to),
    ];
    return (await Future.wait(lines)).join('\n');
  }

  Future<String> _translateLine(String line, Language from, Language to) async {
    var names = const <String>[];
    if (from.pack == Language.mandarin) {
      final cantonese = await _cantonese;
      if (usesGoogle(from, to)) {
        final dish = (await _dishes).read(cantonese.toSimplified(line));
        if (dish != null) {
          return to == Language.english
              ? dish
              : _engine.translate(dish, Language.english, to);
        }
      }
      line = from == Language.cantonese
          ? cantonese.toMandarin(line)
          : cantonese.toSimplified(line);
      if (usesGoogle(from, to)) {
        (line, names) = (await _dishes).forGoogle(line);
      }
    }
    if (usesGoogle(from, to)) {
      line = await _engine.translate(line, from.pack, to.pack);
      if (to == Language.english) line = Dishes.tidy(line, names);
    }
    return to == Language.cantonese
        ? (await _cantonese).toCantonese(line)
        : line;
  }
}
