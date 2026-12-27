import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../logic/conversion.dart';
import '../logic/widget_deck.dart';
import 'app_state.dart';

/// The Android class that draws the widget.
const _provider = 'com.conversioncat.conversion_cat.ConverterWidget';

bool get _hasWidget =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

String? _sent;

/// Hands the widget the current favorites and rates. Used by the app and by
/// the daily background job.
Future<void> updateHomeWidget(AppState app) async {
  if (!_hasWidget) return;
  final deck = encodeDeck(app.favorites, app.rates);
  if (deck == _sent) return;
  _sent = deck;
  try {
    await HomeWidget.saveWidgetData('deck', deck);
    await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
  } catch (e) {
    _sent = null;
    debugPrint('Widget not updated: $e');
  }
}

/// Conversions the user tapped on the widget to open in the app, including the
/// one that started it.
Stream<Conversion> homeWidgetTaps() => _hasWidget
    ? HomeWidget.launches(decodeWidgetTap)
          .handleError((Object e) => debugPrint('Widget tap not read: $e'))
    : const Stream.empty();

@visibleForTesting
Conversion? decodeWidgetTap(Uri uri) {
  final c = uri.queryParameters['c'];
  return c == null ? null : Conversion.tryDecode(c);
}

/// Lets the home page offer the widget, until there is one.
Future<void> offerHomeWidget(AppState app) async {
  if (!_hasWidget) return;
  try {
    final offer =
        await HomeWidget.isRequestPinWidgetSupported() == true &&
        (await HomeWidget.getInstalledWidgets()).isEmpty;
    app.addWidget = offer
        ? () => HomeWidget.requestPinWidget(qualifiedAndroidName: _provider)
        : null;
  } catch (e) {
    debugPrint('Widget not offered: $e');
  }
}
