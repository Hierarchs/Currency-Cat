import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:conversion_cat/data/app_state.dart';
import 'package:conversion_cat/data/group_server.dart';
import 'package:conversion_cat/data/group_store.dart';
import 'package:conversion_cat/data/rates_store.dart';
import 'package:conversion_cat/logic/group.dart';
import 'package:conversion_cat/main.dart';
import 'package:conversion_cat/screens/groups_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:conversion_cat/widgets/menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps groups the way Firebase does.
class FakeServer implements GroupServer {
  final groups = <String, Map<String, dynamic>>{};
  final _watching = <String, StreamController<void>>{};
  bool online = true, refuses = false;
  int sent = 0;

  void _check() {
    if (!online) throw http.ClientException('offline');
    if (refuses) throw const RefusedException(401);
  }

  @override
  Future<Map<String, dynamic>?> get(String code) async {
    _check();
    final g = groups[code];
    return g == null ? null : jsonDecode(jsonEncode(g));
  }

  @override
  Future<void> send(String code, Map<String, Object> parts) async {
    _check();
    sent++;
    final g = groups[code] ??= {};
    for (final e in parts.entries) {
      final path = e.key.split('/');
      final Map<String, dynamic> into = path.length == 1
          ? g
          : g[path.first] ??= <String, dynamic>{};
      into[path.last] = jsonDecode(jsonEncode(e.value));
    }
    _watching[code]?.add(null);
  }

  @override
  Future<void> delete(String code) async {
    _check();
    groups.remove(code);
    _watching[code]?.add(null);
  }

  int get listeners => _watching.values.where((c) => c.hasListener).length;

  @override
  Stream<void> changes(String code) async* {
    _check();
    yield null;
    yield* (_watching[code] ??= StreamController.broadcast()).stream;
  }

  /// Everyone who's watching loses their connection.
  void hangUp() {
    for (final c in _watching.values) {
      c.close();
    }
    _watching.clear();
  }
}

const _maya = GroupPerson('pM', 'Maya', hasPhone: true);
const _kai = GroupPerson('pK', 'Kai');

Group _trip({String? code, String currency = 'USD', String name = 'Trip'}) =>
    Group(
      id: 1,
      name: name,
      currency: currency,
      created: DateTime(2026, 12, 1),
      me: _maya.id,
      people: {_maya.id: _maya, _kai.id: _kai},
      code: code,
    );

GroupSpend _dinner({int cents = 6000, String id = 's1', String? title}) =>
    GroupSpend(
      id: id,
      title: title ?? 'Dinner',
      payer: _maya.id,
      cents: cents,
      currency: 'USD',
      date: DateTime(2026, 12, 20),
      shares: {_maya.id: cents - cents ~/ 2, _kai.id: cents ~/ 2},
      by: _maya.id,
    );

Future<AppState> launch(
  WidgetTester t, {
  GroupServer? server,
  List<Group> groups = const [],
  Size size = const Size(360, 740),
  double textScale = 1,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({
    'groups': [for (final g in groups) g.encode()],
  });
  final app = (await t.runAsync(
    () async => AppState.create(
      groupServer: server,
      store: RatesStore(
        await SharedPreferences.getInstance(),
        client: MockClient((_) => throw http.ClientException('offline')),
      ),
    ),
  ))!;
  await t.pumpWidget(ConversionCatApp(app));
  for (var i = 0; i < 5; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump();
  }
  await t.pumpAndSettle();
  await t.tap(find.byTooltip('Menu'));
  await t.pumpAndSettle();
  final item = find.descendant(
    of: find.byType(MenuPanel),
    matching: find.text('Groups'),
  );
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
  return app;
}

final _page = find
    .descendant(
      of: find.byType(GroupsScreen),
      matching: find.byType(Scrollable),
    )
    .first;

final _sheet = find
    .descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable))
    .first;

