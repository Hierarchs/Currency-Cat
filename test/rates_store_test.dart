import 'dart:convert';

import 'package:conversion_cat/data/currencies.dart';
import 'package:conversion_cat/data/rates_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

String table(String date, {double eur = .9}) => jsonEncode({
  'date': date,
  'usd': {
    'usd': 1, 'eur': eur, 'gbp': .7, 'jpy': 150, //
    'xau': .0002, 'xag': .02, 'xpt': .001, 'xpd': .001,
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  RatesStore store(
    Future<http.Response> Function(http.Request) handler, {
    DateTime? now,
  }) => RatesStore(
    prefs,
    client: MockClient(handler),
    now: () => now ?? DateTime.utc(2030, 1, 2, 9),
  );
  Future<http.Response> down(http.Request _) async =>
      throw http.ClientException('offline');

  test('first launch with no internet has every listed currency', () async {
    final r = await store(down).load();
    expect(currencyNames.keys.where((c) => !r.has(c)), isEmpty);
  });

  test('download is saved and used by the next offline launch', () async {
    final s = store((_) async => http.Response(table('2030-01-02'), 200));
    final old = await s.load();
    expect(s.isDue(old), true);
    final fresh = await s.download(old);
    expect(s.isDue(fresh), false);
    expect((await store(down).load()).perUsd['eur'], .9);
  });

  test('falls back to the second source', () async {
    var calls = 0;
    final s = store(
      (_) async => ++calls == 1
          ? http.Response('nope', 500)
          : http.Response(table('2030-01-02'), 200),
    );
    expect((await s.download(await s.load())).perUsd['eur'], .9);
    expect(calls, 2);
  });

  test('failed and broken downloads keep the saved rates', () async {
    final good = store((_) async => http.Response(table('2030-01-01'), 200));
    await good.download(await good.load());
    for (final body in [
      '<html>login</html>',
      '{}',
      table('2030-01-02', eur: 0),
    ]) {
      final bad = store((_) async => http.Response(body, 200));
      await expectLater(bad.download(await bad.load()), throwsA(anything));
    }
    expect((await store(down).load()).date, DateTime.utc(2030, 1, 1));
  });

  test('waits an hour when today is not published yet', () async {
    final s = store((_) async => http.Response(table('2030-01-01'), 200));
    final r = await s.download(await s.load());
    expect(s.isDue(r), false);
    expect(store(down, now: DateTime.utc(2030, 1, 2, 10, 1)).isDue(r), true);
  });
}
