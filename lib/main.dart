import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'data/app_state.dart';
import 'data/group_server.dart';
import 'data/group_store.dart';
import 'data/home_widget.dart';
import 'data/rates_store.dart';
import 'screens/shell.dart';
import 'theme.dart';

const _sendGroups = 'send-groups';

/// Runs in the background on Android, even when the app is closed.
@pragma('vm:entry-point')
void backgroundMain() {
  Workmanager().executeTask((task, _) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (task == _sendGroups) {
      final groups = GroupStore(prefs, onlineGroups);
      await groups.syncAll();
      return !groups.isOffline; // Android retries later.
    }
    final store = RatesStore(prefs);
    final current = await store.load();
    // After an update, the widget can't read what the last version gave it.
    await updateHomeWidget(AppState(prefs, store, current));
    if (!store.isDue(current)) return true;
    try {
      final rates = await store.download(current);
      await updateHomeWidget(AppState(prefs, store, rates));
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
      // New rates come once a day, but not at a fixed time. Nothing is
      // downloaded once today's are here.
      frequency: const Duration(hours: 4),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  } catch (e) {
    debugPrint('Daily update not scheduled: $e');
  }
}

/// What was added to a group without internet gets sent as soon as there is
/// some, even if the app isn't opened again.
Future<void> _sendGroupsLater(AppState state) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  if (!state.groups.isWaiting) return;
  try {
    await Workmanager().registerOneOffTask(
      _sendGroups,
      _sendGroups,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  } catch (e) {
    debugPrint('Sending groups later not scheduled: $e');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'DM Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    // Where characters.txt and ordinary.txt in assets/chinese come from.
    for (final name in ['OpenCC', 'jieba']) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/chinese/LICENSE-$name.txt'));
    }
  });
  final state = await AppState.create();
  runApp(ConversionCatApp(state, widgetTaps: homeWidgetTaps()));
  state.addListener(() => updateHomeWidget(state));
  unawaited(updateHomeWidget(state));
  // Coming back to the app may mean the widget was just added or removed.
  AppLifecycleListener(
    onResume: () => offerHomeWidget(state),
    onHide: () => _sendGroupsLater(state),
  );
  unawaited(offerHomeWidget(state));
  unawaited(_scheduleDailyUpdate());
}

class ConversionCatApp extends StatefulWidget {
  const ConversionCatApp(
    this.state, {
    super.key,
    this.widgetTaps = const Stream.empty(),
  });
  final AppState state;

  /// What to open, tapped on the phone's home screen widget.
  final Stream<WidgetTap> widgetTaps;
  @override
  State<ConversionCatApp> createState() => _ConversionCatAppState();
}

class _ConversionCatAppState extends State<ConversionCatApp> {
  late final AppLifecycleListener _lifecycle;
  late ThemeMode _theme = widget.state.theme;

  void _changed() {
    if (widget.state.theme == _theme) return;
    setState(() => _theme = widget.state.theme);
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: widget.state.refreshIfDue);
    widget.state.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.state.refreshIfDue(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.state.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: widget.state,
    child: MaterialApp(
      title: 'Conversion Cat',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: _theme,
      home: Shell(widgetTaps: widget.widgetTaps),
    ),
  );
}
