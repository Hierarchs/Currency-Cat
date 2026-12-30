import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/backup.dart';
import '../logic/conversion.dart';
import '../logic/folder.dart';
import '../logic/rates.dart';
import '../logic/recipe.dart';
import '../logic/split.dart';
import 'currencies.dart';
import 'files.dart';
import 'group_server.dart';
import 'group_store.dart';
import 'photos.dart';
import 'rates_store.dart';
import 'translator.dart';

/// Everything the screens share: current rates and the user's saved choices.
class AppState extends ChangeNotifier {
  AppState(
    this.prefs,
    this.store,
    this.rates, {
    TranslationEngine? engine,
    PhotoEngine? photos,
    FileEngine? files,
    GroupServer? groupServer,
  }) : translator = Translator(engine ?? GoogleEngine()),
       photos = photos ?? PhoneEngine(),
       files = files ?? const PhoneFiles(),
       groups = GroupStore(prefs, groupServer ?? onlineGroups) {
    groups.addListener(notifyListeners);
  }

  final SharedPreferences prefs;
  final RatesStore store;
  final Translator translator;
  final PhotoEngine photos;
  final FileEngine files;

  /// Friends who share costs.
  final GroupStore groups;
  Rates rates;
  bool updating = false;

  /// True when the last attempt to get new rates failed.
  bool offline = false;

  /// Asks the phone to add the home screen widget. Null when it can't, or when
  /// there already is one.
  Future<void> Function()? get addWidget => _addWidget;
  Future<void> Function()? _addWidget;
  set addWidget(Future<void> Function()? add) {
    if ((add == null) == (_addWidget == null)) return;
    _addWidget = add;
    notifyListeners();
  }

  static Future<AppState> create({
    RatesStore? store,
    TranslationEngine? engine,
    PhotoEngine? photos,
    FileEngine? files,
    GroupServer? groupServer,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final s = store ?? RatesStore(prefs);
    final app = AppState(
      prefs,
      s,
      await s.load(),
      engine: engine,
      photos: photos,
      files: files,
      groupServer: groupServer,
    );
    if (app.beforeRestore case final old?
        when DateTime.now().difference(old.date) > _keepOld) {
      await prefs.remove('before_restore');
    }
    return app;
  }

  /// Called on launch and whenever the app comes back to the front.
  Future<void> refreshIfDue() async {
    // The background jobs may have saved newer rates, or sent a group.
    await prefs.reload();
    groups.reload();
    rates = await store.load();
    notifyListeners();
    unawaited(groups.syncAll());
    if (store.isDue(rates)) await refresh();
  }

  Future<void> refresh() async {
    if (updating) return;
    updating = true;
    notifyListeners();
    try {
      rates = await store.download(rates);
      offline = false;
    } catch (_) {
      offline = true;
    }
    updating = false;
    notifyListeners();
  }

  List<String> get currencies =>
      currencyNames.keys.where(rates.has).toList(growable: false);

  List<String> get pinned =>
      (prefs.getStringList('pinned') ?? const ['USD', 'EUR', 'GBP', 'JPY'])
          .where((c) => currencyNames.containsKey(c) && rates.has(c))
          .toList();

  void togglePin(String code) {
    final p = pinned;
    p.contains(code) ? p.remove(code) : p.add(code);
    prefs.setStringList('pinned', p);
    notifyListeners();
  }

  /// Remembers a choice, such as the last currency used.
  String choice(String key, String fallback) =>
      prefs.getString('choice_$key') ?? fallback;

  void choose(String key, String value) {
    prefs.setString('choice_$key', value);
    notifyListeners();
  }

  /// Light, dark, or whatever the phone uses.
  ThemeMode get theme =>
      ThemeMode.values.asNameMap()[choice('theme', '')] ?? ThemeMode.system;
  set theme(ThemeMode mode) => choose('theme', mode.name);

  /// What the photo being taken is for. Outlives the app being closed while
  /// the camera is open.
  String? get photoUse => prefs.getString('photo_use');
  set photoUse(String? use) => use == null
      ? prefs.remove('photo_use')
      : prefs.setString('photo_use', use);

  String currencyChoice(String key, String fallback) {
    final c = choice(key, fallback);
    return currencyNames.containsKey(c) && rates.has(c) ? c : fallback;
  }

  List<Conversion> get favorites => [
    for (final s in prefs.getStringList('favorites') ?? const <String>[])
      ?Conversion.tryDecode(s),
  ];

  set favorites(List<Conversion> list) {
    prefs.setStringList('favorites', [for (final c in list) c.encode()]);
    notifyListeners();
  }

  /// Most recently used first.
  List<Folder> get folders => [
    for (final s in prefs.getStringList('folders') ?? const <String>[])
      ?Folder.tryDecode(s),
  ];

  set folders(List<Folder> list) {
    prefs.setStringList('folders', [for (final f in list) f.encode()]);
    notifyListeners();
  }

  /// Replaces the folder with the same id and moves it to the front, or adds
  /// it if it's new.
  void putFolder(Folder folder) =>
      folders = [folder, ...folders.where((f) => f.id != folder.id)];

  int _lastId = 0;

  /// Unique even for things made in the same instant.
  int newId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return _lastId = now > _lastId ? now : _lastId + 1;
  }

