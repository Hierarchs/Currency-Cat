import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../logic/conversion.dart';
import '../logic/widget_deck.dart';
import 'app_state.dart';

/// The Android class that draws the widget.
const _provider = 'com.conversioncat.conversion_cat.ConverterWidget';

/// Whether this phone can have our widget at all.
bool get hasHomeWidget =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

String? _sent;

/// Hands the widget the current favorites, pins and rates. Used by the app and by
/// the daily background job.
Future<void> updateHomeWidget(AppState app) async {
  if (!hasHomeWidget) return;
  final deck = encodeDeck(
    app.favorites,
    app.rates,
    pinned: app.pinned,
    choice: app.choice,
  );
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

/// Something on the widget that opens the app.
sealed class WidgetTap {
  const WidgetTap();
}

class ConversionTap extends WidgetTap {
  const ConversionTap(this.conversion);
  final Conversion conversion;
}

class SettingsTap extends WidgetTap {
  const SettingsTap();
}

/// What the user tapped on the widget to open in the app, including the tap
/// that started it.
Stream<WidgetTap> homeWidgetTaps() => hasHomeWidget
    ? HomeWidget.launches(decodeWidgetTap)
          .handleError((Object e) => debugPrint('Widget tap not read: $e'))
    : const Stream.empty();

@visibleForTesting
WidgetTap? decodeWidgetTap(Uri uri) {
  if (uri.host == 'settings') return const SettingsTap();
  final c = Conversion.tryDecode(uri.queryParameters['c'] ?? '');
  return c == null ? null : ConversionTap(c);
}

/// Lets the home page offer the widget, until there is one.
Future<void> offerHomeWidget(AppState app) async {
  if (!hasHomeWidget) return;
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
