import 'dart:convert';
import 'dart:math';

import 'package:characters/characters.dart';
import 'package:intl/intl.dart';

import 'numbers.dart';
import 'split.dart';

/// Letters and digits that can't be mistaken for each other. Without vowels,
/// so a code never spells a word.
const _letters = '23456789BCDFGHJKMNPQRSTVWXYZ';

String _random(int length) {
  final r = Random.secure();
  return [for (var i = 0; i < length; i++) _letters[r.nextInt(_letters.length)]]
      .join();
}

/// A code nobody could guess: there are ten trillion of them.
String newGroupCode() => _random(9);

/// What's in [typed] as a code, or null when it can't be one.
String? readGroupCode(String typed) {
  final code = typed.toUpperCase().replaceAll(RegExp(r'[\s\-–—_.]'), '');
  return RegExp('^[$_letters]{9}\$').hasMatch(code) ? code : null;
}

/// KX7-P3M-QRT, which is easier to read out.
String showGroupCode(String code) =>
    [for (var i = 0; i < 9; i += 3) code.substring(i, i + 3)].join('-');

const maxNameLength = 40, maxTitleLength = 60, maxCommentLength = 300;

/// Amounts are kept below this many cents, so the sums stay exact.
const maxCents = 1000000000000;

/// [s] cut to what can be saved. An emoji counts as two or more, so this isn't
/// the number of characters someone sees.
String clip(String s, int most) {
  s = s.trim();
  if (s.length <= most) return s;
  final kept = StringBuffer();
  for (final c in s.characters) {
    if (kept.length + c.length > most) break;
    kept.write(c);
  }
  return kept.toString().trim();
}

String? _text(Object? v, int most) {
  if (v is! String) return null;
  final s = v.trim();
  return s.isEmpty || s.length > most ? null : s;
}

/// Someone in a group, whether or not they have the app.
class GroupPerson {
  const GroupPerson(
    this.id,
    this.name, {
    this.hasPhone = false,
    this.gone = false,
  });

  static String newId() => 'p${_random(9)}';

  final String id, name;

  /// Whether they joined on their own phone.
  final bool hasPhone;

  /// Taken out of the group. What they spent still counts.
  final bool gone;

  GroupPerson copyWith({String? name, bool? hasPhone, bool? gone}) =>
      GroupPerson(
        id,
        name ?? this.name,
        hasPhone: hasPhone ?? this.hasPhone,
        gone: gone ?? this.gone,
      );

  Map<String, Object> toJson() => {
    'name': name,
    if (hasPhone) 'phone': true,
    if (gone) 'gone': true,
  };

  static GroupPerson? tryFromJson(String id, Object? json) {
    if (json is! Map) return null;
    final name = _text(json['name'], maxNameLength);
    return name == null
        ? null
        : GroupPerson(
            id,
            name,
            hasPhone: json['phone'] == true,
            gone: json['gone'] == true,
          );
  }
}

/// Something one person paid for, or money handed over to settle up.
class GroupSpend {
  const GroupSpend({
    required this.id,
    required this.title,
    required this.payer,
    required this.cents,
    required this.currency,
    this.rate = 1,
    required this.date,
    required this.shares,
    this.isPayment = false,
    this.isDeleted = false,
    required this.by,
  });

  static String newId() => 's${_random(11)}';

  final String id, title;

  /// Who paid, and who added or last changed this. Ids of people.
  final String payer, by;

  /// In the smallest coin of [currency].
  final int cents;
  final String currency;

  /// What one [currency] was worth in the group's own currency that day.
  final double rate;
  final DateTime date;

  /// How much of [cents] each person had, by their id.
  final Map<String, int> shares;

  /// Someone paying someone else back, which isn't spending.
  final bool isPayment;

  /// Kept, so that other phones hear about it and it can be undone.
  final bool isDeleted;

  double get amount => cents / cashScale(currency);
  String get amountText => '${formatCash(amount, currency)} $currency';

  GroupSpend copyWith({bool? isDeleted, String? by}) => GroupSpend(
    id: id,
    title: title,
    payer: payer,
    cents: cents,
    currency: currency,
    rate: rate,
    date: date,
    shares: shares,
    isPayment: isPayment,
    isDeleted: isDeleted ?? this.isDeleted,
    by: by ?? this.by,
  );