  SavedConversion snapshot(Conversion c, {String note = ''}) =>
      SavedConversion.now(
        c,
        rates,
        id: newId(),
        date: DateTime.now(),
        note: note,
      );

  /// What the user has been converting lately, newest first.
  List<SavedConversion> get recents {
    final s = prefs.getString('recents');
    if (s == null) return [];
    return [
      for (final m in jsonDecode(s) as List) ?SavedConversion.tryFromJson(m),
    ];
  }

  set recents(List<SavedConversion> list) {
    prefs.setString(
      'recents',
      jsonEncode([for (final s in list.take(_maxRecents)) s.toJson()]),
    );
    notifyListeners();
  }

  static const _maxRecents = 100;

  /// Remembers a conversion the user has settled on. If they pause and then
  /// carry on typing, the later amount replaces the earlier one.
  void remember(Conversion c) {
    final list = recents;
    if (list.isNotEmpty) {
      final last = list.first, l = last.conversion;
      if (l == c) return;
      final stillTyping =
          DateTime.now().difference(last.date) < const Duration(seconds: 10) &&
          l.kind == c.kind &&
          l.from == c.from &&
          l.to == c.to &&
          l.of == c.of &&
          (c.amountText.startsWith(l.amountText) ||
              l.amountText.startsWith(c.amountText));
      if (stillTyping) list.removeAt(0);
    }
    recents = [snapshot(c), ...list];
  }

  /// Saved bill splits, newest first.
  List<BillSplit> get splits => [
    for (final s in prefs.getStringList('splits') ?? const <String>[])
      ?BillSplit.tryDecode(s),
  ];

  set splits(List<BillSplit> list) {
    prefs.setStringList('splits', [for (final s in list) s.encode()]);
    notifyListeners();
  }

  /// Adds a split, or replaces the one with the same id and updates its share
  /// in any folder it was filed in.
  void putSplit(BillSplit split) {
    final list = splits;
    final at = list.indexWhere((s) => s.id == split.id);
    if (at < 0) {
      splits = [split, ...list];
      return;
    }
    final before = list[at];
    splits = list..[at] = split;
    folders = [
      for (final f in folders)
        f.copyWith(
          items: [
            for (final s in f.items)
              s.afterEdit(before, split, rates).withCurrency(f.currency, rates),
          ],
        ),
    ];
  }

  List<RecipeLine> get recipe {
    final s = prefs.getString('recipe');
    if (s == null) return [];
    return [for (final m in jsonDecode(s) as List) ?RecipeLine.tryFromJson(m)];
  }

  set recipe(List<RecipeLine> lines) {
    prefs.setString('recipe', jsonEncode([for (final l in lines) l.toJson()]));
    notifyListeners();
  }

  /// Everything worth keeping, as it is now.
  Backup backUp() => Backup(
    date: DateTime.now(),
    favorites: favorites,
    folders: folders,
    splits: splits,
    groups: groups.all,
    recents: recents,
    recipe: recipe,
    pinned: prefs.getStringList('pinned'),
    choices: {
      for (final key in prefs.getKeys())
        if (key.startsWith('choice_'))
          key.substring('choice_'.length): ?prefs.getString(key),
    },
  );

  /// When a backup was last saved to a file, or null for never.
  DateTime? get lastBackup =>
      DateTime.tryParse(prefs.getString('last_backup') ?? '');

  set lastBackup(DateTime? date) {
    prefs.setString('last_backup', date!.toIso8601String());
    notifyListeners();
  }

  /// What was here before the last restore, in case that was a mistake.
  Backup? get beforeRestore {
    final s = prefs.getString('before_restore');
    if (s == null) return null;
    try {
      return Backup.decode(s);
    } on BackupException {
      return null;
    }
  }

  static const _keepOld = Duration(days: 30);

  /// Makes the app hold exactly what's in [backup]. What was there is kept in
  /// [beforeRestore].
  Future<void> restore(Backup backup) async {
    // First, so that nothing is lost if the phone dies halfway.
    await prefs.setString('before_restore', backUp().encode());
    for (final key in prefs.getKeys()) {
      if (key.startsWith('choice_')) await prefs.remove(key);
    }
    for (final e in backup.choices.entries) {
      await prefs.setString('choice_${e.key}', e.value);
    }
    switch (backup.pinned) {
      case null:
        await prefs.remove('pinned');
      case final pinned:
        await prefs.setStringList('pinned', pinned);
    }
    favorites = backup.favorites;
    folders = backup.folders;
    splits = backup.splits;
    groups.all = backup.groups;
    unawaited(groups.syncAll());
    recents = backup.recents;
    recipe = backup.recipe;
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  /// Without rebuilding when it changes, for use outside of build.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
