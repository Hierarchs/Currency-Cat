import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/translator.dart';
import '../logic/language.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/tool.dart';

/// Translates as you type, on the phone itself.
class TranslateScreen extends StatefulWidget {
  const TranslateScreen({super.key});
  @override
  State<TranslateScreen> createState() => _TranslateScreenState();
}

class _TranslateScreenState extends State<TranslateScreen> {
  final _text = TextEditingController();
  late final AppState _app = AppScope.read(context);
  late final Translator _translator = _app.translator;
  late final AppLifecycleListener _lifecycle;
  Timer? _pause;
  String _result = '';
  bool _failed = false;

  /// Goes up with every request, so late answers to old ones are ignored.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _translator
      ..addListener(_packsChanged)
      ..check();
    // A download may have finished while the app was in the background.
    _lifecycle = AppLifecycleListener(onResume: _translator.check);
  }

  @override
  void dispose() {
    _translator.removeListener(_packsChanged);
    _lifecycle.dispose();
    _pause?.cancel();
    _text.dispose();
    super.dispose();
  }

  Language get _from => Language.fromCode(_app.choice('translate_from', 'en'));
  Language get _to => Language.fromCode(_app.choice('translate_to', 'es'));

  /// What has to be on the phone before this pair can be translated. Google
  /// goes through English to get from one language to another.
  List<Language> get _needed => [
    for (final l in {_from, _to, Language.english})
      if (_translator.pack(l) != Pack.ready) l,
  ];

  void _packsChanged() {
    setState(() {});
    if (_result.isEmpty && !_failed) _translate();
  }

  void _typed(String _) {
    setState(() {}); // For the clear button.
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 250), _translate);
  }

  Future<void> _translate() async {
    _pause?.cancel();
    final request = ++_request;
    var result = '', failed = false;
    if (_text.text.trim().isNotEmpty && _needed.isEmpty) {
      try {
        result = await _translator.translate(_text.text, _from, _to);
      } catch (e) {
        debugPrint('Could not translate: $e');
        failed = true;
      }
    }
    if (!mounted || request != _request) return;
    setState(() {
      _result = result;
      _failed = failed;
    });
  }

  void _choose(Language from, Language to) {
    _app
      ..choose('translate_from', from.code)
      ..choose('translate_to', to.code);
    _translate();
  }

  void _swap() {
    final before = _text.text;
    if (_result.isNotEmpty) {
      _text.text = _result;
      setState(() => _result = before); // Until the new answer is in.
    }
    _choose(_to, _from);
  }

  Future<void> _pick(Language current, void Function(Language) onPick) async {
    final l = await pickFromList(context, 'Language', [
      for (final l in Language.values) (l, l.label),
    ], current);
    if (l != null && l != current) onPick(l);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _result));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Copied')));
  }

  /// Large for a few words, smaller for a paragraph.
  TextStyle _style(String text, Language l) => TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: text.length < 60 ? 28 : 21,
    height: 1.3,
    letterSpacing: -.4,
    locale: l.locale,
  );

  @override
  Widget build(BuildContext context) {
    AppScope.of(context); // Rebuilds when the choice of languages changes.
    final from = _from, to = _to, needed = _needed;
    final empty = _text.text.isEmpty;
    return PageBody(
      title: 'Translate',
      tool: Tool.translate,
      beside: Text(
        needed.isEmpty ? 'Works offline' : 'Needs a download',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
      children: [
        SwapCards(
          onSwap: _swap,
          from: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _text,
                onChanged: _typed,
                style: _style(_text.text, from),
                minLines: 1,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                hintLocales: [from.locale],
                decoration: const InputDecoration(
                  hintText: 'Type something',
                  // Google asks for these words on whatever starts it off.
                  labelText: 'Translate with Google',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.only(top: 4),
                ),
              ),
              Row(
                children: [
                  Flexible(
                    child: PickButton(
                      label: from.label,
                      onTap: () => _pick(
                        from,
                        (l) => l == to ? _swap() : _choose(l, to),
                      ),
                    ),
                  ),
                  if (!empty) ...[
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: RoundButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _text.clear();
                          _translate();
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          to: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSize(
                duration: quick,
                curve: easeOut,
                alignment: Alignment.topLeft,
                child: needed.isEmpty
                    ? _answer(to)
                    : _GetLanguages(_translator, needed),
              ),
              PickButton(
                label: to.label,
                onTap: () =>
                    _pick(to, (l) => l == from ? _swap() : _choose(from, l)),
              ),
            ],
          ),
          actions: [
            if (needed.isEmpty)
              RoundButton(
                tooltip: 'Copy',
                icon: const Icon(Icons.copy_rounded),
                onPressed: _result.isEmpty ? null : _copy,
              ),
          ],
        ),
        const SectionTitle('Languages'),
        RowsCard([
          for (final l in Language.values) _LanguageRow(_translator, l),
        ]),
        const Hint(
          'Your words are translated on your phone and never leave it. Google '
          'does get technical details, such as your phone model and how long a '
          'translation took. Short, simple sentences work best.',
        ),
      ],
    );
  }

  Widget _answer(Language to) => Builder(
    // For the colors of the charcoal card this sits on.
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: _result.isEmpty
              ? Text(
                  _failed ? "Couldn't translate that" : 'Translation',
                  style: _style('', to).copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              : Text(_result, style: _style(_result, to)),
        ),
        const SizedBox(height: 10),
        // Google's own artwork, required beside its translations.
        Image.asset(
          'assets/google/translate.png',
          height: 16,
          semanticLabel: 'Powered by Google Translate',
        ),
        const SizedBox(height: 8),
      ],
    ),
  );
}