Future<void> tapOn(WidgetTester t, Finder what, {Finder? within}) async {
  await t.scrollUntilVisible(what, 120, scrollable: within ?? _page);
  await t.ensureVisible(what);
  await t.pumpAndSettle();
  await t.tap(what);
  await t.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

/// The box for how much of it was for [name].
Finder amountOf(String name) => find.descendant(
  of: find.ancestor(of: find.text(name), matching: find.byType(MergeSemantics)),
  matching: find.byType(TextField),
);

const _arrow = Icons.arrow_upward_rounded;

/// Someone else's phone, in the same group.
Future<void> _elsewhere(
  FakeServer server,
  String code,
  Group Function(Group) change,
) async {
  final before = Group.tryFromOnline(5, code, await server.get(code))!;
  final after = change(before.copyWith(me: _kai.id));
  await server.send(code, {
    for (final path in after.unsent) path: after.part(path),
  });
}

void main() {
  const code = 'KX7P3MQRT';

  testWidgets('make a group, add people and spending, settle up', (t) async {
    final app = await launch(t);
    expect(find.textContaining('who owes whom'), findsOneWidget);
    // Nowhere to share it, so nothing about sharing.
    expect(find.text('Join'), findsNothing);
    await t.tap(find.text('New group'));
    await t.pumpAndSettle();
    await t.enterText(field('Name'), 'Japan trip');
    await t.enterText(field('Your name'), 'Maya');
    await t.pump();
    await t.tap(find.text('Create'));
    await t.pumpAndSettle();
    expect(find.text('Japan trip'), findsOneWidget);
    expect(find.text('Invite friends'), findsNothing);

    for (final name in ['Kai', 'Noor']) {
      await tapOn(t, find.text('Add someone'));
      await t.enterText(field('Name'), name);
      await t.pump();
      await t.tap(find.text('Add'));
      await t.pumpAndSettle();
    }
    await t.drag(_page, const Offset(0, 2000));
    await t.pumpAndSettle();
    await tapOn(t, find.text('Add spending'));
    await t.enterText(find.byType(TextField).first, '90');
    await t.pump();
    expect(find.text('30.00 USD each.'), findsOneWidget);
    await t.enterText(field('What was it? (optional)'), 'Dinner');
    await tapOn(t, find.widgetWithText(ChoiceChip, 'Kai'), within: _sheet);
    await tapOn(t, find.widgetWithText(FilledButton, 'Add'), within: _sheet);
    expect(find.text('You owe 30.00 USD'), findsOneWidget);

    final g = app.groups.all.single;
    expect(g.live.single.title, 'Dinner');
    expect(g.debts, hasLength(2));
    await t.scrollUntilVisible(
      find.text('You pay Kai'),
      100,
      scrollable: _page,
    );
    expect(find.text('Noor pays Kai'), findsOneWidget);
    // The row fills its card, so the button is on the right.
    final row = find.ancestor(
      of: find.text('You pay Kai'),
      matching: find.byType(Wrap),
    );
    final screen = t.getSize(find.byType(MaterialApp)).width;
    expect(t.getSize(row).width, greaterThan(screen - 90));
    await tapOn(t, find.text('Mark as paid').last);
    expect(find.text('Noor pays Kai'), findsNothing);
    expect(find.text('Marked as paid'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(find.text('Noor pays Kai'), findsOneWidget);
    expect(app.groups.all.single.total, 9000);
    expect(t.takeException(), isNull);
  });

  testWidgets('names full of emoji are still there after a restart', (t) async {
    final app = await launch(t);
    await t.tap(find.text('New group'));
    await t.pumpAndSettle();
    await t.enterText(field('Name'), '🏖️' * 60);
    await t.enterText(field('Your name'), '🐱' * 60);
    await t.pump();
    await t.tap(find.text('Create'));
    await t.pumpAndSettle();
    await tapOn(t, find.text('Add someone'));
    await t.enterText(field('Name'), '👨‍👩‍👧‍👦' * 60);
    await t.pump();
    await t.tap(find.text('Add'));
    await t.pumpAndSettle();
    await t.drag(_page, const Offset(0, 2000));
    await t.pumpAndSettle();
    await tapOn(t, find.text('Add spending'));
    await t.enterText(find.byType(TextField).first, '9');
    await t.enterText(field('What was it? (optional)'), '🍜' * 80);
    await tapOn(t, find.widgetWithText(FilledButton, 'Add'), within: _sheet);
    app.groups.reload();
    final g = app.groups.all.single;
    expect(g.people, hasLength(2));
    expect(g.live, hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('split by amount', (t) async {
    final app = await launch(t, groups: [_trip()]);
    await tapOn(t, find.text('Trip'));
    await tapOn(t, find.text('Add spending'));
    await tapOn(t, find.text('By amount'), within: _sheet);
    await t.scrollUntilVisible(amountOf('Kai'), 100, scrollable: _sheet);
    await t.pumpAndSettle();
    await t.enterText(amountOf('You'), '12.50');
    await t.enterText(amountOf('Kai'), '7.25');
    await t.pumpAndSettle();
    expect(find.text('Adds up to 19.75 USD.'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Amount'), -100, scrollable: _sheet);
    await t.enterText(find.byType(TextField).first, '20');
    await t.pumpAndSettle();
    expect(find.text('0.25 USD still to assign.'), findsOneWidget);
    expect(
      t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add')).enabled,
      isFalse,
    );
    await t.enterText(amountOf('Kai'), '7.50');
    await t.pumpAndSettle();
    await tapOn(t, find.widgetWithText(FilledButton, 'Add'), within: _sheet);
    final s = app.groups.all.single.live.single;
    expect(s.cents, 2000);
    expect(s.shares, {'pM': 1250, 'pK': 750});
    // Opening it again shows the same.
    await tapOn(t, find.byTooltip('Options for Spending'));
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    expect(find.text('Edit spending'), findsOneWidget);
    expect(find.text('12.50'), findsOneWidget);
    expect(find.text('7.50'), findsOneWidget);
  });

  testWidgets('delete spending and take it back', (t) async {
    final app = await launch(t, groups: [_trip().withSpend(_dinner())]);
    expect(find.text('2 people · You get back 30.00 USD'), findsOneWidget);
    await tapOn(t, find.text('Trip'));
    await tapOn(t, find.byTooltip('Options for Dinner'));
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(app.groups.all.single.total, 0);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(app.groups.all.single.total, 6000);
  });

  testWidgets('get a code, and send everything under it', (t) async {
    final server = FakeServer();
    final app = await launch(
      t,
      server: server,
      groups: [_trip().withSpend(_dinner())],
    );
    await tapOn(t, find.text('Trip'));
    expect(server.sent, 0); // Nothing leaves the phone before that.
    await t.tap(find.text('Invite friends'));
    await t.pumpAndSettle();
    await t.tap(find.text('Get a code'));
    await t.pumpAndSettle();
    final shared = app.groups.all.single.code!;
    expect(find.text(showGroupCode(shared)), findsWidgets);
    expect((server.groups[shared]!['people'] as Map), hasLength(2));
    expect((server.groups[shared]!['spends'] as Map), hasLength(1));

    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      },
    );
    await t.tap(find.text('Copy invitation'));
    await t.pumpAndSettle();
    expect(copied, contains(showGroupCode(shared)));
    expect(find.text('Up to date'), findsOneWidget);
  });

  testWidgets('join with a code', (t) async {
    final server = FakeServer();
    final theirs = _trip().withSpend(_dinner()).withCode(code);
    await server.send(code, {
      for (final path in theirs.unsent) path: theirs.part(path),
    });
    final app = await launch(t, server: server);
    await t.tap(find.text('Join'));
    await t.pumpAndSettle();

    await t.enterText(field('Code'), 'KX7');
    await t.pump();
    await t.tap(find.text('Find group'));
    await t.pumpAndSettle();
    expect(find.textContaining('9 letters and digits'), findsOneWidget);
    await t.enterText(field('Code'), 'ZZZ-ZZZ-ZZZ');
    await t.pump();
    await t.tap(find.text('Find group'));
    await t.pumpAndSettle();
    expect(find.textContaining('No group has that code'), findsOneWidget);
    server.online = false;
    await t.enterText(field('Code'), 'kx7 p3m qrt');
    await t.pump();
    await t.tap(find.text('Find group'));
    await t.pumpAndSettle();
    expect(find.textContaining('You need internet to join'), findsOneWidget);
    expect(app.groups.all, isEmpty);

    server.online = true;
    await t.tap(find.text('Find group'));
    await t.pumpAndSettle();
    expect(find.text('Which one are you?'), findsOneWidget);
    expect(find.text('Already on a phone'), findsOneWidget); // Maya.
    await tapOn(t, find.widgetWithText(ListTile, 'Kai'), within: _sheet);
    await tapOn(t, find.widgetWithText(FilledButton, 'Join'), within: _sheet);
    expect(find.text('You owe 30.00 USD'), findsOneWidget);
    expect(find.text('Up to date'), findsOneWidget);
    expect(server.groups[code]!['people']['pK']['phone'], isTrue);
    expect(app.choice('my_name', ''), 'Kai');
  });

  testWidgets('join as someone new', (t) async {
    final server = FakeServer();
    final theirs = _trip().withCode(code);
    await server.send(code, {
      for (final path in theirs.unsent) path: theirs.part(path),
    });
    await launch(t, server: server);
    await t.tap(find.text('Join'));
    await t.pumpAndSettle();
    await t.enterText(field('Code'), code);
    await t.pump();
    await t.tap(find.text('Find group'));
    await t.pumpAndSettle();
    await tapOn(t, field('Your name'), within: _sheet);
    await t.enterText(field('Your name'), 'Noor');
    await t.pumpAndSettle();
    await tapOn(t, find.widgetWithText(FilledButton, 'Join'), within: _sheet);
    final names = [
      for (final p in (server.groups[code]!['people'] as Map).values) p['name'],
    ];
    expect(names, unorderedEquals(['Maya', 'Kai', 'Noor']));
  });

  Future<(AppState, FakeServer)> shared(WidgetTester t) async {
    final server = FakeServer();
    final g = _trip().withSpend(_dinner()).withCode(code);
    await server.send(code, {for (final path in g.unsent) path: g.part(path)});
    final app = await launch(t, server: server, groups: [g.afterSending(g)]);
    await tapOn(t, find.text('Trip'));
    return (app, server);
  }

  testWidgets('shows what others add, while it is open', (t) async {
    final (_, server) = await shared(t);
    expect(find.text('60.00 USD'), findsWidgets);
    await _elsewhere(
      server,
      code,
      (g) => g.withSpend(_dinner(id: 's2', cents: 1000, title: 'Taxi')),
    );
    await t.pumpAndSettle();
    expect(find.text('70.00 USD'), findsWidgets);

    // Nobody's looking on another page, or once the app is put away.
    expect(server.listeners, 1);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('New group'), findsOneWidget);
    expect(server.listeners, 0);
    await tapOn(t, find.text('Trip'));
    expect(server.listeners, 1);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await t.pump();
    expect(server.listeners, 0);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(server.listeners, 1);
    // Coming back also looks for new rates, which reads a file.
    for (var i = 0; i < 5; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
  });

  testWidgets('write a comment, delete it, and take that back', (t) async {
    final app = await launch(t, groups: [_trip().withSpend(_dinner())]);
    await tapOn(t, find.text('Trip'));
    await tapOn(t, find.text('Add a comment'));
    // Nobody else sees it yet, so it doesn't say so.
    expect(find.textContaining('notification'), findsNothing);
    expect(find.text('60.00 USD · 20 Dec'), findsOneWidget);
    IconButton send() => t.widget(find.widgetWithIcon(IconButton, _arrow));
    expect(send().onPressed, isNull);
    await t.enterText(field('Write a comment'), '  ');
    await t.pump();
    expect(send().onPressed, isNull);
    await t.enterText(field('Write a comment'), ' This was for the taxi ');
    await t.pump();
    // With a stylus, any tap outside the box would close the keyboard.
    t.testTextInput.log.clear();
    await t.tap(find.byIcon(_arrow), kind: PointerDeviceKind.stylus);
    await t.pumpAndSettle();
    expect(
      t.testTextInput.log.map((c) => c.method),
      isNot(
        anyOf(contains('TextInput.hide'), contains('TextInput.clearClient')),
      ),
    );
    expect(find.text('This was for the taxi'), findsOneWidget);
    // The keyboard's own button works too, and it stays open for more.
    await t.enterText(field('Write a comment'), 'And the tip');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pumpAndSettle();
    expect(find.text('And the tip'), findsOneWidget);
    expect(t.testTextInput.isVisible, isTrue);
    expect(find.textContaining('You · '), findsNWidgets(2));
    expect(app.groups.all.single.comments, hasLength(2));

    // The newest is the first in the list, which is upside down.
    await t.tap(find.text('Delete').first);
    await t.pumpAndSettle();
    expect(find.text('And the tip'), findsNothing);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(find.text('And the tip'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('You: And the tip'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(find.text('Add a comment'), findsNothing);
    app.groups.reload();
    expect(app.groups.all.single.comments, hasLength(2));
  });

  testWidgets("a friend's comments show up as new until read", (t) async {
    final (app, server) = await shared(t);
    Future<void> kaiSays(String id, String text) => _elsewhere(
      server,
      code,
      (g) => g.withComment(
        GroupComment(
          id: id,
          spend: 's1',
          by: _kai.id,
          text: text,
          date: DateTime.now(),
        ),
      ),
    );
    await kaiSays('c1', 'Was that\nwith the tip?');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('1 new'), 100, scrollable: _page);
    expect(find.text('Kai: Was that with the tip?'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('1 new comment'), findsOneWidget);
    await tapOn(t, find.text('Trip'));
    await tapOn(t, find.textContaining('Kai: Was that'));
    expect(find.text('Was that\nwith the tip?'), findsOneWidget);
    // Not one's own, so it can't be deleted.
    expect(find.text('Delete'), findsNothing);

    // Another one arrives while looking.
    await kaiSays('c2', 'Never mind');
    await t.pumpAndSettle();
    expect(find.text('Never mind'), findsOneWidget);
    expect(app.groups.all.single.unread, 0);
    await t.enterText(field('Write a comment'), 'Yes');
    await t.pump();
    await t.tap(find.byIcon(_arrow));
    await t.pumpAndSettle();
    expect((server.groups[code]!['comments'] as Map), hasLength(3));

    // It waits when there's no internet.
    server.online = false;
    await t.enterText(field('Write a comment'), 'Later');
    await t.pump();
    await t.tap(find.byIcon(_arrow));
    await t.pumpAndSettle();
    expect(find.text('You · Will be sent later'), findsOneWidget);
    server.online = true;
    await app.groups.sync(1);
    await t.pumpAndSettle();
    expect(find.text('You · Will be sent later'), findsNothing);
    expect((server.groups[code]!['comments'] as Map), hasLength(4));

    // And it's no longer possible once the spending is gone.
    await _elsewhere(
      server,
      code,
      (g) => g.withSpend(g.spends['s1']!.copyWith(isDeleted: true)),
    );
    await t.pumpAndSettle();
    expect(find.text('Someone deleted this spending.'), findsOneWidget);
    expect(find.byIcon(_arrow), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.textContaining('new'), findsNothing);
  });

  testWidgets('without internet, changes wait', (t) async {
    final (app, server) = await shared(t);
    server.online = false;
    app.groups.put(
      app.groups.all.single.withSpend(_dinner(id: 's2', cents: 500)),
    );
    await t.pumpAndSettle();
    expect(find.text('Offline. 1 change will be sent later.'), findsOneWidget);
    expect(find.text('65.00 USD'), findsWidgets);
    expect(app.groups.isWaiting, isTrue);
    server.online = true;
    // It tries again by itself, though it was never disconnected.
    await t.pump(const Duration(seconds: 11));
    await t.pumpAndSettle();
    expect(find.text('Up to date'), findsOneWidget);
    expect((server.groups[code]!['spends'] as Map), hasLength(2));

    server
      ..online = false
      ..hangUp();
    await t.pumpAndSettle();
    expect(find.textContaining('Shows what this phone saw last'), findsOne);
    server.online = true;
    await t.pump(const Duration(seconds: 11));
    await t.pumpAndSettle();
    expect(find.text('Up to date'), findsOneWidget);
    expect(server.listeners, 1);
  });

  testWidgets('a server that will not take it loses nothing', (t) async {
    final (app, server) = await shared(t);
    server.refuses = true;
    app.groups.put(app.groups.all.single.renamed('Osaka'));
    await t.pumpAndSettle();
    expect(find.textContaining('safe on your phone'), findsOneWidget);
    expect(app.groups.statusOf(app.groups.all.single), GroupStatus.refused);
    expect(app.groups.isOffline, isFalse);
    server.refuses = false;
    await t.pump(const Duration(seconds: 11));
    await t.pumpAndSettle();
    expect(server.groups[code]!['info']['name'], 'Osaka');
  });

  testWidgets('delete for everyone', (t) async {
    final (app, server) = await shared(t);
    await t.tap(find.byTooltip('Group options'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete for everyone'));
    await t.pumpAndSettle();
    server.online = false;
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(find.textContaining('needs internet'), findsOneWidget);
    expect(app.groups.all, hasLength(1));
    server.online = true;
    await t.tap(find.byTooltip('Group options'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete for everyone'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(server.groups, isEmpty);
    expect(app.groups.all, isEmpty);
    expect(find.text('New group'), findsOneWidget);
  });

  testWidgets('says so when someone else deleted it', (t) async {
    final (app, server) = await shared(t);
    await server.delete(code);
    await t.pumpAndSettle();
    expect(find.textContaining('only on your phone'), findsOneWidget);
    expect(app.groups.all.single.live, hasLength(1));
  });

  testWidgets('someone leaves and comes back', (t) async {
    final app = await launch(t, groups: [_trip()]);
    await tapOn(t, find.text('Trip'));
    await tapOn(t, find.text('Kai'));
    await t.tap(find.text('Remove from group'));
    await t.pumpAndSettle();
    expect(find.text('Kai'), findsNothing);
    app.groups.put(app.groups.all.single.withSpend(_dinner()));
    await t.pumpAndSettle();
    await tapOn(t, find.text('Kai'));
    await t.tap(find.text('Bring back'));
    await t.pumpAndSettle();
    expect(app.groups.all.single.people['pK']!.gone, isFalse);
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(360, 740), 1.6),
    (const Size(900, 600), 1.0),
  ]) {
    testWidgets('fits ${size.width.round()} wide with text at $scale', (
      t,
    ) async {
      final server = FakeServer();
      var g = _trip(
        currency: 'IDR',
        name: 'The longest name that is allowed for us',
      );
      for (var i = 0; i < 4; i++) {
        g = g.withPerson(
          GroupPerson('p$i', 'Bartholomew Featherstonehaugh $i'),
        );
      }
      g = g
          .withSpend(
            GroupSpend(
              id: 's1',
              title: 'A very long description of what this was, to see it wrap',
              payer: 'p0',
              cents: 987654321098,
              currency: 'IDR',
              date: DateTime(2025, 12, 20),
              shares: {'p1': 987654321000, 'pM': 98},
              by: 'pM',
            ),
          )
          .withCode(code);
      for (final (i, by) in ['p1', 'pM', 'p2', 'p2', 'pM'].indexed) {
        g = g.withComment(
          GroupComment(
            id: 'c$i',
            spend: 's1',
            by: by,
            text: 'Averylongwordwithoutanyspacesinitatall, and more. ' * 5,
            date: DateTime(2025, 12, 20, i),
          ),
        );
      }
      await launch(
        t,
        server: server,
        groups: [g],
        size: size,
        textScale: scale,
      );
      expect(t.takeException(), isNull);
      await tapOn(t, find.text(g.name));
      for (var i = 0; i < 12; i++) {
        await t.drag(_page, const Offset(0, -250));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
      await tapOn(
        t,
        find.byTooltip(
          'Options for A very long description of what this was, to see it '
          'wrap',
        ),
      );
      await t.tap(find.text('Edit'));
      await t.pumpAndSettle();
      await tapOn(t, find.text('Split equally'), within: _sheet);
      for (var i = 0; i < 6; i++) {
        await t.drag(_sheet, const Offset(0, -250));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
      expect(find.byType(FilterChip), findsWidgets);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      // Comments, with the keyboard up.
      await tapOn(t, find.textContaining('You: Averylong'));
      t.view.viewInsets = FakeViewPadding(bottom: size.height * .45);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.enterText(find.byType(TextField), 'A long answer. ' * 19);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final send = t.getRect(find.byTooltip('Send'));
      expect(send.bottom, lessThanOrEqualTo(size.height * .55));
      final title = find.descendant(
        of: _sheet,
        matching: find.text(g.spends['s1']!.title),
      );
      await t.scrollUntilVisible(title, 400, scrollable: _sheet);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final list = t.getRect(_sheet);
      expect(list.height, greaterThan(80), reason: 'room to read');
      expect(t.getRect(title).overlaps(list), isTrue);
    });
  }
}
