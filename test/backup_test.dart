import 'dart:convert';
import 'dart:math';

import 'package:conversion_cat/data/app_state.dart';
import 'package:conversion_cat/data/files.dart';
import 'package:conversion_cat/data/rates_store.dart';
import 'package:conversion_cat/logic/backup.dart';
import 'package:conversion_cat/logic/conversion.dart';
import 'package:conversion_cat/logic/folder.dart';
import 'package:conversion_cat/logic/group.dart';
import 'package:conversion_cat/logic/rates.dart';
import 'package:conversion_cat/logic/recipe.dart';
import 'package:conversion_cat/logic/split.dart';
import 'package:conversion_cat/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_test.dart' show open;

final today = Rates(DateTime.utc(2026, 12, 27), {
  'usd': 1,
  'eur': .8,
  'jpy': 150,
  'gbp': .7,
});

SavedConversion yen(int id, double amount, {int day = 1, String note = ''}) =>
    SavedConversion.now(
      Conversion(Kind.currency, amount, 'JPY', 'USD'),
      today,
      id: id,
      date: DateTime(2026, 11, day),
      note: note,
    );

BillSplit bill(int id, double amount, {String title = 'Ramen', int day = 1}) =>
    BillSplit(
      id: id,
      title: title,
      date: DateTime(2026, 11, day),
      currency: 'JPY',
      bill: amount,
      tipPercent: 10,
      people: const [SplitPerson('You'), SplitPerson('Zoë 🐱')],
    );

Folder folder(int id, String name, List<SavedConversion> items) =>
    Folder(id: id, name: name, currency: 'USD', items: items);

const cups = Conversion(Kind.baking, 2, 'cup', 'g', of: 'Butter');
const dollars = Conversion(Kind.currency, 100, 'USD', 'EUR');
const kilos = Conversion(Kind.weight, 5, 'kg', 'lb');

/// A bit of everything.
Group flat({String name = 'Flat', int id = 41}) => Group(
  id: id,
  name: name,
  currency: 'USD',
  created: DateTime(2026, 11),
  me: 'pM',
  people: const {
    'pM': GroupPerson('pM', 'Maya', hasPhone: true),
    'pK': GroupPerson('pK', 'Kai'),
  },
  spends: {
    's1': GroupSpend(
      id: 's1',
      title: 'Rent',
      payer: 'pK',
      cents: 90000,
      currency: 'USD',
      date: DateTime(2026, 12),
      shares: const {'pM': 45000, 'pK': 45000},
      by: 'pK',
    ),
  },
  comments: {
    'c1': GroupComment(
      id: 'c1',
      spend: 's1',
      by: 'pK',
      text: 'For\nDecember 🏠',
      date: DateTime(2026, 12, 2),
    ),
  },
  code: 'KX7P3MQRT',
  wasOnline: true,
);

Backup full() => Backup(
  date: DateTime(2026, 12, 27, 14, 20),
  favorites: const [dollars, kilos],
  folders: [
    folder(1, 'Japan “2026”\n🍜', [
      yen(11, 3000, note: 'Tea'),
      SavedConversion.ofSplit(bill(21, 9000), 0, 'USD', today, id: 12),
    ]),
  ],
  splits: [bill(21, 9000)],
  groups: [flat()],
  recents: [yen(31, 500, day: 3), yen(32, 700, day: 2)],
  recipe: const [RecipeLine('Butter', 250, 'g')],
  pinned: const ['JPY', 'USD'],
  choices: const {'from': 'JPY', 'to': 'USD', 'baking_system': 'metric'},
);

/// Without the date, which is always different.
String contents(Backup b) =>
    jsonEncode((jsonDecode(b.encode()) as Map)..remove('date'));

class FakeFiles implements FileEngine {
  String? toOpen, savedName, savedText;
  bool backsOut = false, broken = false;

  @override
  Future<bool> save(String name, String text) async {
    if (broken) throw Exception('disk full');
    if (backsOut) return false;
    savedName = name;
    savedText = text;
    return true;
  }

