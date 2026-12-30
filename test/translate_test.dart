import 'dart:async';

import 'package:conversion_cat/data/app_state.dart';
import 'package:conversion_cat/data/translator.dart';
import 'package:conversion_cat/logic/language.dart';
import 'package:conversion_cat/main.dart';
import 'package:conversion_cat/screens/translate_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:conversion_cat/widgets/menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stands in for Google's translator, which only runs on a phone.
class FakeEngine implements TranslationEngine {
  FakeEngine([Set<Language>? packs]) : packs = {Language.english, ...?packs};
  final Set<Language> packs;
  bool offline = false;

  /// Holds up downloads or translations until completed.
  Completer<void>? downloading;
  final waiting = <String, Completer<void>>{};
  final asked = <String>[];

  @override
  Future<bool> has(Language l) async => packs.contains(l);

  @override
  Future<void> download(Language l) async {
    await downloading?.future;
    if (offline) throw PlatformException(code: 'error');
    packs.add(l);
  }

  @override
  Future<void> delete(Language l) async => packs.remove(l);

  @override
  Future<String> translate(String text, Language from, Language to) async {
    asked.add(text);
    await waiting[text]?.future;
    if (text == 'fail') throw PlatformException(code: 'error');
    return '[${to.code}] $text';
  }
}

Future<void> openTranslator(
  WidgetTester t,
  FakeEngine engine, {
  double textScale = 1,
}) async {
  t.view.physicalSize = const Size(360, 740);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({});
  final state = await t.runAsync(() => AppState.create(engine: engine));
  await t.pumpWidget(ConversionCatApp(state!));
  for (var i = 0; i < 5; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump();
  }
  await t.pumpAndSettle();
  await t.tap(find.byTooltip('Menu'));
  await t.pumpAndSettle();
  final item = find.descendant(
    of: find.byType(MenuPanel),
    matching: find.text('Translate'),
  );
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}

Future<void> type(WidgetTester t, String text) async {
  await t.enterText(find.byType(TextField), text);
  await t.pump(const Duration(milliseconds: 300));
  await t.pumpAndSettle();
}

/// Picks a language with the button in the upper or lower card.
Future<void> pick(WidgetTester t, String from, String to) async {
  await t.tap(find.text(from).first);
  await t.pumpAndSettle();
  await t.tap(find.widgetWithText(ListTile, to).last);
  await t.pumpAndSettle();
}

/// Things further down the page don't exist until they're scrolled to.
Future<void> scrollTo(WidgetTester t, Finder target, {double by = 120}) async {
  final page = find.descendant(
    of: find.byType(TranslateScreen),
    matching: find.byType(Scrollable),
  );
  await t.scrollUntilVisible(target, by, scrollable: page.first);
  await t.pumpAndSettle();
}

Finder get badge => find.bySemanticsLabel('Powered by Google Translate');

