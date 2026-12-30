import 'dart:convert';
import 'dart:math';

import 'package:conversion_cat/data/group_server.dart';
import 'package:conversion_cat/logic/group.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const maya = GroupPerson('pM', 'Maya'),
    kai = GroupPerson('pK', 'Kai'),
    noor = GroupPerson('pN', 'Noor');

Group trip({String currency = 'USD', String? code}) => Group(
  id: 1,
  name: 'Trip',
  currency: currency,
  created: DateTime(2026, 12, 1),
  me: maya.id,
  people: {
    for (final p in [maya, kai, noor]) p.id: p,
  },
  code: code,
);

GroupSpend spend(
  String id,
  GroupPerson payer,
  Map<GroupPerson, int> shares, {
  String currency = 'USD',
  double rate = 1,
  bool isPayment = false,
  int day = 1,
}) => GroupSpend(
  id: id,
  title: 'Something',
  payer: payer.id,
  cents: shares.values.reduce((a, b) => a + b),
  currency: currency,
  rate: rate,
  date: DateTime(2026, 12, day),
  shares: {for (final e in shares.entries) e.key.id: e.value},
  isPayment: isPayment,
  by: payer.id,
);

List<String> debts(Group g) => [
  for (final d in g.debts) '${d.from.name} > ${d.to.name} ${d.cents}',
];

Map<String, int> balances(Group g) => {
  for (final s in g.standings) s.person.name: s.balance,
};