  /// Whether everyone who shares in it has the same part, give or take a cent.
  bool get isEqual {
    final parts = shares.values;
    return parts.reduce(max) - parts.reduce(min) <= 1;
  }

  Map<String, Object> toJson() => {
    'title': title,
    'payer': payer,
    'cents': cents,
    'currency': currency,
    'rate': rate,
    'date': date.toUtc().millisecondsSinceEpoch,
    // Always in the same order, so that two copies can be compared.
    'shares': {for (final id in shares.keys.toList()..sort()) id: shares[id]!},
    if (isPayment) 'payment': true,
    if (isDeleted) 'deleted': true,
    'by': by,
  };

  /// Null when it can't be understood, or doesn't add up.
  static GroupSpend? tryFromJson(String id, Object? json) {
    if (json is! Map) return null;
    final title = _text(json['title'], maxTitleLength);
    if (json
        case {
          'payer': final String payer,
          'cents': final int cents,
          'currency': final String currency,
          'rate': final num rate,
          'date': final int date,
          'shares': final Map shares,
          'by': final String by,
        }
        when title != null &&
            cents > 0 &&
            cents <= maxCents &&
            RegExp(r'^[A-Z]{3}$').hasMatch(currency) &&
            rate > 0 &&
            rate.isFinite &&
            date.abs() < 8640000000000000) {
      final had = {
        for (final e in shares.entries)
          if (e.value case final int part when part > 0) '${e.key}': part,
      };
      if (had.values.fold(0, (a, b) => a + b) != cents) return null;
      return GroupSpend(
        id: id,
        title: title,
        payer: payer,
        cents: cents,
        currency: currency,
        rate: rate.toDouble(),
        date: DateTime.fromMillisecondsSinceEpoch(date),
        shares: had,
        isPayment: json['payment'] == true,
        isDeleted: json['deleted'] == true,
        by: by,
      );
    }
    return null;
  }
}

/// Something someone wrote about one thing that was paid.
class GroupComment {
  const GroupComment({
    required this.id,
    required this.spend,
    required this.by,
    required this.text,
    required this.date,
    this.isDeleted = false,
  });

  static String newId() => 'c${_random(11)}';

  /// [spend] and [by] are the ids of what it's about and who wrote it.
  final String id, spend, by, text;
  final DateTime date;

  /// That it was here stays, so that other phones hear about it. The words
  /// don't.
  final bool isDeleted;

  GroupComment copyWith({bool? isDeleted}) => GroupComment(
    id: id,
    spend: spend,
    by: by,
    text: text,
    date: date,
    isDeleted: isDeleted ?? this.isDeleted,
  );

  Map<String, Object> toJson() => {
    'spend': spend,
    'by': by,
    'text': isDeleted ? '-' : text,
    'date': date.toUtc().millisecondsSinceEpoch,
    if (isDeleted) 'deleted': true,
  };

  static GroupComment? tryFromJson(String id, Object? json) {
    if (json is! Map) return null;
    final text = _text(json['text'], maxCommentLength);
    if (json
        case {
          'spend': final String spend,
          'by': final String by,
          'date': final int date,
        }
        when text != null && date.abs() < 8640000000000000) {
      return GroupComment(
        id: id,
        spend: spend,
        by: by,
        text: text,
        date: DateTime.fromMillisecondsSinceEpoch(date),
        isDeleted: json['deleted'] == true,
      );
    }
    return null;
  }
}

/// How someone stands in a group, in cents of its currency.
class Standing {
  const Standing(this.person, this.paid, this.share, this.balance);
  final GroupPerson person;

  /// Everything they paid for, and their part of everything.
  final int paid, share;

  /// What they get back, or owe when it's negative. Counts payments between
  /// people too.
  final int balance;
}

/// [cents] that [from] should give [to].
typedef Debt = ({GroupPerson from, GroupPerson to, int cents});

/// Friends who share costs. It lives on the phone. With a [code] it's also
/// online, so that others can join and see the same.
class Group {
  const Group({
    required this.id,
    required this.name,
    required this.currency,
    required this.created,
    required this.me,
    required this.people,
    this.spends = const {},
    this.comments = const {},
    this.read = const {},
    this.code,
    this.wasOnline = false,
    this.unsent = const {},
  });

  /// Only means something on this phone.
  final int id;
  final String name, currency;
  final DateTime created;

