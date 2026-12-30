import 'dart:async';
import 'dart:io';

import 'package:conversion_cat/data/app_state.dart';
import 'package:conversion_cat/data/home_widget.dart';
import 'package:conversion_cat/data/rates_store.dart';
import 'package:conversion_cat/logic/conversion.dart';
import 'package:conversion_cat/logic/folder.dart';
import 'package:conversion_cat/logic/split.dart';
import 'package:conversion_cat/main.dart';
import 'package:conversion_cat/screens/settings_screen.dart';
import 'package:conversion_cat/widgets/calculator.dart';
import 'package:conversion_cat/widgets/common.dart';
import 'package:conversion_cat/widgets/menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> launch(
  WidgetTester t, {
  double textScale = 1,
  List<Conversion> favorites = const [],
  Stream<WidgetTap> widgetTaps = const Stream.empty(),
}) async {
  t.view.physicalSize = const Size(360, 740);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({
    if (favorites.isNotEmpty)
      'favorites': [for (final f in favorites) f.encode()],
  });
  final prefs = await SharedPreferences.getInstance();
  final client = MockClient((_) async => throw http.ClientException('offline'));
  final state = await t.runAsync(
    () => AppState.create(
      store: RatesStore(prefs, client: client, now: () => DateTime.utc(2030)),
    ),
  );
  await t.pumpWidget(ConversionCatApp(state!, widgetTaps: widgetTaps));
  // Let the launch-time update attempt read its files and fail.
  for (var i = 0; i < 5; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump();
  }
  await t.pumpAndSettle();
  return state;
}

/// Through the menu that drops down from the top left.
Future<void> open(WidgetTester t, String name) async {
  await t.tap(find.byTooltip('Menu'));
  await t.pumpAndSettle();
  await t.ensureVisible(inMenu(name));
  await t.pumpAndSettle();
  await t.tap(inMenu(name));
  await t.pumpAndSettle();
}

Finder inMenu(String name) =>
    find.descendant(of: find.byType(MenuPanel), matching: find.text(name));

