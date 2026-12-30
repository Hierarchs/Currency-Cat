// Runs groups against Firebase's own test server with the real rules. The
// README says how to start it. Skipped without FIREBASE_TEST_SERVER.
import 'dart:convert';
import 'dart:io';

import 'package:conversion_cat/data/group_server.dart';
import 'package:conversion_cat/data/group_store.dart';
import 'package:conversion_cat/logic/group.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

final _host = Platform.environment['FIREBASE_TEST_SERVER'];

/// Can lose its connection.
class _Phone implements GroupServer {
  _Phone(this._real);
  final GroupServer _real;
  bool online = true;

  T _through<T>(T Function() ask) =>
      online ? ask() : throw const SocketException('Offline');

  @override
  Future<Map<String, dynamic>?> get(String code) async =>
      _through(() => _real.get(code));
  @override
  Future<void> send(String code, Map<String, Object> parts) async =>
      _through(() => _real.send(code, parts));
  @override
  Future<void> delete(String code) async => _through(() => _real.delete(code));
  @override
  Stream<void> changes(String code) => _through(() => _real.changes(code));
}

void main() {
  late Uri link;
  late http.Client client;
  var databases = 0;

  setUp(() async {
    client = http.Client();
    link = Uri.parse(
      'http://$_host/?ns=cat-${DateTime.now().millisecondsSinceEpoch}'
      '-${databases++}',
    );
    final res = await client.put(
      link.replace(path: '/.settings/rules.json'),
      headers: {'Authorization': 'Bearer owner'},
      body: File('firebase/database.rules.json').readAsStringSync(),
    );
    expect(res.statusCode, 200, reason: res.body);
  });
  tearDown(() => client.close());

  Future<(GroupStore, _Phone)> phone() async {
    SharedPreferences.setMockInitialValues({});
    final line = _Phone(FirebaseGroups(link, client: client));
    return (GroupStore(await SharedPreferences.getInstance(), line), line);
  }

  const maya = GroupPerson('pMMMMMMMMM', 'Maya', hasPhone: true);
  const kai = GroupPerson('pKKKKKKKKK', 'Kai');
  GroupSpend dinner(String id, int cents, {String title = 'Dinner'}) =>
      GroupSpend(
        id: id,
        title: title,
        payer: maya.id,
        cents: cents,
        currency: 'EUR',
        rate: 1.1234567890123,
        date: DateTime(2026, 12, 28, 19, 30),
        shares: {maya.id: cents - cents ~/ 2, kai.id: cents ~/ 2},
        by: maya.id,
      );
  final trip = Group(
    id: 1,
    name: 'Japan trip',
    currency: 'USD',
    created: DateTime(2026, 12, 28),
    me: maya.id,
    people: {maya.id: maya, kai.id: kai},
  );

  /// Two phones in the same group, both up to date.
  Future<((GroupStore, _Phone), (GroupStore, _Phone), String)> pair() async {
    final a = await phone(), b = await phone();
    a.$1.put(trip.withSpend(dinner('s22222222222', 5001)));
    a.$1.share(a.$1.find(1)!);
    await a.$1.sync(1);
    final code = a.$1.find(1)!.code!;
    expect(a.$1.statusOf(a.$1.find(1)!), GroupStatus.upToDate);
    final found = await b.$1.lookUp(code, id: 9);
    b.$1.put(
      found
          .copyWith(me: kai.id)
          .withPerson(found.people[kai.id]!.copyWith(hasPhone: true)),
    );
    await b.$1.sync(9);
    await a.$1.sync(1);
    return (a, b, code);
  }

  void same(GroupStore a, GroupStore b) {
    final x = a.all.single, y = b.all.single;
    expect(y.name, x.name);
    expect(
      jsonEncode([for (final p in y.members) p.id]..sort()),
      jsonEncode([for (final p in x.members) p.id]..sort()),
    );
    expect(
      [for (final s in y.live) jsonEncode(s.toJson())],
      [for (final s in x.live) jsonEncode(s.toJson())],
    );
    expect(y.total, x.total);
    expect(x.unsent, isEmpty);
    expect(y.unsent, isEmpty);
  }

  group('with the real rules', () {
    test('someone joins with the code and sees everything', () async {
      final ((a, _), (b, _), _) = await pair();
      same(a, b);
      expect(b.all.single.name, 'Japan trip');
      expect(b.all.single.live.single.title, 'Dinner');
      expect(a.all.single.people[kai.id]!.hasPhone, isTrue);
      expect(a.all.single.myBalance, -b.all.single.myBalance);
      expect(a.all.single.myBalance, greaterThan(0));
    });

    test('both add things offline, and both arrive', () async {
      final ((a, lineA), (b, lineB), _) = await pair();
      lineA.online = lineB.online = false;
      a.put(a.find(1)!.withSpend(dinner('s33333333333', 700)));
      b.put(b.find(9)!.withSpend(dinner('s44444444444', 900)));
      b.put(b.find(9)!.withPerson(const GroupPerson('pNNNNNNNNN', 'Noor')));
      await Future.wait([a.sync(1), b.sync(9)]);
      expect(a.statusOf(a.find(1)!), GroupStatus.offline);
      expect(a.isWaiting, isTrue);
      expect(a.find(1)!.live, hasLength(2));
      lineA.online = lineB.online = true;
      await a.sync(1);
      await b.sync(9);
      await a.sync(1);
      expect(a.statusOf(a.find(1)!), GroupStatus.upToDate);
      expect(a.find(1)!.live, hasLength(3));
      expect(a.find(1)!.members, hasLength(3));
      same(a, b);
    });

    test('changes and deletions reach the other phone', () async {
      final ((a, _), (b, _), _) = await pair();
      a.put(a.find(1)!.withSpend(dinner('s22222222222', 6000, title: 'Sushi')));
      a.put(a.find(1)!.renamed('Osaka'));
      await a.sync(1);
      await b.sync(9);
      expect(b.find(9)!.live.single.title, 'Sushi');
      expect(b.find(9)!.name, 'Osaka');
      final sushi = b.find(9)!.live.single;
      b.put(b.find(9)!.withSpend(sushi.copyWith(isDeleted: true, by: kai.id)));
      await b.sync(9);
      await a.sync(1);
      expect(a.find(1)!.live, isEmpty);
      same(a, b);
    });

    test('takes the longest names, and tiny exchange rates', () async {
      final ((a, _), (b, _), _) = await pair();
      final name = clip('🏖️' * 60, maxNameLength);
      final json = dinner('s77777777777', maxCents).toJson();
      a.put(
        a
            .find(1)!
            .renamed(name)
            .withPerson(GroupPerson('pNNNNNNNNN', clip('é' * 60, 40)))
            .withSpend(
              GroupSpend.tryFromJson('s77777777777', {
                ...json,
                'title': clip('🍜' * 60, maxTitleLength),
                'currency': 'VND',
                'rate': 1.17e-7,
              })!,
            ),
      );
      await a.sync(1);
      expect(a.statusOf(a.find(1)!), GroupStatus.upToDate);
      await b.sync(9);
      same(a, b);
      expect(b.find(9)!.spends['s77777777777']!.rate, 1.17e-7);
    });

    test('comments reach the other phone, and so does deleting one', () async {
      final ((a, _), (b, lineB), code) = await pair();
      GroupComment say(String id, GroupPerson by, String text) => GroupComment(
        id: id,
        spend: 's22222222222',
        by: by.id,
        text: text,
        date: DateTime(2026, 12, 28, 20),
      );
      final long = clip('Ça va 👨‍👩‍👧‍👦\n"quoted" ' * 30, maxCommentLength);
      final first = say('c22222222222', maya, long);
      a.put(a.find(1)!.withComment(first));
      lineB.online = false;
      b.put(b.find(9)!.withComment(say('c33333333333', kai, 'Me too')));
      // About something the other phone hasn't heard of either.
      b.put(
        b
            .find(9)!
            .withSpend(dinner('s88888888888', 100))
            .withComment(
              GroupComment(
                id: 'c44444444444',
                spend: 's88888888888',
                by: kai.id,
                text: 'Ice cream',
                date: DateTime(2026, 12, 28),
              ),
            ),
      );
      await b.sync(9);
      lineB.online = true;
      await a.sync(1);
      await b.sync(9);
      await a.sync(1);
      same(a, b);
      final x = a.find(1)!, y = b.find(9)!;
      expect(a.statusOf(x), GroupStatus.upToDate);
      expect(x.comments, hasLength(3));
      expect(y.comments['c22222222222']!.text, long);
      expect((x.unread, y.unread), (2, 1));
      a.put(x.withComment(first.copyWith(isDeleted: true)));
      await a.sync(1);
      await b.sync(9);
      final s = b.find(9)!.spends['s22222222222']!;
      expect(b.find(9)!.commentsOn(s).single.text, 'Me too');
      final online = await FirebaseGroups(link, client: client).get(code);
      expect(jsonEncode(online), contains('Me too'));
      expect(jsonEncode(online), isNot(contains('quoted')));
      a.put(a.find(1)!.withComment(first));
      await a.sync(1);
      await b.sync(9);
      expect(b.find(9)!.commentsOn(s), hasLength(2));
    });

    test('an open group changes by itself', () async {
      final ((a, _), (b, _), _) = await pair();
      final stop = b.watch(9);
      final arrived = Future.doWhile(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return b.find(9)!.live.length < 2;
      });
      await Future<void>.delayed(const Duration(milliseconds: 300));
      a.put(a.find(1)!.withSpend(dinner('s33333333333', 700)));
      await arrived.timeout(const Duration(seconds: 5));
      stop();
    });

    test('deleting it for everyone leaves the others their copy', () async {
      final ((a, _), (b, _), code) = await pair();
      await a.deleteForEveryone(a.find(1)!);
      expect(a.all, isEmpty);
      b.put(b.find(9)!.withSpend(dinner('s33333333333', 700)));
      await b.sync(9);
      final left = b.find(9)!;
      expect(left.isLeftOver, isTrue);
      expect(left.live, hasLength(2));
      expect(await FirebaseGroups(link, client: client).get(code), isNull);
      // And it can be shared again, under a new code.
      b.share(left);
      await b.sync(9);
      expect(b.find(9)!.code, isNot(code));
      expect(b.statusOf(b.find(9)!), GroupStatus.upToDate);
    });

    test('a wrong code finds nothing', () async {
      final (a, line) = await phone();
      Matcher because(JoinProblem p) =>
          throwsA(isA<JoinException>().having((e) => e.problem, 'problem', p));
      await expectLater(
        a.lookUp('ZZZZZZZZZ', id: 1),
        because(JoinProblem.noSuchGroup),
      );
      line.online = false;
      await expectLater(
        a.lookUp('ZZZZZZZZZ', id: 1),
        because(JoinProblem.offline),
      );
    });

    test('nobody can list groups, or spoil one', () async {
      final (_, _, code) = await pair();
      Future<int> ask(String method, String path, [Object? body]) async {
        final r = http.Request(method, link.replace(path: path));
        if (body != null) r.body = jsonEncode(body);
        return (await client.send(r)).statusCode;
      }

      const now = {'.sv': 'timestamp'};
      final spend = dinner('s55555555555', 500).toJson();
      Future<int> send(Map<String, Object?> parts) =>
          ask('PATCH', '/groups/$code.json', {'changed': now, ...parts});

      expect(await ask('GET', '/groups.json'), 401);
      expect(await ask('GET', '/.json'), 401);
      expect(await ask('GET', '/groups/short.json'), 401);
      expect(await ask('PUT', '/other.json', 1), 401);
      expect(await ask('DELETE', '/groups.json'), 401);

      // The good version first, so the others fail for the right reason.
      expect(await send({'spends/s55555555555': spend}), 200);
      final comment = {
        'spend': 's55555555555',
        'by': kai.id,
        'text': 'x' * maxCommentLength,
        'date': 1,
      };
      expect(await send({'comments/c55555555555': comment}), 200);
      final bad = <String, Map<String, Object?>>{
        'removes a person': {'people/${kai.id}': null},
        'removes spending': {'spends/s22222222222': null},
        'removes all spending': {'spends': null},
        'removes the name': {'info': null},
        'changes the currency': {
          'info': {'name': 'x', 'currency': 'EUR', 'created': 1},
        },
        'names it too long': {
          'info': {'name': 'x' * 41, 'currency': 'USD', 'created': 1},
        },
        'names someone nothing': {
          'people/pXXXXXXXXX': {'name': ''},
        },
        'adds something else': {'junk': 'x' * 1000},
        'adds something else to a person': {
          'people/pXXXXXXXXX': {'name': 'X', 'junk': 1},
        },
        'uses a made-up id': {
          'people/junk': {'name': 'X'},
        },
        for (final (what, change) in <(String, Map<String, Object>)>[
          ('spends nothing', {'cents': 0}),
          ('spends less than nothing', {'cents': -5}),
          ('spends half a cent', {'cents': 1.5}),
          ('spends too much', {'cents': 1e13}),
          ('spends words', {'cents': 'lots'}),
          ('lets a stranger pay', {'payer': 'pXXXXXXXXX'}),
          (
            'shares with a stranger',
            {
              'shares': {'pXXXXXXXXX': 500},
            },
          ),
          ('titles it too long', {'title': 'x' * 61}),
          ('adds something else to spending', {'junk': 1}),
        ])
          what: {
            'spends/s66666666666': {...spend, ...change},
          },
        'removes a comment': {'comments/c55555555555': null},
        'removes all comments': {'comments': null},
        'uses a made-up id for a comment': {'comments/junk': comment},
        for (final (what, change) in <(String, Map<String, Object>)>[
          ('says nothing', {'text': ''}),
          ('says too much', {'text': 'x' * (maxCommentLength + 1)}),
          ('says a number', {'text': 5}),
          ('comments as a stranger', {'by': 'pXXXXXXXXX'}),
          ('comments on nothing', {'spend': 'sXXXXXXXXXXX'}),
          ('comments on no day', {'date': 'today'}),
          ('adds something else to a comment', {'junk': 1}),
        ])
          what: {
            'comments/c66666666666': {...comment, ...change},
          },
      };
      for (final e in bad.entries) {
        expect(await send(e.value), 401, reason: 'It ${e.key}');
      }
      // Without saying it changed, the others wouldn't hear about it.
      expect(await ask('PATCH', '/groups/$code.json', {'changed': 5}), 401);
      // Half a group.
      expect(
        await ask('PATCH', '/groups/ZZZZZZZZZ.json', {
          'changed': now,
          'spends/s55555555555': spend,
        }),
        401,
      );
    });
  }, skip: _host == null ? 'Needs FIREBASE_TEST_SERVER' : false);
}