void main() {
  group('who owes whom', () {
    test('one dinner', () {
      final g = trip().withSpend(
        spend('s1', maya, {maya: 2000, kai: 2000, noor: 2000}),
      );
      expect(g.total, 6000);
      expect(balances(g), {'Maya': 4000, 'Kai': -2000, 'Noor': -2000});
      expect(debts(g), ['Kai > Maya 2000', 'Noor > Maya 2000']);
      expect(g.myBalance, 4000);
      expect(g.standings.first.paid, 6000);
      expect(g.standings.first.share, 2000);
    });

    test('paying for someone else only', () {
      final g = trip().withSpend(spend('s1', maya, {kai: 1500}));
      expect(balances(g), {'Maya': 1500, 'Kai': -1500, 'Noor': 0});
    });

    test('paying back evens it out, and is not spending', () {
      var g = trip().withSpend(spend('s1', maya, {maya: 1000, kai: 1000}));
      g = g.withSpend(spend('s2', kai, {maya: 1000}, isPayment: true));
      expect(debts(g), isEmpty);
      expect(g.total, 2000);
      expect(g.standings.map((s) => s.paid), [2000, 0, 0]);
      expect(g.summary, contains('Everyone is even'));
    });

    test('a chain of debts becomes one payment', () {
      final g = trip()
          .withSpend(spend('s1', maya, {kai: 1000}))
          .withSpend(spend('s2', kai, {noor: 1000}));
      expect(debts(g), ['Noor > Maya 1000']);
    });

    test('other currencies count at their own rate', () {
      final g = trip().withSpend(
        spend('s1', maya, {maya: 500, kai: 501}, currency: 'JPY', rate: .0065),
      );
      // 1001 yen is 6.51 dollars.
      expect(g.total, 651);
      expect(g.valueOf(g.live.single), 651);
      expect(g.partsOf(g.live.single).values.reduce((a, b) => a + b), 651);
      expect(balances(g).values.reduce((a, b) => a + b), 0);
    });

    test('deleted spending does not count', () {
      final s = spend('s1', maya, {kai: 1000});
      final g = trip().withSpend(s).withSpend(s.copyWith(isDeleted: true));
      expect(g.total, 0);
      expect(g.live, isEmpty);
      expect(debts(g), isEmpty);
    });

    test('someone who left still counts, but only if they have to', () {
      var g = trip().withSpend(spend('s1', maya, {kai: 1000}));
      g = g
          .withPerson(kai.copyWith(gone: true))
          .withPerson(noor.copyWith(gone: true));
      expect(g.members.map((p) => p.name), ['Maya']);
      expect(g.standings.map((s) => s.person.name), ['Maya', 'Kai']);
      expect(debts(g), ['Kai > Maya 1000']);
    });

    test('20,000 random groups always come out even', () {
      final r = Random(7);
      const codes = ['USD', 'JPY', 'KWD', 'EUR'];
      for (var round = 0; round < 20000; round++) {
        final people = [
          for (var i = 0; i < 2 + r.nextInt(7); i++) GroupPerson('p$i', 'P$i'),
        ];
        var g = Group(
          id: 1,
          name: 'G',
          currency: codes[r.nextInt(4)],
          created: DateTime(2026),
          me: 'p0',
          people: {for (final p in people) p.id: p},
        );
        final most = [100, 100000, maxCents ~/ 10][r.nextInt(3)];
        final spends = {
          for (var i = 0; i < 1 + r.nextInt(6); i++)
            's$i': spend(
              's$i',
              people[r.nextInt(people.length)],
              {
                for (final p in people)
                  if (p == people.first || r.nextBool())
                    p: 1 + (r.nextDouble() * most).toInt(),
              },
              currency: codes[r.nextInt(4)],
              rate: pow(10, r.nextDouble() * 6 - 3) as double,
              isPayment: r.nextInt(4) == 0,
            ),
        };
        g = g.copyWith(spends: spends);
        for (final s in g.live) {
          expect(g.partsOf(s).values.fold(0, (a, b) => a + b), g.valueOf(s));
        }
        final left = {for (final s in g.standings) s.person.id: s.balance};
        expect(left.values.fold(0, (a, b) => a + b), 0);
        final pay = g.debts;
        expect(pay.length, lessThan(people.length));
        for (final d in pay) {
          expect(d.cents, greaterThan(0));
          left[d.from.id] = left[d.from.id]! + d.cents;
          left[d.to.id] = left[d.to.id]! - d.cents;
        }
        expect(left.values.toSet(), {0});
        // Another phone has everything in another order.
        final other = Group.tryDecode(
          g
              .copyWith(
                spends: Map.fromEntries(spends.entries.toList().reversed),
              )
              .encode(),
        )!;
        expect(debts(other), debts(g));
      }
    });
  });

  group('codes', () {
    test('are read however they are typed', () {
      for (final typed in ['KX7-P3M-QRT', 'kx7p3mqrt', ' kx7 p3m–qrt\n']) {
        expect(readGroupCode(typed), 'KX7P3MQRT');
      }
      for (final typed in ['', 'KX7-P3M', 'KX7-P3M-QRTT', 'KX7-P3M-QR0']) {
        expect(readGroupCode(typed), isNull);
      }
      expect(showGroupCode('KX7P3MQRT'), 'KX7-P3M-QRT');
    });

    test('new ones are all different and all readable', () {
      final codes = {for (var i = 0; i < 5000; i++) newGroupCode()};
      expect(codes, hasLength(5000));
      expect(codes.every((c) => readGroupCode(c) == c), isTrue);
    });
  });

  group('saving and matching up', () {
    final full = trip(code: 'KX7P3MQRT')
        .withSpend(spend('s1', maya, {maya: 1000, kai: 1000}))
        .withPerson(noor.copyWith(gone: true, hasPhone: true));

    test('survives being saved', () {
      final back = Group.tryDecode(full.encode())!;
      expect(back.encode(), full.encode());
      expect(back.unsent, {'spends/s1', 'people/pN'});
      expect(back.people['pN']!.gone, isTrue);
      expect(back.people['pN']!.hasPhone, isTrue);
      expect(Group.tryDecode('{"id":1}'), isNull);
      expect(Group.tryDecode('nonsense'), isNull);
    });

    test('nothing typed in is too long to read back', () {
      const family = '👨‍👩‍👧‍👦'; // One character on screen, eleven saved.
      final name = clip(family * maxNameLength, maxNameLength);
      expect(name, family * 3);
      expect(clip(' Kai ', maxNameLength), 'Kai');
      expect(clip('x' * 50, maxNameLength), 'x' * 40);
      final g = trip().renamed(name).withPerson(kai.copyWith(name: name));
      final back = Group.tryDecode(g.encode())!;
      expect(back.name, name);
      expect(back.people['pK']!.name, name);
    });

    test('nothing is waiting to be sent while it is on one phone', () {
      final g = trip().withSpend(spend('s1', maya, {kai: 5}));
      expect(g.unsent, isEmpty);
      expect(g.withCode('KX7P3MQRT').unsent, {
        'info',
        'people/pM',
        'people/pK',
        'people/pN',
        'spends/s1',
      });
    });

    Map<String, Object?> online(Group g) => jsonDecode(g.encode());

    test('what was changed here wins until it is sent', () {
      final before = full.afterSending(full);
      expect(before.unsent, isEmpty);
      final mine = before.withPerson(kai.copyWith(name: 'Kai B'));
      final theirs = before
          .withPerson(kai.copyWith(name: 'Kai C'))
          .withPerson(maya.copyWith(name: 'Maya D'));
      final both = mine.merged(online(theirs));
      expect(both.people['pK']!.name, 'Kai B');
      expect(both.people['pM']!.name, 'Maya D');
      expect(both.unsent, {'people/pK'});
      expect(
        both.afterSending(both).merged(online(theirs)).people['pK']!.name,
        'Kai C',
      );
    });

    test('a change made while sending is still to be sent', () {
      final sent = full;
      final later = full.withSpend(spend('s1', maya, {kai: 7}));
      expect(later.afterSending(sent).unsent, {'spends/s1'});
      expect(full.afterSending(sent).unsent, isEmpty);
    });

    test('what the online copy is missing gets sent', () {
      final old = online(full.afterSending(full));
      (old['spends']! as Map).clear();
      expect(full.afterSending(full).merged(old).unsent, {'spends/s1'});
    });

    test('nonsense online is left out, and never overwritten', () {
      final bad = online(full);
      final s = spend('s9', maya, {kai: 500}).toJson();
      bad['spends'] = {
        's1': full.spends['s1']!.toJson(),
        's2': 'nonsense',
        's3': {...s, 'cents': 501},
        's4': {...s, 'cents': -500},
        's5': {...s, 'rate': 0},
        's6': {...s, 'currency': 'dollars'},
        's7': {...s, 'title': ' '},
        's8': {...s, 'payer': 'pX'},
        's9': s,
      };
      final g = full.afterSending(full).merged(bad);
      expect(g.live.map((s) => s.id).toSet(), {'s1', 's9'});
      expect(g.unsent, isEmpty);
    });

    test('a group that is not one', () {
      for (final junk in [
        null,
        5,
        <String, Object>{},
        {'info': 5},
        {
          'info': {'name': '', 'currency': 'USD', 'created': 1},
        },
        {
          'info': {'name': 'x', 'currency': 'usd', 'created': 1},
        },
      ]) {
        expect(Group.tryFromOnline(1, 'KX7P3MQRT', junk), isNull);
      }
    });
  });

  group('comments', () {
    GroupComment say(String id, GroupPerson by, String text, {int hour = 9}) =>
        GroupComment(
          id: id,
          spend: 's1',
          by: by.id,
          text: text,
          date: DateTime(2026, 12, 2, hour),
        );
    final taxi = spend('s1', maya, {maya: 500, kai: 500});
    final talk = trip(code: 'KX7P3MQRT')
        .withSpend(taxi)
        .withSpend(spend('s2', maya, {kai: 100}))
        .withComment(say('c2', kai, 'From the airport?', hour: 10))
        .withComment(say('c1', maya, 'This was the taxi'))
        .withComment(say('c3', noor, 'Yes', hour: 11));
    List<String> texts(Group g) => [for (final c in g.commentsOn(taxi)) c.text];

    test('come oldest first, and only with what they are about', () {
      expect(texts(talk), ['This was the taxi', 'From the airport?', 'Yes']);
      expect(talk.commentsOn(talk.spends['s2']!), isEmpty);
      expect(talk.unsent, containsAll(['comments/c1', 'comments/c3']));
      expect(talk.total, 1100, reason: 'they change nothing about the money');
    });

    test("someone else's are new until they are read", () {
      expect(talk.unreadOn(taxi), 2, reason: 'not the one by the user');
      expect(talk.unread, 2);
      final read = talk.afterReading(taxi);
      expect(read.unread, 0);
      expect(read.withComment(say('c4', kai, 'OK')).unread, 1);
      expect(read.afterReading().unread, 0);
      // Which ones were read is nobody else's business.
      expect(read.unsent, talk.unsent);
      expect(Group.tryDecode(read.encode())!.unread, 0);
      expect(Group.tryDecode(read.encode())!.encode(), read.encode());
      final gone = talk.withSpend(taxi.copyWith(isDeleted: true));
      expect(gone.unread, 0, reason: 'they went with what was deleted');
    });

    test('can be deleted, and brought back', () {
      final c = talk.comments['c1']!;
      final without = talk.withComment(c.copyWith(isDeleted: true));
      expect(texts(without), ['From the airport?', 'Yes']);
      final saved = Group.tryDecode(without.encode())!;
      expect(saved.comments['c1']!.isDeleted, true);
      // The words are gone, on the phone and online.
      expect(without.encode(), isNot(contains('This was the taxi')));
      expect('${without.part('comments/c1')}', isNot(contains('taxi')));
      expect(texts(without.withComment(c)), texts(talk));
    });

    test('from two phones both stay', () {
      final here = talk.afterSending(talk);
      expect(here.unsent, isEmpty);
      final mine = here.withComment(say('c5', maya, 'Mine', hour: 12));
      final theirs = here.withComment(say('c6', kai, 'Theirs', hour: 13));
      final both = mine.merged(jsonDecode(theirs.encode()));
      expect(texts(both).skip(3), ['Mine', 'Theirs']);
      expect(both.unsent, {'comments/c5'});
    });

    test('nonsense is left out', () {
      final online = jsonDecode(talk.encode()) as Map;
      final good = say('c1', maya, 'Fine').toJson();
      online['comments'] = {
        'c1': good,
        'c2': 5,
        'c3': {...good, 'text': ' '},
        'c4': {...good, 'text': 'x' * (maxCommentLength + 1)},
        'c5': {...good, 'date': 'today'},
        'c6': {...good, 'by': 'pX'},
        'c7': {...good, 'spend': 7},
        'c8': {...good, 'date': 1 << 62},
      };
      final g = Group.tryFromOnline(1, 'KX7P3MQRT', online)!;
      expect(texts(g), ['Fine']);
      expect(g.unsent, isEmpty);
    });

    test('get a code along with everything else', () {
      final local = talk.withCode(null).withCode('ZZZZZZZZZ');
      expect(local.unsent, contains('comments/c2'));
      expect(local.comments, hasLength(3));
      expect(local.part('comments/c2'), talk.comments['c2']!.toJson());
    });

    test('groups saved by version 1.12 still open', () {
      const saved =
          '{"id":1,"info":{"name":"Trip","currency":"USD","created":0},'
          '"me":"pM","people":{"pM":{"name":"Maya"}},"spends":{"s1":{"title":'
          '"Tea","payer":"pM","cents":5,"currency":"USD","rate":1.0,"date":0,'
          '"shares":{"pM":5},"by":"pM"}}}';
      final g = Group.tryDecode(saved)!;
      expect(g.comments, isEmpty);
      expect(g.unread, 0);
      expect(g.encode(), saved);
    });

    test('say when they were written', () {
      final now = DateTime.now();
      expect(
        commentTime(DateTime(now.year, now.month, now.day, 7, 5)),
        '07:05',
      );
      expect(commentTime(DateTime(2025, 3, 9, 14, 30)), '9 Mar 2025, 14:30');
    });
  });

  group('talking to Firebase', () {
    test('asks for the right things', () async {
      final asked = <String>[];
      var status = 200;
      final server = FirebaseGroups(
        Uri.parse('https://cat-default-rtdb.firebaseio.com'),
        client: MockClient((r) async {
          asked.add('${r.method} ${r.url} ${r.body}');
          return http.Response(
            '{"info":{"name":"Café"}}',
            status,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      expect(await server.get('KX7P3MQRT'), {
        'info': {'name': 'Café'},
      });
      await server.send('KX7P3MQRT', {
        'people/pM': {'name': 'Maya'},
      });
      await server.delete('KX7P3MQRT');
      const base = 'https://cat-default-rtdb.firebaseio.com/groups/KX7P3MQRT';
      expect(asked, [
        'GET $base.json ',
        'PATCH $base.json?print=silent {"people/pM":{"name":"Maya"},'
            '"changed":{".sv":"timestamp"}}',
        'DELETE $base.json ',
      ]);
      status = 401;
      await expectLater(
        server.get('KX7P3MQRT'),
        throwsA(isA<RefusedException>()),
      );
      status = 503;
      await expectLater(
        server.get('KX7P3MQRT'),
        throwsA(isA<http.ClientException>()),
      );
    });
  });
}