  /// Which of the [people] uses this phone.
  final String me;

  /// Both by id. Includes people who are gone and spending that's deleted.
  final Map<String, GroupPerson> people;
  final Map<String, GroupSpend> spends;

  /// Also by id, and also with the deleted ones.
  final Map<String, GroupComment> comments;

  /// Which [comments] the user has seen. Stays on this phone.
  final Set<String> read;

  /// Null while it's only on this phone.
  final String? code;

  /// Whether the online copy has been seen, so if it's missing, someone
  /// deleted it.
  final bool wasOnline;

  /// Whether someone deleted it for everyone, which leaves this copy.
  bool get isLeftOver => code == null && wasOnline;

  /// What changed here that the online copy doesn't have yet, such as `info`
  /// or `people/p2`.
  final Set<String> unsent;

  Group copyWith({
    int? id,
    String? name,
    String? me,
    Map<String, GroupPerson>? people,
    Map<String, GroupSpend>? spends,
    Map<String, GroupComment>? comments,
    Set<String>? read,
    bool? wasOnline,
    Set<String>? unsent,
  }) => Group(
    id: id ?? this.id,
    name: name ?? this.name,
    currency: currency,
    created: created,
    me: me ?? this.me,
    people: people ?? this.people,
    spends: spends ?? this.spends,
    comments: comments ?? this.comments,
    read: read ?? this.read,
    code: code,
    wasOnline: wasOnline ?? this.wasOnline,
    unsent: unsent ?? this.unsent,
  );

  Set<String> _changed(String what) =>
      code == null ? const {} : {...unsent, what};

  Group renamed(String name) => copyWith(name: name, unsent: _changed('info'));

  /// Adds someone, or replaces them.
  Group withPerson(GroupPerson p) => copyWith(
    people: {...people, p.id: p},
    unsent: _changed('people/${p.id}'),
  );

  /// Adds spending, or replaces it.
  Group withSpend(GroupSpend s) => copyWith(
    spends: {...spends, s.id: s},
    unsent: _changed('spends/${s.id}'),
  );

  /// Adds a comment, or replaces it.
  Group withComment(GroupComment c) => copyWith(
    comments: {...comments, c.id: c},
    unsent: _changed('comments/${c.id}'),
  );

  /// Everything written about [spend], oldest first. Leaves out comments by
  /// someone this phone doesn't know about.
  List<GroupComment> commentsOn(GroupSpend spend) =>
      [
        for (final c in comments.values)
          if (c.spend == spend.id && !c.isDeleted && people.containsKey(c.by))
            c,
      ]..sort(
        (a, b) =>
            a.date == b.date ? a.id.compareTo(b.id) : a.date.compareTo(b.date),
      );

  /// How many of those the user hasn't seen.
  int unreadOn(GroupSpend spend) =>
      commentsOn(spend).where((c) => c.by != me && !read.contains(c.id)).length;

  int get unread => live.fold(0, (sum, s) => sum + unreadOn(s));

  /// After the user saw everything about [spend], or about everything.
  Group afterReading([GroupSpend? spend]) => copyWith(
    read: {
      ...read,
      for (final c in comments.values)
        if (c.by != me && (spend == null || c.spend == spend.id)) c.id,
    },
  );

  /// Ready to go online under [code], or null when it's no longer there.
  Group withCode(String? code) => Group(
    id: id,
    name: name,
    currency: currency,
    created: created,
    me: me,
    people: people,
    spends: spends,
    comments: comments,
    read: read,
    code: code,
    wasOnline: code == null,
    unsent: code == null
        ? const {}
        : {
            'info',
            for (final id in people.keys) 'people/$id',
            for (final id in spends.keys) 'spends/$id',
            for (final id in comments.keys) 'comments/$id',
          },
  );

  double get _scale => cashScale(currency);
  String money(int cents) =>
      '${formatCash(cents / _scale, currency)} $currency';

  /// What [s] comes to in the group's currency.
  int valueOf(GroupSpend s) => s.currency == currency
      ? s.cents
      : (s.amount * s.rate * _scale).clamp(1, maxCents).round();

  /// The same, for each person who shares in it.
  Map<String, int> partsOf(GroupSpend s) {
    // Every phone has to hand out leftover cents in the same order.
    final ids = s.shares.keys.toList()..sort();
    final parts = shareOut(valueOf(s), [for (final id in ids) s.shares[id]!]);
    return {for (final (i, id) in ids.indexed) id: parts[i]};
  }

