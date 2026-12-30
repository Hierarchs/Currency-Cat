import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:conversion_cat/data/app_state.dart';
import 'package:conversion_cat/data/photos.dart';
import 'package:conversion_cat/logic/group.dart';
import 'package:conversion_cat/logic/language.dart';
import 'package:conversion_cat/logic/photo_text.dart';
import 'package:conversion_cat/logic/split.dart';
import 'package:conversion_cat/main.dart';
import 'package:conversion_cat/screens/photo_translate_screen.dart';
import 'package:conversion_cat/screens/receipt_screen.dart';
import 'package:conversion_cat/screens/split_screen.dart';
import 'package:conversion_cat/widgets/menu.dart';
import 'package:conversion_cat/widgets/common.dart';
import 'package:conversion_cat/widgets/people_card.dart';
import 'package:conversion_cat/widgets/photo.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'translate_test.dart' show FakeEngine;

/// Stands in for the camera and Google's reader. "Reads" what the real one
/// found in the same picture.
class FakePhotos implements PhotoEngine {
  FakePhotos(this.found);

  /// By kind of writing. Anything else finds nothing.
  Map<Script, PhotoText> found;
  String? lostPhoto;
  bool broken = false, backsOut = false;
  final picked = <bool>[];
  final asked = <Script>[];

  @override
  Future<String?> pick({required bool camera}) async {
    picked.add(camera);
    if (broken) throw PlatformException(code: 'no_available_camera');
    return backsOut ? null : _file.path;
  }

  @override
  Future<String?> lost() async => lostPhoto;

  @override
  Future<PhotoText> read(String path, ui.Size size, Script script) async {
    asked.add(script);
    return found[script] ?? PhotoText(size, const []);
  }
}

PhotoText fixture(String name) => PhotoText.fromJson(
  jsonDecode(File('test/photos/$name.json').readAsStringSync()),
);

/// A plain gray picture, as big as the largest test photo.
late final File _file;

/// Lets files load and decode, which needs real time.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 60));
  }
}

