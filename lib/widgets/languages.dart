import 'package:material_ui/material_ui.dart';

import '../data/translator.dart';
import '../logic/language.dart';
import '../theme.dart';
import 'common.dart';

/// Google's own artwork, required beside its translations. White, so it goes
/// on the charcoal cards.
class GoogleBadge extends StatelessWidget {
  const GoogleBadge({super.key});
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/google/translate.png',
    height: 16,
    semanticLabel: 'Powered by Google Translate',
  );
}

/// Google asks for this, word for word, in apps that show its translations.
class GoogleNotice extends StatelessWidget {
  const GoogleNotice({super.key});
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('About Google Translate'),
          content: const Text(
            'THIS SERVICE MAY CONTAIN TRANSLATIONS POWERED BY GOOGLE. GOOGLE '
            'DISCLAIMS ALL WARRANTIES RELATED TO THE TRANSLATIONS, EXPRESS OR '
            'IMPLIED, INCLUDING ANY WARRANTIES OF ACCURACY, RELIABILITY, AND '
            'ANY IMPLIED WARRANTIES OF MERCHANTABILITY, FITNESS FOR A '
            'PARTICULAR PURPOSE AND NONINFRINGEMENT.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
      child: const Text('About Google Translate'),
    ),
  );
}

Future<Language?> pickLanguage(BuildContext context, Language current) =>
    pickFromList(context, 'Language', [
      for (final l in Language.values) (l, l.label),
    ], current);

String _names(List<Language> l) => switch ([for (final x in l) x.packLabel]) {
  [final one] => one,
  [...final rest, final last] => '${rest.join(', ')} and $last',
  _ => '',
};

/// Stands in for the answer until the languages it needs are on the phone.
class GetLanguages extends StatelessWidget {
  const GetLanguages(this.translator, this.languages, {super.key});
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
