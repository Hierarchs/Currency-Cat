import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/photos.dart';
import '../data/translator.dart';
import '../logic/cantonese.dart';
import '../logic/language.dart';
import '../logic/mou.dart';
import '../logic/photo_text.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/languages.dart';
import '../widgets/photo.dart';
import '../widgets/tool.dart';

/// Reads the words in a photo and writes the translation over them.
class PhotoTranslateScreen extends StatefulWidget {
  const PhotoTranslateScreen(this.path, {super.key});
  final String path;

  static Future<void> open(BuildContext context, String path) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => PhotoTranslateScreen(path)));

  @override
  State<PhotoTranslateScreen> createState() => _PhotoTranslateScreenState();
}

class _PhotoTranslateScreenState extends State<PhotoTranslateScreen> {
  late final AppState _app = AppScope.read(context);
  late final Translator _translator = _app.translator;
  late Language _from = Language.fromCode(_app.choice('translate_from', 'en'));
  late Language _to = Language.fromCode(_app.choice('translate_to', 'es'));
  late String _path = widget.path;

  ui.Image? _image;

  /// The photo's pixels, for matching the color behind the words.
  ByteData? _pixels;
  List<_Piece>? _pieces;

  /// Null until translated.
  List<String>? _translated;

  bool _failed = false, _original = false;