Future<AppState> open(
  WidgetTester t,
  FakePhotos photos, {
  FakeEngine? engine,
  Map<String, Object> saved = const {},
  Size size = const Size(360, 740),
  double textScale = 1,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(saved);
  final state = (await t.runAsync(
    () => AppState.create(engine: engine ?? FakeEngine(), photos: photos),
  ))!;
  await t.pumpWidget(ConversionCatApp(state));
  await settle(t);
  return state;
}

Future<void> goTo(WidgetTester t, String page) async {
  await t.tap(find.byTooltip('Menu'));
  await t.pumpAndSettle();
  final item = find.descendant(
    of: find.byType(MenuPanel),
    matching: find.text(page),
  );
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}

Future<void> takePhoto(
  WidgetTester t,
  String button, {
  String how = 'Take a photo',
}) async {
  await t.tap(find.byTooltip(button));
  await t.pumpAndSettle();
  await t.tap(find.text(how));
  await settle(t);
}

/// Things further down the page don't exist until they're scrolled to.
Future<void> scrollTo(WidgetTester t, Finder target, {double by = 150}) async {
  final page = find.descendant(
    of: find.byType(SubPage),
    matching: find.byType(Scrollable),
  );
  await t.scrollUntilVisible(target, by, scrollable: page.first);
  await t.ensureVisible(target);
  await t.pump(const Duration(milliseconds: 400));
}

/// The part of the bill splitter that scrolls up and down.
final splitPage = find
    .descendant(
      of: find.byType(SplitScreen),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    )
    .first;

const translatePhoto = 'Translate a photo with Google';
const spanishFirst = {
  'choice_translate_from': 'es',
  'choice_translate_to': 'en',
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFFF0E8DC), BlendMode.src);
    final image = await recorder.endRecording().toImage(1200, 1200);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    _file = File('${Directory.systemTemp.createTempSync('photo').path}/a.png')
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  tearDownAll(() => _file.parent.deleteSync(recursive: true));

  group('translating a photo', () {
    testWidgets('translates each line, and leaves prices alone', (t) async {
      final engine = FakeEngine({Language.spanish});
      final photos = FakePhotos({Script.latin: fixture('spanish_menu')});
      await open(t, photos, engine: engine, saved: spanishFirst);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(photos.picked, [true]);
      expect(engine.asked, contains('Sopa de lentejas'));
      expect(engine.asked.where((s) => s.contains('6,50')), isEmpty);
      await scrollTo(t, find.text('[en] Pollo asado con patatas'));
      // Google's badge has to be with its translations.
      expect(
        find.bySemanticsLabel('Powered by Google Translate'),
        findsWidgets,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('works out which of the two languages it is in', (t) async {
      final engine = FakeEngine({Language.spanish});
      final photos = FakePhotos({Script.latin: fixture('spanish_menu')});
      await open(t, photos, engine: engine); // English to Spanish.
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto, how: 'Choose a picture');
      expect(photos.picked, [false]);
      await scrollTo(t, find.text('[en] Sopa de lentejas'));
    });

    testWidgets('uses the right reader for the writing', (t) async {
      final engine = FakeEngine({Language.japanese});
      final photos = FakePhotos({Script.japanese: fixture('japanese_menu')});
      await open(
        t,
        photos,
        engine: engine,
        saved: {'choice_translate_to': 'ja'},
      );
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(photos.asked, isNot(contains(Script.latin)));
      await scrollTo(t, find.text('[en] 焼き鳥'));
    });

    /// What each of Google's readers made of the same picture.
    FakePhotos everyReader(String name) => FakePhotos({
      Script.chinese: fixture(name),
      for (final s in Script.values)
        if (s != Script.chinese) s: fixture('${name}_as_${s.name}'),
    });

    // Used to say "Download Korean", because the Korean reader sees a few
    // Korean letters in Chinese ones.
    testWidgets('reads a Chinese menu with nothing chosen', (t) async {
      final engine = FakeEngine({Language.spanish, Language.mandarin});
      await open(t, everyReader('mainland_menu'), engine: engine);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(find.text('Mandarin'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      // From the app's own list of dishes, not from Google.
      await scrollTo(t, find.text('Kung Pao chicken with peanuts'));
      expect(engine.asked, isNot(contains('宫保鸡丁')));
    });

    testWidgets('reads a Hong Kong menu as Cantonese', (t) async {
      final engine = FakeEngine({Language.spanish, Language.mandarin});
      await open(t, everyReader('hong_kong_menu'), engine: engine);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(find.text('Cantonese'), findsOneWidget);
      await scrollTo(t, find.text('Iced lemon tea'));
      // The reader takes 叉燒飯 for 又燒飯.
      await scrollTo(t, find.text('Barbecue pork rice'));
      // Only the name of the place is left for Google.
      expect(engine.asked, ['冰室茶餐厅']);
    });

    testWidgets('reads the Chinese on a sign with more English', (t) async {
      final engine = FakeEngine({Language.mandarin});
      await open(
        t,
        everyReader('hong_kong_sign'),
        engine: engine,
        saved: {'choice_translate_from': 'yue', 'choice_translate_to': 'en'},
      );
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(find.text('Cantonese'), findsOneWidget);
      await scrollTo(t, find.text('[en] 小心地滑'));
    });

    testWidgets('reads a sign that goes down, and one in slang', (t) async {
      final engine = FakeEngine({Language.spanish, Language.mandarin});
      final photos = everyReader('hong_kong_vertical');
      await open(t, photos, engine: engine);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(find.text('Mandarin'), findsOneWidget);
      expect(engine.asked, ['老字号原茶铺']);
      photos.found = everyReader('cantonese_shop').found;
      await scrollTo(t, find.text('Translate another photo with Google'));
      await t.tap(find.text('Translate another photo with Google'));
      await t.pumpAndSettle();
      await t.tap(find.text('Take a photo'));
      await settle(t);
      expect(engine.asked, contains('我们搬了去隔壁街'));
      await scrollTo(t, find.text('Cantonese'), by: -120);
      expect(t.takeException(), isNull);
    });

    testWidgets('goes from Mandarin to Cantonese when told to', (t) async {
      final engine = FakeEngine({Language.mandarin});
      await open(
        t,
        everyReader('hong_kong_sign'),
        engine: engine,
        saved: {'choice_translate_from': 'en', 'choice_translate_to': 'yue'},
      );
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(find.text('Cantonese'), findsOneWidget);
      for (final (now, next) in [
        ('Cantonese', 'Mandarin'),
        ('English', 'Cantonese'),
      ]) {
        await t.tap(find.text(now).first);
        await t.pumpAndSettle();
        await t.tap(find.text(next).last);
        await settle(t);
      }
      expect(
        t.getTopLeft(find.text('Mandarin')).dx,
        lessThan(t.getTopLeft(find.text('Cantonese')).dx),
      );
      // This pair doesn't need Google, so its badge would be wrong.
      expect(
        find.bySemanticsLabel('Powered by Google Translate'),
        findsNothing,
      );
    });

    for (final (from, to) in [('en', 'yue'), ('yue', 'en'), ('zh', 'en')]) {
      testWidgets('mainland signs are Mandarin with $from to $to', (t) async {
        final engine = FakeEngine({Language.mandarin});
        await open(
          t,
          everyReader('mainland_notice'),
          engine: engine,
          saved: {'choice_translate_from': from, 'choice_translate_to': to},
        );
        await goTo(t, 'Translate');
        await takePhoto(t, translatePhoto);
        expect(find.text('Mandarin'), findsOneWidget);
        await scrollTo(t, find.textContaining('[en] 本店营业时间'));
      });
    }

    testWidgets('says what is happening above the photo', (t) async {
      final engine = FakeEngine({Language.spanish});
      await open(t, everyReader('mainland_menu'), engine: engine);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      // Without scrolling. Below a tall photo, nobody would find it.
      final download = find.text('Download Chinese');
      expect(download, findsOneWidget);
      expect(
        t.getBottomLeft(find.text('Download')).dy,
        lessThan(t.getTopLeft(find.byType(PhotoCard)).dy),
      );
      expect(t.getBottomLeft(find.text('Download')).dy, lessThan(740));
      await t.tap(find.text('Download'));
      await settle(t);
      await scrollTo(t, find.text('Kung Pao chicken with peanuts'));
    });

    testWidgets('language names are not cut off', (t) async {
      final engine = FakeEngine({Language.cantonese});
      await open(t, everyReader('hong_kong_menu'), engine: engine);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      final name = find.descendant(
        of: find.byType(PickButton),
        matching: find.text('Cantonese'),
      );
      expect(name, findsOneWidget);
      final text = t.renderObject<RenderParagraph>(
        find.descendant(of: name, matching: find.byType(RichText)),
      );
      expect(text.size.width, text.getMaxIntrinsicWidth(double.infinity));
    });

    testWidgets('notices any other language by itself', (t) async {
      final engine = FakeEngine({Language.spanish, Language.french});
      final photos = FakePhotos({Script.latin: fixture('french_sign')});
      await open(t, photos, engine: engine);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      // English and Spanish were chosen, and the phone is in English.
      await scrollTo(t, find.textContaining('[en] Veuillez utiliser'));
    });

    testWidgets('tries every reader when it has no idea', (t) async {
      final engine = FakeEngine({Language.spanish, Language.japanese});
      final photos = FakePhotos({Script.japanese: fixture('japanese_menu')});
      await open(t, photos, engine: engine, saved: spanishFirst);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      await scrollTo(t, find.text('[en] 焼き鳥'));
    });

    testWidgets('leaves the language alone once chosen by hand', (t) async {
      final engine = FakeEngine({Language.spanish, Language.french});
      final photos = FakePhotos({Script.latin: fixture('french_sign')});
      await open(t, photos, engine: engine);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      await t.tap(find.text('French'));
      await t.pumpAndSettle();
      await t.tap(find.text('Spanish').last);
      await settle(t);
      expect(find.text('French'), findsNothing);
      expect(find.text('Spanish'), findsOneWidget);
    });

    testWidgets('offers the download when a language is missing', (t) async {
      final photos = FakePhotos({Script.latin: fixture('spanish_menu')});
      await open(t, photos, saved: spanishFirst);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      await scrollTo(t, find.text('Download Spanish'));
      await scrollTo(t, find.text('Download'));
      await t.tap(find.text('Download'));
      await settle(t);
      await scrollTo(t, find.text('[en] Sopa de lentejas'));
    });

    testWidgets('says so when there is nothing to read', (t) async {
      await open(t, FakePhotos({}));
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(find.textContaining('No English words found'), findsOneWidget);
    });

    testWidgets('no camera, or changing your mind', (t) async {
      final photos = FakePhotos({})..broken = true;
      final app = await open(t, photos);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      expect(find.text("Couldn't open the camera"), findsOneWidget);
      photos
        ..broken = false
        ..backsOut = true;
      await takePhoto(t, translatePhoto);
      expect(find.byType(PhotoTranslateScreen), findsNothing);
      expect(app.photoUse, null);
    });

    testWidgets('opens full screen, and goes back', (t) async {
      final engine = FakeEngine({Language.spanish});
      final photos = FakePhotos({Script.latin: fixture('spanish_menu')});
      await open(t, photos, engine: engine, saved: spanishFirst);
      await goTo(t, 'Translate');
      await takePhoto(t, translatePhoto);
      await t.tap(find.byType(PhotoCard));
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      expect(find.byType(PhotoTranslateScreen), findsNothing);
      expect(find.byTooltip(translatePhoto), findsOneWidget);
    });
  });

  group('scanning a receipt', () {
    testWidgets('fills in the bill splitter', (t) async {
      final photos = FakePhotos({Script.latin: fixture('us_diner')});
      final app = await open(t, photos);
      await goTo(t, 'Bill split');
      await takePhoto(t, 'Scan a receipt');
      await scrollTo(t, find.text('77.57 USD'));
      expect(find.text('Matches the receipt'), findsOneWidget);
      await scrollTo(t, find.text('2 Fish Tacos'));
      await scrollTo(t, find.text('Use in bill split'));
      await t.tap(find.text('Use in bill split'));
      await t.pumpAndSettle();
      expect(find.byType(ReceiptScreen), findsNothing);
      expect(find.widgetWithText(TextField, '71.25'), findsOneWidget);

      final save = find.text('Save split');
      await t.scrollUntilVisible(save, 150, scrollable: splitPage);
      await t.tap(save);
      await t.pumpAndSettle();
      final s = app.splits.single;
      expect(
        (s.title, s.bill, s.tax, s.tip),
        ('Blue Door Diner', 71.25, 6.32, 0),
      );
      expect(s.total, 77.57);
    });

    testWidgets('who had what', (t) async {
      final photos = FakePhotos({Script.latin: fixture('us_diner')});
      await open(t, photos);
      await goTo(t, 'Bill split');
      await takePhoto(t, 'Scan a receipt');
      await scrollTo(t, find.text('By what we had'));
      await t.tap(find.text('By what we had'));
      await t.pumpAndSettle();
      Finder chip(String item, String person) => find.descendant(
        of: find
            .ancestor(of: find.text(item), matching: find.byType(InkWell))
            .first,
        matching: find.widgetWithText(FilterChip, person),
      );
      for (final (item, person) in [
        ('1 Cheeseburger', 'You'),
        ('2 Fish Tacos', 'Person 2'),
        ('1 Caesar Salad', 'Person 2'),
      ]) {
        await scrollTo(t, chip(item, person));
        await t.tap(chip(item, person));
        await t.pump();
      }
      await scrollTo(t, find.text('Use in bill split'));
      await t.tap(find.text('Use in bill split'));
      await t.pumpAndSettle();
      // Iced tea and pie are shared: 18.50, so 9.25 each.
      await t.scrollUntilVisible(
        find.widgetWithText(TextField, '47.5'),
        150,
        scrollable: splitPage,
      );
      expect(find.widgetWithText(TextField, '23.75'), findsOneWidget);
    });

    testWidgets('goes into a group, with who had what', (t) async {
      final group = Group(
        id: 1,
        name: 'Trip',
        currency: 'EUR',
        created: DateTime(2026),
        me: 'pM',
        people: {
          for (final p in const [
            GroupPerson('pM', 'Maya'),
            GroupPerson('pK', 'Kai'),
            GroupPerson('pN', 'Noor'),
          ])
            p.id: p,
        },
      );
      final photos = FakePhotos({Script.latin: fixture('us_diner')});
      final app = await open(
        t,
        photos,
        saved: {
          'groups': [group.encode()],
        },
      );
      await goTo(t, 'Groups');
      await t.tap(find.text('Trip'));
      await t.pumpAndSettle();
      await t.tap(find.text('Scan a receipt'));
      await t.pumpAndSettle();
      await t.tap(find.text('Take a photo'));
      await settle(t);
      await scrollTo(t, find.text('By what we had'));
      expect(find.byType(PeopleCard), findsNothing);
      await t.tap(find.text('By what we had'));
      await t.pumpAndSettle();
      final kai = find.descendant(
        of: find
            .ancestor(
              of: find.text('1 Cheeseburger'),
              matching: find.byType(InkWell),
            )
            .first,
        matching: find.widgetWithText(FilterChip, 'Kai'),
      );
      await scrollTo(t, kai);
      await t.tap(kai);
      await t.pump();
      await scrollTo(t, find.text('Use in group'));
      await t.tap(find.text('Use in group'));
      await t.pumpAndSettle();
      expect(find.text('Add spending'), findsWidgets);
      expect(find.widgetWithText(TextField, '77.57'), findsOneWidget);
      final sheet = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first;
      final add = find.widgetWithText(FilledButton, 'Add');
      await t.scrollUntilVisible(add, 150, scrollable: sheet);
      await t.pumpAndSettle();
      expect(find.text('Adds up to 77.57 USD.'), findsOneWidget);
      await t.tap(add);
      await t.pumpAndSettle();
      final s = app.groups.all.single.live.single;
      expect((s.title, s.cents, s.currency), ('Blue Door Diner', 7757, 'USD'));
      expect(s.payer, 'pM');
      expect(s.shares.values.reduce((a, b) => a + b), 7757);
      expect(s.shares['pK'], greaterThan(s.shares['pM']!));
      expect(s.rate, app.rates.convert(1, 'USD', 'EUR'));
    });

    testWidgets('a wrong price can be put right', (t) async {
      final photos = FakePhotos({Script.latin: fixture('us_diner')});
      await open(t, photos);
      await goTo(t, 'Bill split');
      await takePhoto(t, 'Scan a receipt');
      await scrollTo(t, find.text('1 Cheeseburger'));
      await t.tap(find.text('1 Cheeseburger'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, '14.50'), '10.50');
      await t.pump();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      await scrollTo(t, find.text('The receipt says 77.57 USD'), by: -150);
      await scrollTo(t, find.text('Add the missing 4.00'));
      await t.tap(find.text('Add the missing 4.00'));
      await t.pumpAndSettle();
      await scrollTo(t, find.text('Matches the receipt'), by: -150);
      await scrollTo(t, find.text('Something else'));
      await t.tap(find.text('Something else'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete item'));
      await t.pumpAndSettle();
      expect(find.text('Something else'), findsNothing);
    });

    testWidgets('a photo of something else', (t) async {
      final photos = FakePhotos({Script.latin: fixture('french_sign')});
      await open(t, photos);
      await goTo(t, 'Bill split');
      await takePhoto(t, 'Scan a receipt');
      expect(find.textContaining('No prices found'), findsOneWidget);
      photos.found = {Script.latin: fixture('us_diner')};
      await scrollTo(t, find.text('Scan again'));
      await t.tap(find.text('Scan again'));
      await t.pumpAndSettle();
      await t.tap(find.text('Take a photo'));
      await settle(t);
      await scrollTo(t, find.text('77.57 USD'));
    });

    testWidgets('fits a small phone with large text', (t) async {
      final photos = FakePhotos({Script.latin: fixture('us_diner')});
      await open(t, photos, size: const Size(320, 568), textScale: 1.6);
      await goTo(t, 'Bill split');
      await takePhoto(t, 'Scan a receipt');
      await scrollTo(t, find.text('By what we had'));
      await t.tap(find.text('By what we had'));
      await t.pumpAndSettle();
      await scrollTo(t, find.text('Use in bill split'));
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('finds a photo taken while the app was closed', (t) async {
    final photos = FakePhotos({Script.latin: fixture('us_diner')})
      ..lostPhoto = _file.path;
    final app = await open(t, photos, saved: {'photo_use': 'receipt'});
    await settle(t);
    expect(find.byType(ReceiptScreen), findsOneWidget);
    await scrollTo(t, find.text('77.57 USD'));
    await t.runAsync(app.prefs.reload);
    expect(app.photoUse, null);
  });

  test('splits keep whole cents', () {
    // A percent, not an amount, is what the splitter keeps for tax.
    final s = BillSplit(
      id: 1,
      title: '',
      date: DateTime(2026),
      currency: 'USD',
      bill: 71.25,
      taxPercent: 8.87,
      people: const [SplitPerson('a'), SplitPerson('b')],
    );
    expect(s.tax, 6.32);
  });
}
