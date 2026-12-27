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