  /// Goes up with every photo and language change, so late answers to old
  /// questions are ignored.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _translator
      ..addListener(_packsChanged)
      ..check();
    _read(guess: true);
  }

  @override
  void dispose() {
    _translator.removeListener(_packsChanged);
    _image?.dispose();
    super.dispose();
  }

  List<Language> get _needed => _translator.needed(_from, _to);

  void _packsChanged() {
    setState(() {});
    if (_pieces != null && _translated == null) _translate(++_request);
  }

  /// With [guess] the photo decides what language it's in.
  Future<void> _read({required bool guess}) async {
    final request = ++_request;
    setState(() {
      _pieces = _translated = null;
      _failed = false;
    });
    try {
      if (_image == null) {
        final image = await loadPhoto(_path);
        if (!mounted || request != _request) return image.dispose();
        setState(() => _image = image);
        _pixels = await image.toByteData();
      }
      final size = Size(_image!.width + .0, _image!.height + .0);
      var (text, found) = guess
          ? await readAnyLanguage(
              _app.photos,
              _path,
              size,
              // Every reader knows Latin, so the other one covers both.
              likely: _from.script == Script.latin ? _to.script : _from.script,
              from: _from.script,
            )
          : (await _app.photos.read(_path, size, _from.script), _from);
      if (!mounted || request != _request) return;
      if (found == Language.cantonese || guess && found == Language.mandarin) {
        text = fixMou(text, _pixels!, size);
        if (text.lines.any((l) => l.text.contains('冇'))) {
          found = Language.cantonese;
        }
      }
      // Plenty of signs in Hong Kong could be either.
      if (guess &&
          found == Language.mandarin &&
          (_from == Language.cantonese || _to == Language.cantonese) &&
          !text.lines.any((l) => looksSimplified(l.text))) {
        found = Language.cantonese;
      }
      setState(() {
        if (found != null && found != _from) {
          // Into the other language, or the one the phone is in.
          final phone = View.of(context).platformDispatcher.locale.languageCode;
          if (found == _to ||
              found.pack != _from.pack && _to.locale.languageCode != phone) {
            _to = _from;
          }
          _from = found;
        }
        _pieces = [
          for (final p in photoPieces(text))
            _Piece(p, _behind(p, _pixels!, size), roomFor(p, text)),
        ];
      });
      await _translate(request);
    } catch (e) {
      debugPrint('Could not read the photo: $e');
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  Future<void> _translate(int request) async {
    final pieces = _pieces;
    if (pieces == null || pieces.isEmpty || _needed.isNotEmpty) return;
    try {
      final translated = await Future.wait([
        for (final p in pieces) _translator.translate(p.text, _from, _to),
      ]);
      if (!mounted || request != _request) return;
      setState(() => _translated = translated);
    } catch (e) {
      debugPrint('Could not translate: $e');
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  void _choose(Language from, Language to) {
    final again = from != _from;
    setState(() {
      _from = from;
      _to = to;
      _translated = null;
      _failed = false;
    });
    // Another language may need another reader.
    again || _pieces == null ? _read(guess: false) : _translate(++_request);
  }

  Future<void> _another() async {
    final path = await choosePhoto(context, PhotoUse.translate);
    if (path == null || !mounted) return;
    _image?.dispose();
    _image = null;
    _path = path;
    await _read(guess: true);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _translated!.join('\n')));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Copied')));
  }

  @override
  Widget build(BuildContext context) {
    final image = _image, pieces = _pieces, translated = _translated;
    final needed = _needed;
    return SubPage(
      title: 'Photo',
      tool: Tool.translate,
      children: [
        _languages(),
        const SizedBox(height: 10),
        // Above the photo. Below a tall one it would be off the screen, and it
        // would look like nothing was happening.
        if (_failed)
          const Panel(
            child: Text("Couldn't read that photo", style: cardTitleStyle),
          )
        else if (pieces == null)
          const Reading()
        else if (pieces.isEmpty)
          Panel(
            child: Text(
              'No ${_from.label} words found. Try getting closer, with the '
              'words straight and in good light.',
              style: const TextStyle(fontSize: 16, height: 1.4),
            ),
          )
        else if (needed.isNotEmpty)
          Panel(strong: true, child: GetLanguages(_translator, needed))
        else if (translated != null) ...[
          ChoiceRow(
            options: const [(false, 'Translation'), (true, 'Original')],
            selected: _original,
            onChanged: (o) => setState(() => _original = o),
          ),
        ] else
          const Reading(what: 'Translating'),
        const SizedBox(height: 10),
        if (image != null) ...[
          PhotoCard(
            image,
            label: 'Your photo. Opens full screen.',
            overlay: translated == null || _original
                ? null
                : _Overlay(pieces!, translated, _to.locale),
          ),
          const SizedBox(height: 10),
        ],
        if (translated != null) _words(pieces!, translated),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _another,
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('Translate another photo with Google'),
        ),
        const Hint(
          'Photos are read and translated on your phone, and never leave it. '
          'Clear, printed words work best.',
        ),
      ],
    );
  }

  Widget _languages() {
    Future<void> pick(Language now, void Function(Language) then) async {
      final l = await pickLanguage(context, now);
      if (l != null && l != now && mounted) then(l);
    }

    void swap() => _choose(_to, _from);
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
      child: Row(
        children: [
          Expanded(
            child: PickButton(
              shrink: true,
              label: _from.label,
              onTap: () =>
                  pick(_from, (l) => l == _to ? swap() : _choose(l, _to)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: RoundButton(
              tooltip: 'Swap',
              color: peach,
              icon: const Icon(Icons.swap_horiz_rounded, color: onPeach),
              onPressed: swap,
            ),
          ),
          Expanded(
            child: PickButton(
              shrink: true,
              label: _to.label,
              onTap: () =>
                  pick(_to, (l) => l == _from ? swap() : _choose(_from, l)),
            ),
          ),
        ],
      ),
    );
  }

  /// Every translation as text, under the words it came from.
  Widget _words(List<_Piece> pieces, List<String> translated) => Panel(
    strong: true,
    child: Builder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _translator.usesGoogle(_from, _to)
                      ? const GoogleBadge()
                      : null,
                ),
              ),
              RoundButton(
                tooltip: 'Copy',
                icon: const Icon(Icons.copy_rounded),
                onPressed: _copy,
              ),
            ],
          ),
          for (final (i, p) in pieces.indexed) ...[
            const SizedBox(height: 14),
            Text(
              p.text,
              style: TextStyle(
                fontSize: 15,
                height: 1.35,
                locale: _from.locale,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              translated[i],
              style: cardTitleStyle.copyWith(locale: _to.locale),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Words in the photo, the color behind them, and how wide their translation
/// can be.
class _Piece {
  _Piece(this.piece, this.background, this.room);
  final PhotoPiece piece;
  final Color background;
  final double room;
  String get text => piece.text;
}

/// The usual color just around the words, so the translation blends in.
Color _behind(PhotoPiece piece, ByteData pixels, Size size) {
  final red = <int>[], green = <int>[], blue = <int>[];
  final width = size.width.toInt(), height = size.height.toInt();
  for (final l in piece.lines) {
    final [a, b, c, d] = l.corners;
    // Just above and below the line, where there are no letters.
    for (final (from, to, out) in [(a, b, a - d), (d, c, d - a)]) {
      for (var i = 0; i <= 12; i++) {
        final p = Offset.lerp(from, to, i / 12)! + out * .06;
        final x = p.dx.round(), y = p.dy.round();
        if (x < 0 || y < 0 || x >= width || y >= height) continue;
        final at = (y * width + x) * 4;
        red.add(pixels.getUint8(at));
        green.add(pixels.getUint8(at + 1));
        blue.add(pixels.getUint8(at + 2));
      }
    }
  }
  if (red.isEmpty) return Colors.white;
  int middle(List<int> l) => (l..sort())[l.length ~/ 2];
  return Color.fromARGB(255, middle(red), middle(green), middle(blue));
}

/// Draws each translation in place of the words it came from.
class _Overlay extends CustomPainter {
  _Overlay(this.pieces, this.translated, this.locale);
  final List<_Piece> pieces;
  final List<String> translated;
  final Locale locale;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, p) in pieces.indexed) {
      final piece = p.piece;
      final margin = piece.lineHeight * .25;
      final box = piece.box;
      final text = TextPainter(
        textDirection: TextDirection.ltr,
        locale: locale,
      );
      // As large as the original, or as large as fits.
      for (var scale = 1.05; ; scale *= .93) {
        final fontSize = max(1.0, piece.lineHeight * scale);
        text
          ..text = TextSpan(
            text: translated[i],
            style: TextStyle(
              fontFamily: 'DM Sans',
              fontWeight: FontWeight.w600,
              fontSize: fontSize,
              height: 1.1,
              locale: locale,
              color: p.background.computeLuminance() > .3
                  ? const Color(0xFF1B1A18)
                  : Colors.white,
            ),
          )
          ..layout(maxWidth: p.room);
        if (text.height <= box.height + margin || fontSize <= 1) break;
      }
      canvas
        ..save()
        ..rotate(piece.angle)
        ..drawRRect(
          RRect.fromLTRBR(
            box.left - margin * 2, // The first letter is often cut short.
            box.top - margin / 2,
            max(box.right, box.left + text.width) + margin,
            box.bottom + margin / 2,
            Radius.circular(margin),
          ),
          Paint()..color = p.background,
        );
      text.paint(canvas, Offset(box.left, box.center.dy - text.height / 2));
      canvas.restore();
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_Overlay old) =>
      old.pieces != pieces || old.translated != translated;
}
