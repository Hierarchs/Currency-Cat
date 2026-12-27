import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'data/app_state.dart';
import 'data/rates_store.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

/// Runs in the background on Android, even when the app is closed.
@pragma('vm:entry-point')
void backgroundMain() {
  Workmanager().executeTask((task, _) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final store = RatesStore(prefs);
    final current = await store.load();
    if (!store.isDue(current)) return true;
    try {
      await store.download(current);
      return true;
    } catch (_) {
      return false; // Android retries later.
    }
  });
}

Future<void> _scheduleDailyUpdate() async {
  // iOS needs extra native setup, so there the rates update on opening.
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await Workmanager().initialize(backgroundMain);
    await Workmanager().registerPeriodicTask(
      'daily-rates',
      'daily-rates',
      frequency: const Duration(hours: 24),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (e) {
    debugPrint('Daily update not scheduled: $e');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Nunito',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final state = await AppState.create();
  runApp(ConversionCatApp(state));
  unawaited(_scheduleDailyUpdate());
}

class ConversionCatApp extends StatefulWidget {
  const ConversionCatApp(this.state, {super.key});
  final AppState state;
  @override
  State<ConversionCatApp> createState() => _ConversionCatAppState();
}

class _ConversionCatAppState extends State<ConversionCatApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: widget.state.refreshIfDue);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.state.refreshIfDue(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: widget.state,
    child: MaterialApp(
      title: 'Conversion Cat',
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      home: const HomeScreen(),
    ),
  );
}