void main() {
  test('languages', () {
    expect(
      [for (final l in Language.values) l.code].join(' '),
      'en es zh yue fr de ko ja',
    );
    expect(Language.fromCode('ko'), Language.korean);
    expect(Language.fromCode('??'), Language.english);
    expect(Language.mandarin.locale.toLanguageTag(), 'zh-Hans');
  });

  test('keeps line breaks', () async {
    final e = FakeEngine();
    final text = await Translator(e)
        .translate(' Hello \n\nBye\n', Language.english, Language.french);
    expect(text, '[fr] Hello\n\n[fr] Bye');
    expect(e.asked, ['Hello', 'Bye']);
  });

  testWidgets('downloads a language, then translates as you type', (t) async {
    final e = FakeEngine()..downloading = Completer();
    await openTranslator(t, e);
    expect(find.text('Download Spanish'), findsOneWidget);
    expect(find.textContaining('about 36 MB, once'), findsOneWidget);
    expect(badge, findsNothing);
    await type(t, 'Hello');
    expect(e.asked, isEmpty);

    await t.tap(find.text('Download'));
    await t.pump();
    expect(find.text('Downloading Spanish'), findsOneWidget);
    e.downloading!.complete();
    await t.pumpAndSettle();
    // What was already typed gets translated.
    expect(find.text('[es] Hello'), findsOneWidget);
    expect(badge, findsOneWidget);
    expect(find.text('Works offline'), findsOneWidget);

    await type(t, 'Good morning');
    expect(find.text('[es] Good morning'), findsOneWidget);
    await t.tap(find.byTooltip('Clear'));
    await t.pumpAndSettle();
    expect(find.text('Translation'), findsOneWidget);
    expect(find.byTooltip('Clear'), findsNothing);
  });

  testWidgets('a failed download says so and can be tried again', (t) async {
    final e = FakeEngine()..offline = true;
    await openTranslator(t, e);
    await t.tap(find.text('Download'));
    await t.pumpAndSettle();
    expect(find.text("Couldn't download Spanish"), findsOneWidget);
    e.offline = false;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('Translation'), findsOneWidget);
  });

  testWidgets('swaps, and picks languages', (t) async {
    final e = FakeEngine({Language.spanish, Language.japanese});
    await openTranslator(t, e);
    await type(t, 'Hello');
    await t.tap(find.byTooltip('Swap'));
    await t.pumpAndSettle();
    // The answer becomes the question.
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      '[es] Hello',
    );
    expect(find.text('[en] [es] Hello'), findsOneWidget);

    await pick(t, 'English', 'Japanese');
    expect(find.text('[ja] [es] Hello'), findsOneWidget);
    // Choosing the other card's language swaps them.
    await pick(t, 'Japanese', 'Spanish');
    expect(find.textContaining('[es] [ja]'), findsOneWidget);

    await pick(t, 'Japanese', 'Korean');
    expect(find.text('Download Korean'), findsOneWidget);
    await pick(t, 'Spanish', 'German');
    expect(find.text('Download Korean and German'), findsOneWidget);
    expect(find.textContaining('about 77 MB'), findsOneWidget);
  });

  testWidgets('late answers never replace newer ones', (t) async {
    final e = FakeEngine({Language.spanish});
    final slow = e.waiting['One'] = Completer();
    await openTranslator(t, e);
    await type(t, 'One');
    await type(t, 'Two');
    expect(find.text('[es] Two'), findsOneWidget);
    slow.complete();
    await t.pumpAndSettle();
    expect(find.text('[es] Two'), findsOneWidget);

    await type(t, 'fail');
    expect(find.text("Couldn't translate that"), findsOneWidget);
    await type(t, 'Three');
    expect(find.text('[es] Three'), findsOneWidget);
  });

  testWidgets('deleting a language asks first', (t) async {
    final e = FakeEngine({Language.spanish});
    await openTranslator(t, e);
    expect(find.byTooltip('Delete English'), findsNothing);
    final delete = find.byTooltip('Delete Spanish');
    await scrollTo(t, delete);
    await t.tap(delete);
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(e.packs, contains(Language.spanish));
    await t.tap(delete);
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(e.packs, {Language.english});
    await scrollTo(t, find.byTooltip('Download Spanish'));
  });

  testWidgets('the keyboard never covers the answer', (t) async {
    await openTranslator(t, FakeEngine({Language.spanish}));
    await t.tap(find.byType(TextField));
    await t.pump();
    t.view.viewInsets = const FakeViewPadding(bottom: 310);
    addTearDown(t.view.resetViewInsets);
    await t.pump(const Duration(milliseconds: 150));
    await t.pumpAndSettle();
    await type(t, 'Hi'); // The test font is wide, so longer text would wrap.
    expect(t.getRect(find.text('[es] Hi')).bottom, lessThan(740 - 310));
    expect(t.getRect(find.byType(TextField)).top, greaterThan(72));
  });

  testWidgets('fits with large text and long words', (t) async {
    final e = FakeEngine();
    await openTranslator(t, e, textScale: 2);
    await scrollTo(t, find.text('Download'));
    await t.tap(find.text('Download'));
    await t.pumpAndSettle();
    await scrollTo(t, find.byType(TextField), by: -120);
    await type(t, 'Donaudampfschifffahrtsgesellschaft ' * 12);
    await scrollTo(t, find.textContaining('[es] Donau'));
    expect(t.takeException(), isNull);
  });
}
