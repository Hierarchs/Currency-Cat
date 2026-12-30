import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/rates.dart';

/// Loads saved rates and downloads new ones. Used by both the app and the
/// daily background job, so it holds no state of its own.
class RatesStore {
  RatesStore(this.prefs, {http.Client? client, this.now = DateTime.now})
    : client = client ?? http.Client();

  final SharedPreferences prefs;
  final http.Client client;
  final DateTime Function() now;

  static const _ratesKey = 'rates', _checkedKey = 'rates_checked';
  static const _path = 'v1/currencies/usd.min.json';
  static final sources = [
    Uri.parse(
      'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/$_path',
    ),
    Uri.parse('https://latest.currency-api.pages.dev/$_path'),
  ];

  /// Saved rates, or the ones shipped with the app. Never needs internet.
  Future<Rates> load() async {
    final bundled = Rates.fromJson(
      jsonDecode(await rootBundle.loadString('assets/rates.json')),
    );
    final saved = _saved();
    return saved != null && !saved.date.isBefore(bundled.date)
        ? saved
        : bundled;
  }

  Rates? _saved() {
    try {
      final s = prefs.getString(_ratesKey);
      return s == null ? null : Rates.fromJson(jsonDecode(s));
    } on FormatException {
      return null;
    }
  }

  /// New rates come out once a day. If today's aren't published yet, wait an
  /// hour before asking again.
  bool isDue(Rates current) {
    final t = now().toUtc();
    if (!current.date.isBefore(DateTime.utc(t.year, t.month, t.day))) {
      return false;
    }
    final checked = prefs.getInt(_checkedKey);
    if (checked == null) return true;
    final since = t.millisecondsSinceEpoch - checked;
    return since < 0 || since >= Duration.millisecondsPerHour;
  }

  /// Downloads the latest rates and saves them. Throws if every source fails,
  /// leaving the saved rates untouched.
  Future<Rates> download(Rates current) async {
    Object? error;
    for (final url in sources) {
      try {
        final res = await client.get(url).timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) {
          throw http.ClientException('HTTP ${res.statusCode}', url);
        }
        final fresh = Rates.fromJson(jsonDecode(utf8.decode(res.bodyBytes)));
        await prefs.setInt(_checkedKey, now().toUtc().millisecondsSinceEpoch);
        if (fresh.date.isBefore(current.date)) return current;
        await prefs.setString(_ratesKey, jsonEncode(fresh.toJson()));
        return fresh;
      } catch (e) {
        error = e;
      }
    }
    throw error!;
  }
}
