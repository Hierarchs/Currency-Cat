import 'package:conversion_cat/data/app_state.dart';
import 'package:conversion_cat/data/rates_store.dart';
import 'package:conversion_cat/logic/conversion.dart';
import 'package:conversion_cat/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> launch(
  WidgetTester t, {
  double textScale = 1,
  List<Conversion> favorites = const [],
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
  await t.pumpWidget(ConversionCatApp(state!));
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
  await t.tap(find.text('Menu'));
  await t.pumpAndSettle();
  await t.ensureVisible(find.widgetWithText(ListTile, name));
  await t.pumpAndSettle();
  await t.tap(find.widgetWithText(ListTile, name));
  await t.pumpAndSettle();
}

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
    await open(t, 'Baking');
    expect(find.text('120'), findsOneWidget);
    await t.tap(find.text('½'));
    await t.pump();
    expect(find.text('180'), findsOneWidget);

    await t.tap(find.text('Scale recipe'));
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

    await t.tap(find.text('Home'));
    await t.pumpAndSettle();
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
      await t.tap(find.text('Menu'));
      await t.pumpAndSettle();
      expect(find.text('Volume'), findsOneWidget);
      expect(t.getTopLeft(find.byType(ListTile).first).dy, lessThan(100));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Volume'), findsNothing);

      await t.tap(find.text('Menu'));
      await t.pumpAndSettle();
      await t.tap(find.text('Volume'));
      await t.pumpAndSettle();
      expect(find.text('0.264172'), findsOneWidget);
    },
  );

  testWidgets('switching converters keeps what you typed', (t) async {
    await launch(t);
    await t.tap(find.text('Currency'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '42');
    await t.tap(find.text('Metals'));
    await t.pumpAndSettle();
    await t.tap(find.text('Currency').last);
    await t.pumpAndSettle();
    expect(find.text('42'), findsOneWidget);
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
                of: find.byType(ListView).hitTestable(),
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
      await t.tap(find.text('Menu'));
      await t.pumpAndSettle();
      expect(t.takeException(), null);
    });
  }

  // Overflowing layouts fail these.
  for (final scale in [1.0, 1.6]) {
    for (final name in [
      'Currency',
      'Precious metals',
      'Baking',
      'Weight',
      'Distance',
      'Volume', //
    ]) {
      testWidgets('$name fits a small phone at ${scale}x text', (t) async {
        await launch(t, textScale: scale);
        await open(t, name);
        if (name == 'Baking') {
          for (final tab in ['Oven', 'Scale recipe']) {
            await t.tap(find.text(tab));
            await t.pumpAndSettle();
          }
        }
        expect(t.takeException(), null);
      });
    }
  }
}