  /// Everything that counts, newest first. Leaves out spending by or for
  /// someone this phone doesn't know about.
  List<GroupSpend> get live =>
      [
        for (final s in spends.values)
          if (!s.isDeleted &&
              people.containsKey(s.payer) &&
              s.shares.keys.every(people.containsKey))
            s,
      ]..sort(
        (a, b) =>
            a.date == b.date ? a.id.compareTo(b.id) : b.date.compareTo(a.date),
      );

  int get total =>
      live.fold(0, (sum, s) => s.isPayment ? sum : sum + valueOf(s));

  /// Everyone who's in it now, with the user first and then by name.
  List<GroupPerson> get members => _sorted(people.values.where((p) => !p.gone));

  List<GroupPerson> _sorted(Iterable<GroupPerson> list) =>
      list.toList()..sort((a, b) {
        if ((a.id == me) != (b.id == me)) return a.id == me ? -1 : 1;
        final names = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return names != 0 ? names : a.id.compareTo(b.id);
      });

  /// Everyone who's in it now, and anyone who left but still counts.
  List<Standing> get standings {
    final paid = <String, int>{}, share = <String, int>{};
    final balance = <String, int>{};
    void add(Map<String, int> to, String id, int cents) =>
        to[id] = (to[id] ?? 0) + cents;
    for (final s in live) {
      if (!s.isPayment) add(paid, s.payer, valueOf(s));
      add(balance, s.payer, valueOf(s));
      partsOf(s).forEach((id, part) {
        if (!s.isPayment) add(share, id, part);
        add(balance, id, -part);
      });
    }
    return [
      for (final p in _sorted(
        people.values.where((p) => !p.gone || balance.containsKey(p.id)),
      ))
        Standing(p, paid[p.id] ?? 0, share[p.id] ?? 0, balance[p.id] ?? 0),
    ];
  }

  /// The payments that make everyone even. Whoever owes the most pays whoever
  /// gets the most, so there are always fewer payments than people.
  List<Debt> get debts {
    final left = {for (final s in standings) s.person: s.balance};
    final result = <Debt>[];
    while (true) {
      final open =
          [
            for (final e in left.entries)
              if (e.value != 0) e,
          ]..sort(
            (a, b) => a.value != b.value
                ? a.value - b.value
                : a.key.id.compareTo(b.key.id),
          );
      if (open.length < 2) return result;
      final from = open.first, to = open.last;
      final cents = min(-from.value, to.value);
      result.add((from: from.key, to: to.key, cents: cents));
      left[from.key] = from.value + cents;
      left[to.key] = to.value - cents;
    }
  }

  /// What the user gets back, or owes when it's negative.
  int get myBalance =>
      standings.where((s) => s.person.id == me).firstOrNull?.balance ?? 0;

  /// Plain text to paste into a chat.
  String get summary {
    final debts = this.debts;
    return [
      name,
      'Total spent: ${money(total)}',
      for (final s in standings)
        if (s.paid > 0) '${s.person.name} paid ${money(s.paid)}',
      if (total > 0) debts.isEmpty ? 'Everyone is even' : 'To settle up:',
      for (final d in debts)
        '${d.from.name} pays ${d.to.name} ${money(d.cents)}',
    ].join('\n');
  }

  /// To paste into a chat with whoever should join.
  String get invitation =>
      'Join my group "$name" in Conversion Cat. Open Groups, tap Join, and '
      'type this code:\n${showGroupCode(code!)}';

  /// The part of it that's online, for `info`, `people/p2` and so on.
  Object part(String path) => switch (path.split('/')) {
    ['people', final id] => people[id]!.toJson(),
    ['spends', final id] => spends[id]!.toJson(),
    ['comments', final id] => comments[id]!.toJson(),
    _ => {
      'name': name,
      'currency': currency,
      'created': created.toUtc().millisecondsSinceEpoch,
    },
  };