  @override
  Future<String?> open() async {
    if (broken) throw Exception('no such file');
    return backsOut ? null : toOpen;
  }
}

Future<AppState> state(Backup? start, {FileEngine? files}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final app = AppState(
    prefs,
    RatesStore(
      prefs,
      client: MockClient((_) async => throw http.ClientException('offline')),
      now: () => DateTime.utc(2030),
    ),
    today,
    files: files,
  );
  if (start != null) {
    await app.restore(start);
    await prefs.remove('before_restore');
  }
  return app;
}

Future<void> openBackup(WidgetTester t) async {
  await open(t, 'Settings');
  final row = find.text('Backup and restore');
  await t.scrollUntilVisible(
    row,
    100,
    scrollable: find.byType(Scrollable).hitTestable().last,
  );
  await t.pumpAndSettle();
  await t.tap(row);
  await t.pumpAndSettle();
}

void main() {
  group('the file', () {
    test('brings back exactly what was saved', () {
      final b = Backup.decode(full().encode());
      expect(b.encode(), full().encode());
      expect(b.date, DateTime(2026, 12, 27, 14, 20));
      expect(b.unreadable, 0);
      expect(b.folders.single.items.first.note, 'Tea');
      expect(b.folders.single.spent, full().folders.single.spent);
      expect(b.splits.single.shares, bill(21, 9000).shares);
      expect(b.groups.single.myBalance, -45000);
      expect(b.groups.single.unread, 1);
    });

    test('says it is for Conversion Cat, and what format it is', () {
      // Older backups must keep working: only ever add to this.
      final m = jsonDecode(full().encode()) as Map;
      expect(m['app'], 'Conversion Cat');
      expect(m['format'], 1);
      expect(m.keys, [
        'app', 'format', 'date', 'favorites', 'folders', 'splits', //
        'groups', 'recents', 'recipe', 'pinned', 'choices',
      ]);
    });

    test('still opens a file made by version 1.9', () {
      const file = '''
{"app":"Conversion Cat","format":1,"date":"2026-12-27T14:20:00.000Z",
"favorites":[{"kind":"currency","amount":100.0,"from":"USD","to":"EUR","of":"","karat":24,"system":"us"}],
"folders":[{"id":1,"name":"Japan","currency":"USD","items":[{"id":11,
"conversion":"{\\"kind\\":\\"currency\\",\\"amount\\":3000.0,\\"from\\":\\"JPY\\",\\"to\\":\\"USD\\",\\"of\\":\\"\\",\\"karat\\":24,\\"system\\":\\"us\\"}",
"date":"2026-11-01T00:00:00.000","rates":{"date":"2026-12-27T00:00:00.000Z","usd":{"usd":1.0,"jpy":150.0}},"note":"Tea"}]}],
"splits":[{"id":21,"title":"Ramen","date":"2026-11-01T00:00:00.000","currency":"JPY","bill":9000.0,"tax":0.0,"tip":10.0,"mode":"equal","people":[{"name":"You","value":0.0}]}],
"recents":[],"recipe":[{"name":"Butter","amount":250,"unit":"g"}],"pinned":["JPY"],"choices":{"from":"JPY"}}''';
      final b = Backup.decode(file);
      expect(b.unreadable, 0);
      expect(b.favorites, [dollars]);
      expect(b.folders.single.spentText, '20.00 USD');
      expect(b.splits.single.total, 9900);
      expect(b.recipe.single.amount, 250);
    });

    BackupProblem? problem(String file) {
      try {
        Backup.decode(file);
        return null;
      } on BackupException catch (e) {
        return e.problem;
      }
    }

    test('refuses anything else', () {
      for (final file in [
        '', ' ', 'hello', '[]', 'null', '5', '{}', '{"app":"Other"}', //
        '{"app":"Conversion Cat"}', '{"app":"Conversion Cat","format":1}',
        '{"app":"Conversion Cat","format":"1","date":"2026-12-27"}',
        '{"app":"Conversion Cat","format":1,"date":"soon"}',
      ]) {
        expect(problem(file), BackupProblem.unreadable, reason: file);
      }
    });

    test('refuses a file that was cut short, wherever that happened', () {
      final file = full().encode();
      for (var n = 0; n < file.length; n++) {
        expect(problem(file.substring(0, n)), BackupProblem.unreadable);
      }
      expect(problem(file), null);
      expect(problem('\uFEFF$file\n'), null, reason: 'a text editor did this');
    });

    test('says when the app is too old for it', () {
      final m = jsonDecode(full().encode()) as Map;
      expect(problem(jsonEncode({...m, 'format': 2})), BackupProblem.tooNew);
      expect(problem(jsonEncode({...m, 'extra': 1})), null);
    });

    test('leaves out only what it cannot read, and counts it', () {
      final m = jsonDecode(full().encode()) as Map<String, dynamic>;
      (m['favorites'] as List).addAll([
        {'kind': 'time travel'},
        null,
      ]);
      ((m['folders'] as List).first['items'] as List).add({'id': 'x'});
      (m['folders'] as List).add('nope');
      (m['recipe'] as List).add({'name': 'Salt'});
      (m['choices'] as Map)['volume_to'] = 7;
      m['recents'] = 'gone';
      final b = Backup.decode(jsonEncode(m));
      expect(b.unreadable, 5);
      expect(b.favorites, [dollars, kilos]);
      expect(b.folders.single.items.length, 2);
      expect(b.recipe.length, 1);
      expect(b.recents, isEmpty);
      expect(b.choices, full().choices);
    });

    test('never crashes on a damaged file', () {
      final file = full().encode();
      final r = Random(7);
      for (var i = 0; i < 4000; i++) {
        final chars = file.split('');
        for (var k = 0; k <= r.nextInt(4); k++) {
          chars[r.nextInt(chars.length)] = '0"{}[],:-a \n'[r.nextInt(12)];
        }
        problem(chars.join()); // Throws anything but a BackupException.
      }
    });
  });

  group('groups', () {
    test('what others changed since the backup counts', () {
      final then = flat();
      final waiting = then.withPerson(const GroupPerson('pK', 'Kay'));
      expect(waiting.unsent, isNotEmpty);
      final back = Backup.decode(
        Backup(date: DateTime(2026), groups: [waiting]).encode(),
      ).groups.single;
      expect(back.unsent, isEmpty);
      expect(back.code, then.code);
    });

    test('the same group on two phones stays one', () {
      final mine = Backup(
        date: DateTime(2026),
        groups: [flat(name: 'Home')],
      );
      final theirs = Backup(
        date: DateTime(2026),
        groups: [
          flat(id: 77),
          flat(id: 78, name: 'Trip').withCode(null),
        ],
      );
      final both = mine.adding(theirs, today).groups;
      expect(both.map((g) => g.name), ['Home', 'Trip']);
    });
  });

  group('adding to what is there', () {
    test('keeps mine and brings in the rest, once', () {
      final mine = Backup(
        date: DateTime(2026, 12, 28),
        favorites: const [cups, dollars],
        folders: [
          folder(1, 'Japan', [yen(13, 100, day: 9), yen(11, 3000)]),
          folder(2, 'Baking', []),
        ],
        splits: [
          bill(22, 50, day: 8),
          bill(21, 8000, title: 'Changed'),
        ],
        recents: [yen(33, 1, day: 5), yen(32, 700, day: 2)],
        pinned: const ['GBP', 'USD'],
        choices: const {'from': 'GBP'},
      );
      final b = mine.adding(full(), today);
      expect(b.favorites, [cups, dollars, kilos]);
      expect(b.folders.map((f) => f.name), ['Japan', 'Baking']);
      expect(b.folders.first.items.first.id, 13, reason: 'newest first');
      expect(b.folders.first.items.map((s) => s.id).toSet(), {13, 11, 12});
      expect(b.splits.map((s) => s.title), ['Ramen', 'Changed']);
      expect(b.recents.map((s) => s.id), [33, 31, 32]);
      expect(b.recipe.single.name, 'Butter');
      expect(b.pinned, ['GBP', 'USD', 'JPY']);
      expect(b.choices, {
        'from': 'GBP',
        'to': 'USD',
        'baking_system': 'metric',
      });
    });

    test('a bill in the same folder on both phones counts once', () {
      final share = SavedConversion.ofSplit(
        bill(21, 9000),
        1,
        'USD',
        today,
        id: 99,
      );
      final mine = Backup(
        date: DateTime(2026),
        folders: [
          folder(1, 'Japan', [share]),
        ],
      );
      final items = mine.adding(full(), today).folders.single.items;
      expect(items.map((s) => s.id).toSet(), {99, 11});
    });

    test('the same backup twice changes nothing', () {
      final once = Backup(date: DateTime(2026)).adding(full(), today);
      expect(contents(once), contents(full()));
      expect(contents(once.adding(full(), today)), contents(once));
    });
  });

  group('restoring', () {
    test('makes the phone match the backup, and can be put back', () async {
      final app = await state(null);
      app.favorites = [cups];
      app.choose('distance_from', 'mi');
      app.togglePin('GBP');
      final before = contents(app.backUp());

      await app.restore(full());
      expect(contents(app.backUp()), contents(full()));
      expect(app.choice('distance_from', 'none'), 'none');
      expect(app.pinned, ['JPY', 'USD']);

      expect(contents(app.beforeRestore!), before);
      await app.restore(app.beforeRestore!);
      expect(contents(app.backUp()), before);
      // And forward again, so neither side is ever lost.
      expect(contents(app.beforeRestore!), contents(full()));
    });

    test('is still there after the app restarts', () async {
      final app = await state(full());
      await app.restore(Backup(date: DateTime.now()));
      final prefs = await SharedPreferences.getInstance();
      final again = AppState(prefs, app.store, today);
      expect(again.backUp().isEmpty, true);
      expect(contents(again.beforeRestore!), contents(full()));
    });

    test('does not touch rates or the date of the last backup', () async {
      final app = await state(null);
      await app.prefs.setString('rates', 'x');
      app.lastBackup = DateTime(2026, 12, 1);
      await app.restore(full());
      expect(app.prefs.getString('rates'), 'x');
      expect(app.lastBackup, DateTime(2026, 12, 1));
    });

    TestWidgetsFlutterBinding.ensureInitialized();
    test('what was there before is let go after 30 days', () async {
      for (final (days, kept) in [(29, true), (31, false)]) {
        final old = DateTime.now().subtract(Duration(days: days));
        SharedPreferences.setMockInitialValues({
          'before_restore': Backup(date: old, favorites: const [cups]).encode(),
        });
        final app = await AppState.create();
        expect(app.beforeRestore != null, kept, reason: '$days days');
      }
    });
  });

  group('the page', () {
    late FakeFiles files;
    Future<AppState> show(
      WidgetTester t,
      Backup? start, {
      double textScale = 1,
    }) async {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      files = FakeFiles();
      final app = (await t.runAsync(() => state(start, files: files)))!;
      await t.pumpWidget(ConversionCatApp(app));
      for (var i = 0; i < 5; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await t.pump();
      }
      await t.pumpAndSettle();
      return app;
    }

    /// Scrolls the page or sheet on top until it shows, then taps it.
    Future<void> press(WidgetTester t, String label) async {
      await t.scrollUntilVisible(
        find.text(label),
        120,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .hitTestable()
            .last,
      );
      await t.pumpAndSettle();
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    testWidgets('saves a file and remembers when', (t) async {
      final app = await show(t, full());
      await openBackup(t);
      expect(find.text('Not saved yet'), findsOneWidget);
      await t.tap(find.text('Save a backup'));
      await t.pumpAndSettle();
      expect(
        files.savedName,
        matches(r'^conversion-cat-\d{4}-\d\d-\d\d.json$'),
      );
      expect(contents(Backup.decode(files.savedText!)), contents(full()));
      expect(find.text('Backup saved'), findsOneWidget);
      expect(find.textContaining('Last saved'), findsOneWidget);
      expect(app.lastBackup, isNotNull);
    });

    testWidgets('backing out or a full disk is not a backup', (t) async {
      final app = await show(t, full());
      await openBackup(t);
      files.backsOut = true;
      await t.tap(find.text('Save a backup'));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      files
        ..backsOut = false
        ..broken = true;
      await t.tap(find.text('Save a backup'));
      await t.pumpAndSettle();
      expect(find.text("Couldn't save the backup"), findsOneWidget);
      expect(app.lastBackup, null);
      expect(find.text('Not saved yet'), findsOneWidget);
    });

    testWidgets('restores on a new phone, from the home page', (t) async {
      final app = await show(t, null);
      await press(t, 'New phone? Restore a backup');
      // Nothing to save yet.
      await t.tap(find.text('Save a backup'));
      await t.pumpAndSettle();
      expect(files.savedText, null);

      files.toOpen = full().encode();
      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      expect(find.text('Restore this backup?'), findsOneWidget);
      expect(find.textContaining('14:20'), findsOneWidget);
      expect(find.text("Replace what's on this phone"), findsNothing);
      await t.tap(find.text('Restore'));
      await t.pumpAndSettle();
      expect(find.text('Backup restored'), findsOneWidget);
      expect(contents(app.backUp()), contents(full()));
      // There was nothing here before, so there's nothing to put back.
      expect(find.text('Put it back'), findsNothing);
      await open(t, 'Folders');
      expect(find.textContaining('Japan'), findsOneWidget);
    });

    testWidgets('adds, replaces and puts back', (t) async {
      final app = await show(
        t,
        Backup(date: DateTime(2026), favorites: const [cups]),
      );
      files.toOpen = full().encode();
      await openBackup(t);
      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      await press(t, "Add to what's on this phone");
      expect(app.favorites, [cups, dollars, kilos]);

      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      await press(t, "Replace what's on this phone");
      expect(app.favorites, [dollars, kilos]);

      await press(t, 'Put it back');
      expect(app.favorites, [cups, dollars, kilos]);
    });

    testWidgets('changing your mind changes nothing', (t) async {
      final app = await show(t, full());
      final before = contents(app.backUp());
      await openBackup(t);
      files.toOpen = Backup(date: DateTime(2026)).encode();
      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      await t.tapAt(const Offset(180, 20));
      await t.pumpAndSettle();
      expect(find.text('Restore this backup?'), findsNothing);
      expect(contents(app.backUp()), before);
      expect(app.beforeRestore, null);
      // And the buttons work again.
      files.backsOut = true;
      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('explains files it cannot use', (t) async {
      final app = await show(t, full());
      final before = contents(app.backUp());
      await openBackup(t);
      final m = jsonDecode(full().encode()) as Map;
      for (final (file, message) in [
        ('a photo', "That isn't a Conversion Cat backup"),
        (jsonEncode({...m, 'format': 9}), 'newer version of the app'),
      ]) {
        files.toOpen = file;
        await t.tap(find.text('Restore a backup'));
        await t.pumpAndSettle();
        expect(find.textContaining(message), findsOneWidget);
      }
      files.broken = true;
      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      expect(find.text("Couldn't open that file"), findsOneWidget);
      expect(contents(app.backUp()), before);
    });

    testWidgets('other pages start over with what was restored', (t) async {
      await show(t, Backup(date: DateTime(2026), favorites: const [cups]));
      await open(t, 'Ingredients');
      await open(t, 'Currency');
      // The two that are chosen. Yen is also pinned, further down.
      expect(find.textContaining('USD · US Dollar'), findsOneWidget);
      expect(find.textContaining('JPY · '), findsNothing);
      await openBackup(t);
      files.toOpen = full().encode();
      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      await press(t, "Replace what's on this phone");
      await open(t, 'Currency');
      expect(find.textContaining('JPY · '), findsOneWidget);
    });

    testWidgets('fits a small screen with large text', (t) async {
      await show(t, full(), textScale: 1.8);
      await openBackup(t);
      files.toOpen = full().encode();
      await press(t, 'Restore a backup');
      await press(t, "Add to what's on this phone");
      await press(t, 'Put it back');
      expect(t.takeException(), null);
    });
  });
}