void main() {
  testWidgets('offline: says so and still converts', (t) async {
    await launch(t);
    expect(find.textContaining("Couldn't get new rates"), findsOneWidget);
    await open(t, 'Currency');
    await t.enterText(find.byType(TextField), '0');
    await t.pump();
    expect(find.text('0.00'), findsOneWidget);
    await t.tap(find.byTooltip('Swap'));
    await t.pump();
    expect(find.textContaining('1 EUR ='), findsOneWidget);
  });

  testWidgets('weight converts as you type', (t) async {
    await launch(t);
    await open(t, 'Weight');
    await t.enterText(find.byType(TextField), '10');
    await t.pump();
    expect(find.text('22.0462'), findsOneWidget);
  });

  testWidgets('baking: fractions and scaling', (t) async {
    await launch(t);
    await open(t, 'Ingredients');
    expect(find.text('120'), findsOneWidget);
    await t.tap(find.text('½'));
    await t.pump();
    expect(find.text('180'), findsOneWidget);

    await t.ensureVisible(find.text('Recipe'));
    await t.tap(find.text('Recipe'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Ingredient'), 'Flour');
    await t.enterText(find.widgetWithText(TextField, 'Amount'), '3/4');
    await t.tap(find.text('Add ingredient'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('1 ½ cup'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('1 ½ cup'), findsOneWidget);
  });

  const miles = Conversion(Kind.distance, 5, 'km', 'mi');
  const oven = Conversion(Kind.oven, 350, 'F', 'C');

  testWidgets('star a result, see it on the home screen, undo removing it', (
    t,
  ) async {
    final app = await launch(t);
    expect(find.textContaining('Nothing saved yet'), findsOneWidget);
    await open(t, 'Weight');
    await t.enterText(find.byType(TextField), '10');
    await t.pump();
    await t.tap(find.byTooltip('Save to favorites'));
    await t.pumpAndSettle();
    expect(app.favorites, [const Conversion(Kind.weight, 10, 'kg', 'lb')]);

    await open(t, 'Home');
    expect(find.text('10 kg'), findsOneWidget);
    expect(find.text('22.0462 lb'), findsOneWidget);
    expect(find.textContaining('Nothing saved yet'), findsNothing);

    await t.tap(find.byTooltip('Remove from favorites'));
    await t.pumpAndSettle();
    expect(app.favorites, isEmpty);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(app.favorites, hasLength(1));
  });

  testWidgets('tapping a favorite opens its converter filled in', (t) async {
    await launch(t, favorites: [miles, oven]);
    await t.tap(find.text('350 °F'));
    await t.pumpAndSettle();
    expect(find.text('177 °C'), findsOneWidget);
    expect(find.byTooltip('Remove from favorites'), findsOneWidget);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('5 km'));
    await t.pumpAndSettle();
    expect(find.text('3.10686'), findsOneWidget);
  });

  testWidgets('hold and drag reorders favorites', (t) async {
    final app = await launch(t, favorites: [miles, oven]);
    final drag = await t.startGesture(t.getCenter(find.text('5 km')));
    await t.pump(const Duration(seconds: 1));
    for (var i = 0; i < 12; i++) {
      await drag.moveBy(const Offset(0, 10));
      await t.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await t.pumpAndSettle();
    expect(app.favorites, [oven, miles]);
  });

  testWidgets(
    'the menu drops from the top, closes with back, and opens a converter',
    (t) async {
      await launch(t);
      await t.tap(find.byTooltip('Menu'));
      await t.pumpAndSettle();
      expect(find.text('Weight'), findsOneWidget);
      expect(t.getTopLeft(find.byType(MenuPanel)).dy, lessThan(100));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Weight'), findsNothing);

      await t.tap(find.byTooltip('Menu'));
      await t.pumpAndSettle();
      await t.tap(find.text('Weight'));
      await t.pumpAndSettle();
      expect(find.text('2.20462'), findsOneWidget);
    },
  );

  testWidgets('switching converters keeps what you typed', (t) async {
    await launch(t);
    await open(t, 'Currency');
    await t.enterText(find.byType(TextField), '42');
    await open(t, 'Metals');
    await open(t, 'Currency');
    expect(find.text('42'), findsOneWidget);
  });

  Future<void> keys(WidgetTester t, String pressed) async {
    for (final k in pressed.split('')) {
      await t.tap(
        find.descendant(
          of: find.byType(CalculatorPanel),
          matching: k == '<'
              ? find.byIcon(Icons.backspace_outlined)
              : find.text(k),
        ),
      );
      await t.pump();
    }
  }

  testWidgets('calculator: work it out, then use it in the open converter', (
    t,
  ) async {
    await launch(t);
    await open(t, 'Weight');
    await t.tap(find.text('Calculator'));
    await t.pumpAndSettle();
    await keys(t, '12+8');
    expect(find.text('12 + 8'), findsOneWidget);
    expect(find.text('= 20'), findsOneWidget);
    await t.tap(find.text('Use in Weight'));
    await t.pumpAndSettle();
    expect(find.byType(CalculatorPanel), findsNothing);
    expect(find.text('44.0925'), findsOneWidget);
    // The bar keeps the last sum, and opening it again carries on.
    await t.tap(find.text('12 + 8 = 20'));
    await t.pumpAndSettle();
    await keys(t, '=');
    await keys(t, '×2=');
    expect(find.text('40'), findsOneWidget);
    // A digit after equals starts over.
    await keys(t, '7');
    expect(find.text('7'), findsNWidgets(2));
    await keys(t, '÷0');
    expect(find.text("That can't be worked out"), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(CalculatorPanel), findsNothing);
    expect(find.text('44.0925'), findsOneWidget);
  });

  testWidgets('volume is a tab of Cooking', (t) async {
    await launch(
      t,
      favorites: [const Conversion(Kind.volume, 2, 'l', 'ml'), oven],
    );
    // A favorite from when it had its own page still opens.
    await t.tap(find.text('2 L'));
    await t.pumpAndSettle();
    expect(find.text('2,000'), findsOneWidget);
    expect(find.text('Ingredients'), findsOneWidget);
    // The number stays while looking at another tab.
    await t.tap(find.text('Ingredients'));
    await t.pumpAndSettle();
    await t.tap(find.text('Volume').first);
    await t.pumpAndSettle();
    expect(find.text('2,000'), findsOneWidget);
    // The calculator fills in this tab, not the first.
    await t.tap(find.text('Calculator'));
    await t.pumpAndSettle();
    await keys(t, '7');
    await t.tap(find.textContaining('Use in'));
    await t.pumpAndSettle();
    expect(find.text('7,000'), findsOneWidget);
    // The menu goes straight to a tab, without losing the number.
    await open(t, 'Oven');
    expect(find.text('177 °C'), findsOneWidget);
    await open(t, 'Volume');
    expect(find.text('7,000'), findsOneWidget);
  });

  testWidgets('every page is in one of the large groups', (t) async {
    await launch(t);
    await t.tap(find.byTooltip('Menu'));
    await t.pumpAndSettle();
    for (final name in [
      'Home', 'Settings', //
      'Travel', 'Currency', 'Translate', 'Bill split', 'Groups', 'Folders',
      'Cooking', 'Ingredients', 'Volume', 'Oven', 'Recipe',
      'General', 'Weight', 'Distance', 'Metals',
    ]) {
      expect(inMenu(name), findsOneWidget, reason: name);
    }
    expect(inMenu('Backup'), findsNothing);
    // All of it fits without scrolling, even on a small phone.
    final list = t.state<ScrollableState>(
      find.descendant(
        of: find.byType(MenuPanel),
        matching: find.byType(Scrollable),
      ),
    );
    expect(list.position.maxScrollExtent, 0);
  });

  testWidgets('settings: from home, with backup inside', (t) async {
    await launch(t);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Backup and restore'),
      100,
      scrollable: find.byType(Scrollable).hitTestable().last,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Backup and restore'));
    await t.pumpAndSettle();
    expect(find.text('Save a backup'), findsOneWidget);
    // Back goes to settings first, then home.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Save a backup'), findsNothing);
    expect(find.text('Backup and restore'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Conversion Cat').hitTestable(), findsOneWidget);
  });

  testWidgets('light and dark can be chosen, and are remembered', (t) async {
    final app = await launch(t);
    Brightness look() =>
        Theme.of(t.element(find.byType(Scaffold).first)).brightness;
    expect(look(), Brightness.light);
    await open(t, 'Settings');
    await t.tap(find.text('Dark'));
    await t.pumpAndSettle();
    expect(look(), Brightness.dark);
    expect(app.theme, ThemeMode.dark);
    expect(app.backUp().choices['theme'], 'dark');
    await t.tap(find.text('Same as phone'));
    await t.pumpAndSettle();
    expect(look(), Brightness.light);
  });

  test('settings shows the real version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\nversion: $appVersion+'));
  });

  testWidgets('a pinned currency shows on home and on its page', (t) async {
    final app = await launch(t);
    await open(t, 'Currency');
    // From the list that opens for picking a currency.
    await t.tap(find.textContaining('US Dollar').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'baht');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Pin THB'));
    await t.pumpAndSettle();
    // It stays where it was, now with a filled pin.
    expect(find.byTooltip('Unpin THB'), findsOneWidget);
    expect(app.pinned, contains('THB'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    Finder value(String code) => find.textContaining(RegExp(' $code\$'));
    await t.scrollUntilVisible(
      value('THB'),
      100,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    // So do the two that are being converted: they used to be left out.
    for (final code in ['USD', 'EUR', 'THB']) {
      expect(
        find.descendant(of: find.byType(RowsCard), matching: value(code)),
        findsWidgets,
        reason: code,
      );
    }
    await open(t, 'Home');
    await t.scrollUntilVisible(
      value('THB').hitTestable(),
      100,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await t.pumpAndSettle();
    await t.tap(value('THB').hitTestable());
    await t.pumpAndSettle();
    expect(app.choice('to', ''), 'THB');
    expect(find.textContaining('1 USD ='), findsOneWidget);
  });

  testWidgets('calculator fills the box on the tab that is showing', (t) async {
    await launch(t);
    Finder use() => find.textContaining('Use in');
    await t.tap(find.text('Calculator'));
    await t.pumpAndSettle();
    expect(use(), findsNothing); // Nothing to fill in on the home screen.
    await keys(t, '400');
    await open(t, 'Weight');
    await open(t, 'Ingredients');
    await t.ensureVisible(find.text('Oven'));
    await t.tap(find.text('Oven'));
    await t.pumpAndSettle();
    await t.tap(find.text('400'));
    await t.pumpAndSettle();
    await t.tap(use());
    await t.pumpAndSettle();
    expect(find.text('204 °C'), findsOneWidget);
    await t.ensureVisible(find.text('Recipe'));
    await t.tap(find.text('Recipe'));
    await t.pumpAndSettle();
    await t.tap(find.text('400'));
    await t.pumpAndSettle();
    expect(use(), findsNothing);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('calculator fits a small phone at ${scale}x text', (t) async {
      await launch(t, textScale: scale);
      await open(t, 'Metals');
      await t.tap(find.text('Calculator'));
      await t.pumpAndSettle();
      await keys(t, '123456789×98765+123456789');
      expect(t.takeException(), null);
      await t.ensureVisible(find.text('Use in Metals'));
      await t.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
      await t.pumpAndSettle();
      expect(t.takeException(), null);
    });
  }

  testWidgets('file a bill split in a folder, and edits follow it', (t) async {
    final app = await launch(t);
    app.putFolder(const Folder(id: 5, name: 'Japan', currency: 'USD'));
    final bill = BillSplit(
      id: 3,
      title: 'Sushi',
      date: DateTime(2026, 12, 2),
      currency: 'USD',
      bill: 90,
      people: const [
        SplitPerson('You'),
        SplitPerson('Alex'),
        SplitPerson('Sam'),
      ],
    );
    app.putSplit(bill);
    await open(t, 'Bill split');
    await t.tap(find.text('Saved'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Save Sushi to a folder'));
    await t.pumpAndSettle();
    expect(find.text('Whole bill: 90.00 USD'), findsOneWidget);
    await t.tap(find.text('Japan'));
    await t.pumpAndSettle();
    expect(app.folders.single.spent, 30);
    expect(find.text('In Japan'), findsOneWidget);

    app.putSplit(
      BillSplit(
        id: 3,
        title: 'Sushi',
        date: bill.date,
        currency: 'USD',
        bill: 120,
        people: bill.people,
      ),
    );
    expect(app.folders.single.spent, 40);

    // From the folder's side, for a second bill.
    app.putSplit(
      BillSplit(
        id: 4,
        title: 'Taxi',
        date: bill.date,
        currency: 'USD',
        bill: 20,
        people: bill.people.take(2).toList(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.text('Sushi'), findsOneWidget);
    await t.tap(find.text('Add a bill split'));
    await t.pumpAndSettle();
    expect(find.textContaining('Sushi, 120.00'), findsNothing);
    await t.tap(find.textContaining('Taxi, 20.00 USD'));
    await t.pumpAndSettle();
    await t.tap(find.text('Whole bill: 20.00 USD'));
    await t.pumpAndSettle();
    expect(app.folders.single.spent, 60);
    expect(find.text('Add a bill split'), findsNothing);
  });

  /// Works down the page from the top until [f] exists, then centers it.
  Future<void> scrollTo(WidgetTester t, Finder f) async {
    bool found() {
      try {
        return f.evaluate().isNotEmpty;
      } on StateError {
        return false; // .first and .last throw when there is nothing yet.
      }
    }

    final page = t
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView).hitTestable(),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    for (var y = 0.0; !found() && y < 3000; y += 150) {
      page.jumpTo(y.clamp(0, page.maxScrollExtent));
      await t.pump();
    }
    await Scrollable.ensureVisible(t.element(f), alignment: .5);
    await t.pumpAndSettle();
  }

  testWidgets('save a result to a new folder, then add spending there', (
    t,
  ) async {
    final app = await launch(t);
    await open(t, 'Currency');
    await t.enterText(find.byType(TextField), '40');
    await t.pump();
    await t.tap(find.byTooltip('Save to a folder'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'What was it? (optional)'),
      'Museum',
    );
    await t.tap(find.text('New folder'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Name'), 'Paris');
    await t.pump();
    await t.tap(find.text('Create'));
    await t.pumpAndSettle();
    expect(find.text('Saved to Paris'), findsOneWidget);
    final f = app.folders.single;
    expect(
      (f.name, f.currency, f.items.single.note),
      ('Paris', 'EUR', 'Museum'),
    );

    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.text('Total spent'), findsOneWidget);
    expect(find.text('Museum'), findsOneWidget);
    final before = app.folders.single.spent;

    await t.tap(find.text('Add spending'));
    await t.pumpAndSettle();
    expect(find.textContaining('USD · US Dollar'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Amount'), '40');
    await t.pump();
    await t.ensureVisible(find.text('Add'));
    await t.tap(find.text('Add'));
    await t.pumpAndSettle();
    expect(app.folders.single.items, hasLength(2));
    expect(app.folders.single.spent, closeTo(before * 2, .011));

    // Back closes the folder first, then goes home.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Total spent'), findsNothing);
    expect(find.text('Paris'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
  });

  testWidgets('recent conversions can be ticked and filed together', (t) async {
    final app = await launch(t);
    app.putFolder(const Folder(id: 5, name: 'Hike', currency: 'USD'));
    await open(t, 'Distance');
    expect(app.recents, isEmpty);
    for (final typed in ['5', '52', '7']) {
      await t.enterText(find.byType(TextField), typed);
      await t.pump();
      await t.pump(const Duration(seconds: 2));
    }
    // 5 was only the start of 52, so it isn't kept.
    expect(app.recents.map((s) => s.conversion.amount), [7, 52]);

    await open(t, 'Folders');
    await t.tap(find.text('Recent'));
    await t.pumpAndSettle();
    await t.tap(find.text('Select all'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save 2 to a folder'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hike'));
    await t.pumpAndSettle();
    expect(app.folders.single.items, hasLength(2));
    expect(app.folders.single.measured.single.$2, contains('(59 km)'));

    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Options for 7 km'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(app.folders.single.items, hasLength(1));
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(app.folders.single.items, hasLength(2));
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('folders fit a small phone at ${scale}x text', (t) async {
      final app = await launch(t, textScale: scale);
      SavedConversion s(Conversion c, [String note = '']) =>
          app.snapshot(c, note: note);
      app.recents = [
        s(const Conversion(Kind.currency, 123456789, 'IDR', 'USD')),
        s(const Conversion(Kind.volume, 12, 'floz', 'ml')),
      ];
      app.putFolder(
        const Folder(
          id: 9,
          name: 'A very long name for a folder, really',
          currency: 'JPY',
        ).adding([
          s(
            const Conversion(Kind.currency, 9999999.99, 'USD', 'JPY'),
            'A long note about what this spending was all about',
          ),
          s(const Conversion(Kind.baking, 2, 'cup', 'g', of: 'Water')),
          ...app.recents,
        ], app.rates),
      );
      await open(t, 'Folders');
      await t.tap(find.text('Recent'));
      await t.pumpAndSettle();
      await t.tap(find.text('Select all'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save 2 to a folder'));
      await t.pumpAndSettle();
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      await t.tap(find.text('Folders').last);
      await t.pumpAndSettle();
      await t.tap(find.textContaining('A very long name').last);
      await t.pumpAndSettle();
      await scrollTo(t, find.text('Add spending'));
      await t.tap(find.text('Add spending'));
      await t.pumpAndSettle();
      expect(t.takeException(), null);
    });
  }

  testWidgets('sheets opened from the charcoal card stay in light mode', (
    t,
  ) async {
    await launch(t);
    await open(t, 'Weight');
    await t.tap(find.byTooltip('Save to a folder'));
    await t.pumpAndSettle();
    final sheet = t.element(find.text('New folder'));
    expect(Theme.of(sheet).brightness, Brightness.light);
  });

  testWidgets('tapping the phone widget opens that conversion', (t) async {
    final taps = StreamController<WidgetTap>();
    await launch(t, widgetTaps: taps.stream);
    taps.add(const ConversionTap(Conversion(Kind.weight, 42.5, 'lb', 'kg')));
    await t.pumpAndSettle();
    expect(find.text('42.5'), findsOneWidget);
    expect(find.text('19.2777'), findsOneWidget);

    // Again while it's running, from another section.
    taps.add(const ConversionTap(Conversion(Kind.oven, 200, 'C', 'F')));
    await t.pumpAndSettle();
    expect(find.text('392 °F'), findsOneWidget);

    // A currency that's no longer in the rates changes nothing.
    taps.add(const ConversionTap(Conversion(Kind.currency, 1, 'USD', 'XXX')));
    await t.pumpAndSettle();
    expect(find.text('392 °F'), findsOneWidget);
  });

  testWidgets('home offers the phone widget until there is one', (t) async {
    final state = await launch(t);
    const offer = 'Add the widget to your phone';
    expect(find.text(offer), findsNothing);
    var asked = 0;
    state.addWidget = () async => asked++;
    await t.pumpAndSettle();
    await scrollTo(t, find.text(offer));
    await t.tap(find.text(offer));
    expect(asked, 1);
    state.addWidget = null;
    await t.pumpAndSettle();
    expect(find.text(offer), findsNothing);
  });

  testWidgets('the cat blinks, but not when asked for less motion', (t) async {
    await launch(t);
    await open(t, 'Weight'); // At home it naps, since the test is offline.
    await t.pump(const Duration(seconds: 7));
    await t.pump(const Duration(milliseconds: 16));
    expect(t.hasRunningAnimations, true);
    await t.pumpAndSettle();

    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 7));
    await t.pump(const Duration(milliseconds: 16));
    expect(t.hasRunningAnimations, false);
  });

  testWidgets('split a bill, save it, edit it, delete it, undo', (t) async {
    final app = await launch(t);
    await open(t, 'Bill split');
    await t.enterText(find.widgetWithText(TextField, 'Bill'), '100');
    await t.tap(find.byTooltip('Add a person'));
    await t.pump();
    expect(find.text('Each pays about'), findsOneWidget);
    expect(find.text('33.33 USD'), findsOneWidget);

    await scrollTo(t, find.text('20%'));
    await t.tap(find.text('20%'));
    await t.pump();
    await scrollTo(t, find.widgetWithText(TextField, 'Name').at(1));
    await t.enterText(find.widgetWithText(TextField, 'Name').at(1), 'Alex');
    await scrollTo(t, find.text('Save split'));
    await t.enterText(
      find.widgetWithText(TextField, 'What was it for?'),
      'Dinner',
    );
    await t.pump();
    await scrollTo(t, find.text('Save split'));
    await t.tap(find.text('Save split'));
    await t.pumpAndSettle();

    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('120.00 USD'), findsOneWidget);
    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('40.00 USD'), findsNWidgets(3));
    final first = app.splits.single;

    await t.tap(find.byTooltip('Options for Dinner'));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    expect(find.text('Edit split'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Bill'), '200');
    await t.pump();
    await scrollTo(t, find.text('Save changes'));
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();
    expect(app.splits.single.id, first.id);
    expect(app.splits.single.date, first.date);
    expect(app.splits.single.total, 240);

    await t.tap(find.byTooltip('Options for Dinner'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(app.splits, isEmpty);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(app.splits, hasLength(1));
  });

  testWidgets("can't save until every bit of the bill is assigned", (t) async {
    final app = await launch(t);
    await open(t, 'Bill split');
    await t.enterText(find.widgetWithText(TextField, 'Bill'), '50');
    await scrollTo(t, find.text('By amount'));
    await t.tap(find.text('By amount'));
    await t.pumpAndSettle();
    await scrollTo(t, find.widgetWithText(TextField, 'Had').first);
    await t.enterText(find.widgetWithText(TextField, 'Had').first, '20');
    await t.pump();
    await scrollTo(t, find.text('Save split'));
    await t.tap(find.text('Save split'));
    await t.pumpAndSettle();
    expect(app.splits, isEmpty);

    await t.enterText(find.widgetWithText(TextField, 'Had').last, '30');
    await t.pump();
    await scrollTo(t, find.text('Save split'));
    await t.tap(find.text('Save split'));
    await t.pumpAndSettle();
    expect(app.splits.single.shares, [20, 30]);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('bill split fits a small phone at ${scale}x text', (t) async {
      await launch(t, textScale: scale);
      await open(t, 'Bill split');
      await t.enterText(find.widgetWithText(TextField, 'Bill'), '123456789.99');
      await t.pump();
      for (final mode in ['By amount', 'By percent', 'Equally']) {
        await scrollTo(t, find.text(mode));
        await t.tap(find.text(mode));
        await t.pumpAndSettle();
        await scrollTo(t, find.text('Save split'));
      }
      await t.tap(find.text('Save split'));
      await t.pumpAndSettle();
      expect(find.text('Saved splits'), findsOneWidget);
      expect(t.takeException(), null);
    });
  }

  for (final scale in [1.0, 1.6]) {
    testWidgets('home fits a small phone at ${scale}x text', (t) async {
      await launch(
        t,
        textScale: scale,
        favorites: [
          const Conversion(Kind.currency, 123456789.25, 'USD', 'IDR'),
          const Conversion(Kind.metals, 1, 'g', 'USD', of: 'XAU', karat: 18),
          oven,
          miles,
        ],
      );
      await t.tap(find.byTooltip('Menu'));
      await t.pumpAndSettle();
      expect(t.takeException(), null);
    });
  }

  // Overflowing layouts fail these.
  for (final scale in [1.0, 1.6]) {
    for (final name in [
      'Currency',
      'Metals',
      'Ingredients',
      'Weight',
      'Distance',
    ]) {
      testWidgets('$name fits a small phone at ${scale}x text', (t) async {
        await launch(t, textScale: scale);
        await open(t, name);
        if (name == 'Ingredients') {
          for (final tab in ['Volume', 'Oven', 'Recipe']) {
            await t.ensureVisible(find.text(tab));
            await t.tap(find.text(tab));
            await t.pumpAndSettle();
          }
        }
        expect(t.takeException(), null);
      });
    }
  }
}