  /// A group from its online copy, or null when that can't be understood. The
  /// user still has to say who they are.
  static Group? tryFromOnline(int id, String code, Object? online) {
    if (online
        case {
          'info': {
            'name': final Object name,
            'currency': final String currency,
            'created': final int created,
          },
        }
        when RegExp(r'^[A-Z]{3}$').hasMatch(currency) &&
            created.abs() < 8640000000000000) {
      final title = _text(name, maxNameLength);
      if (title == null) return null;
      return Group(
        id: id,
        name: title,
        currency: currency,
        created: DateTime.fromMillisecondsSinceEpoch(created),
        me: '',
        people: const {},
        code: code,
        wasOnline: true,
      ).merged(online as Map);
    }
    return null;
  }

  /// This with everything new from the [online] copy. What was changed here
  /// and hasn't been sent yet stays.
  Group merged(Map online) {
    final unsent = {...this.unsent};

    Map<String, T> join<T extends Object>(
      String kind,
      Map<String, T> mine,
      T? Function(String id, Object? json) read,
    ) {
      final theirs = online[kind] is Map ? online[kind] as Map : const {};
      // Nothing is ever taken away online, so if it's not there, it still has
      // to be sent. That can happen after restoring a backup.
      for (final id in mine.keys) {
        if (!theirs.containsKey(id)) unsent.add('$kind/$id');
      }
      return {
        ...mine,
        for (final e in theirs.entries)
          if (!unsent.contains('$kind/${e.key}'))
            '${e.key}': ?read('${e.key}', e.value),
      };
    }

    final people = join('people', this.people, GroupPerson.tryFromJson);
    final spends = join('spends', this.spends, GroupSpend.tryFromJson);
    final comments = join('comments', this.comments, GroupComment.tryFromJson);
    final info = online['info'];
    return copyWith(
      name: unsent.contains('info') || info is! Map
          ? name
          : _text(info['name'], maxNameLength) ?? name,
      people: people,
      spends: spends,
      comments: comments,
      wasOnline: true,
      unsent: unsent,
    );
  }

  /// After [sent] was, except for what has changed again since.
  Group afterSending(Group sent) => copyWith(
    wasOnline: true,
    unsent: {
      for (final path in unsent)
        if (!sent.unsent.contains(path) ||
            jsonEncode(part(path)) != jsonEncode(sent.part(path)))
          path,
    },
  );

  String encode() => jsonEncode({
    'id': id,
    'info': part('info'),
    'me': me,
    'people': {for (final p in people.values) p.id: p.toJson()},
    'spends': {for (final s in spends.values) s.id: s.toJson()},
    if (comments.isNotEmpty)
      'comments': {for (final c in comments.values) c.id: c.toJson()},
    if (read.isNotEmpty) 'read': read.toList(),
    'code': ?code,
    if (wasOnline) 'online': true,
    if (unsent.isNotEmpty) 'unsent': unsent.toList(),
  });

  /// Null when the saved data can't be understood.
  static Group? tryDecode(String saved) {
    try {
      final m = jsonDecode(saved) as Map<String, dynamic>;
      final code = m['code'] as String?;
      final g = tryFromOnline(m['id'] as int, code ?? '', m);
      final me = m['me'] as String;
      if (g == null || !g.people.containsKey(me)) return null;
      return Group(
        id: g.id,
        name: g.name,
        currency: g.currency,
        created: g.created,
        me: me,
        people: g.people,
        spends: g.spends,
        comments: g.comments,
        read: {
          for (final id in m['read'] as List? ?? const [])
            if (g.comments.containsKey(id)) '$id',
        },
        code: code,
        wasOnline: m['online'] == true,
        unsent: {
          for (final path in m['unsent'] as List? ?? const [])
            if (path == 'info' ||
                g.people.containsKey('$path'.replaceFirst('people/', '')) ||
                g.spends.containsKey('$path'.replaceFirst('spends/', '')) ||
                g.comments.containsKey('$path'.replaceFirst('comments/', '')))
              '$path',
        },
      );
    } catch (_) {
      return null;
    }
  }
}

/// 12 Dec, or 12 Dec 2025 when that was another year.
String groupDate(DateTime d) =>
    DateFormat(d.year == DateTime.now().year ? 'd MMM' : 'd MMM y').format(d);

/// 14:05, with the day in front when that wasn't today.
String commentTime(DateTime d) {
  final time = DateFormat('HH:mm').format(d), now = DateTime.now();
  final today = (d.year, d.month, d.day) == (now.year, now.month, now.day);
  return today ? time : '${groupDate(d)}, $time';
}