String _names(List<Language> l) => switch (l) {
  [final one] => one.label,
  [final a, final b] => '${a.label} and ${b.label}',
  _ =>
    '${l.take(l.length - 1).map((l) => l.label).join(', ')} and '
        '${l.last.label}',
};

/// Stands in for the answer until the languages it needs are on the phone.
class _GetLanguages extends StatelessWidget {
  const _GetLanguages(this.translator, this.languages);
  final Translator translator;
  final List<Language> languages;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    List<Language> which(Pack p) =>
        languages.where((l) => translator.pack(l) == p).toList();
    if (which(Pack.checking).isNotEmpty) {
      return const SizedBox(height: 72, width: double.infinity);
    }
    final failed = which(Pack.failed);
    final toGet = [...failed, ...which(Pack.missing)];
    final busy = toGet.isEmpty;
    final total = languages.fold(0, (sum, l) => sum + l.megabytes);
    final size = 'about $total MB';
    final (title, detail) = switch (languages) {
      _ when busy => (
        'Downloading ${_names(languages)}',
        "It's $size. If you're offline, it waits until you're connected.",
      ),
      _ when failed.isNotEmpty => (
        "Couldn't download ${_names(failed)}",
        'Check your internet connection, then try again.',
      ),
      _ => (
        'Download ${_names(languages)}',
        "It's $size, once. After that you can translate offline.",
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: cardTitleStyle),
        const SizedBox(height: 4),
        Text(detail, style: TextStyle(height: 1.4, color: cs.onSurfaceVariant)),
        const SizedBox(height: 14),
        if (busy)
          const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(4)),
            child: LinearProgressIndicator(minHeight: 6, color: peach),
          )
        else
          FilledButton.icon(
            onPressed: () => toGet.forEach(translator.download),
            icon: const Icon(Icons.download_rounded),
            label: Text(failed.isEmpty ? 'Download' : 'Try again'),
          ),
        const SizedBox(height: 10),
      ],
    );
  }
}

/// One language, with a button to download or delete it.
class _LanguageRow extends StatelessWidget {
  const _LanguageRow(this.translator, this.language);
  final Translator translator;
  final Language language;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = language, pack = translator.pack(l);
    // English comes with Google's translator.
    final builtIn = l == Language.english && pack == Pack.ready;
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 10, 0),
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: l.label),
            if (l.native != l.label)
              TextSpan(
                text: '  ${l.native}',
                style: TextStyle(
                  locale: l.locale,
                  fontWeight: FontWeight.w400,
                  color: cs.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
      subtitle: Text(switch (pack) {
        Pack.checking => '',
        Pack.missing => 'About ${l.megabytes} MB',
        Pack.downloading => 'Downloading',
        Pack.failed => "Couldn't download",
        Pack.ready => builtIn ? 'Built in' : 'Ready offline',
      }, style: TextStyle(color: cs.onSurfaceVariant)),
      trailing: switch (pack) {
        Pack.checking => null,
        Pack.downloading => const SizedBox.square(
          dimension: 48,
          child: Padding(
            padding: EdgeInsets.all(14),
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
        Pack.ready when builtIn => null,
        Pack.ready => IconButton(
          tooltip: 'Delete ${l.label}',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: () => _delete(context),
        ),
        Pack.missing || Pack.failed => IconButton(
          tooltip: 'Download ${l.label}',
          icon: const Icon(Icons.download_rounded),
          onPressed: () => translator.download(l),
        ),
      },
    );
  }

  Future<void> _delete(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${language.label}?'),
        content: const Text(
          'This frees up space. You need the internet to download it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure ?? false) await translator.delete(language);
  }
}
