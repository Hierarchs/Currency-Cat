import 'package:conversion_cat/data/app_state.dart';
import 'package:conversion_cat/data/rates_store.dart';
import 'package:conversion_cat/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> launch(WidgetTester t, {double textScale = 1}) async {
  t.view.physicalSize = const Size(360, 740);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({});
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
}

Future<void> open(WidgetTester t, String name) async {
  await t.scrollUntilVisible(find.text(name), 100);
  await t.ensureVisible(find.text(name));
  await t.pumpAndSettle();
  await t.tap(find.text(name));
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
