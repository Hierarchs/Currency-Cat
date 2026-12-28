import 'dart:convert';

import 'conversion.dart';
import 'folder.dart';
import 'group.dart';
import 'rates.dart';
import 'recipe.dart';
import 'split.dart';

/// Why a file can't be restored.
enum BackupProblem {
  /// Some other file, or one that was cut short.
  unreadable,

  /// Made by a version of the app that knows more than this one.
  tooNew,
}

class BackupException implements Exception {
  const BackupException(this.problem);
  final BackupProblem problem;
  @override
  String toString() => 'BackupException: ${problem.name}';
}

/// Everything the user has made or chosen. Rates and downloaded languages are
/// left out, since any phone can get those again.
class Backup {
  const Backup({
    required this.date,
    this.favorites = const [],
    this.folders = const [],
    this.splits = const [],
    this.groups = const [],
    this.recents = const [],
    this.recipe = const [],
    this.pinned,
    this.choices = const {},
    this.unreadable = 0,
  });

  final DateTime date;
  final List<Conversion> favorites;
  final List<Folder> folders;
  final List<BillSplit> splits;
  final List<Group> groups;
  final List<SavedConversion> recents;
  final List<RecipeLine> recipe;

  /// Null when the user never changed them.
  final List<String>? pinned;

  /// Last used currencies, units and languages.
  final Map<String, String> choices;

  /// How many things in the file couldn't be made sense of.
  final int unreadable;

  /// Whether there's nothing in it that would be missed.
  bool get isEmpty =>
      favorites.isEmpty &&
      folders.isEmpty &&
      splits.isEmpty &&
      groups.isEmpty &&
      recents.isEmpty &&
      recipe.isEmpty;

  static const _app = 'Conversion Cat';

  /// Goes up when older versions of the app couldn't read the file any more.
  static const _format = 1;

  String encode() => const JsonEncoder.withIndent(' ').convert({
    'app': _app,
    'format': _format,
    'date': date.toUtc().toIso8601String(),
    'favorites': [for (final c in favorites) jsonDecode(c.encode())],
    'folders': [for (final f in folders) jsonDecode(f.encode())],
    'splits': [for (final s in splits) jsonDecode(s.encode())],
    'groups': [for (final g in groups) jsonDecode(g.encode())],
    'recents': [for (final r in recents) r.toJson()],
    'recipe': [for (final l in recipe) l.toJson()],
    'pinned': ?pinned,
    'choices': choices,
  });

  /// Throws a [BackupException] if it isn't a backup. Skips anything inside
  /// that it can't read, so the rest isn't lost.
  factory Backup.decode(String file) {
    final Map<String, dynamic> m;
    final DateTime date;
    try {
      m = jsonDecode(file.replaceFirst('\uFEFF', '')) as Map<String, dynamic>;
      if (m['app'] != _app) throw const FormatException('Not a backup');
      if ((m['format'] as int) > _format) {
        throw const BackupException(BackupProblem.tooNew);
      }
      date = DateTime.parse(m['date'] as String).toLocal();
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException(BackupProblem.unreadable);
    }

    var unreadable = 0;
    List<T> read<T extends Object>(Object? list, T? Function(Object?) decode) {
      if (list is! List) return [];
      final known = [for (final item in list) ?decode(item)];
      unreadable += list.length - known.length;
      return known;
    }

    final folders = read(m['folders'], (f) {
      final folder = Folder.tryDecode(jsonEncode(f));
      if (folder != null) {
        unreadable += (f as Map)['items'].length - folder.items.length as int;
      }
      return folder;
    });
    final pinned = m['pinned'], choices = m['choices'];
    return Backup(
      date: date,
      favorites: read(
        m['favorites'],
        (c) => Conversion.tryDecode(jsonEncode(c)),
      ),
      folders: folders,
      splits: read(m['splits'], (s) => BillSplit.tryDecode(jsonEncode(s))),
      groups: read(m['groups'], (g) {
        final group = Group.tryDecode(jsonEncode(g));
        // The others may have changed things since, so theirs counts. What
        // they never got is sent anyway.
        return group?.copyWith(unsent: const {});
      }),
      recents: read(m['recents'], SavedConversion.tryFromJson),
      recipe: read(m['recipe'], RecipeLine.tryFromJson),
      pinned: pinned is List ? [...pinned.whereType<String>()] : null,
      choices: {
        if (choices is Map<String, dynamic>)
          for (final e in choices.entries)
            if (e.value case final String value) e.key: value,
      },
      unreadable: unreadable,
    );
  }

  /// This, plus whatever only [other] has. Where both have something, such as
  /// the same bill, this one's stays as it is.
  Backup adding(Backup other, Rates today) {
    final mine = {for (final f in folders) f.id};
    final theirs = {for (final f in other.folders) f.id: f};
    final bills = {for (final s in splits) s.id};
    final seen = {for (final r in recents) r.id};
    final joined = {
      for (final g in groups) ...[g.id, ?g.code],
    };
    return Backup(
      date: date,
      favorites: {...favorites, ...other.favorites}.toList(),
      folders: [
        for (final f in folders)
          theirs[f.id] == null ? f : _join(f, theirs[f.id]!, today),
        for (final f in other.folders)
          if (!mine.contains(f.id)) f,
      ],
      splits: _newestFirst(
        splits,
        other.splits.where((s) => !bills.contains(s.id)),
        (s) => s.date,
      ),
      groups: [
        ...groups,
        for (final g in other.groups)
          if (!joined.contains(g.id) && !joined.contains(g.code)) g,
      ],
      recents: _newestFirst(
        recents,
        other.recents.where((r) => !seen.contains(r.id)),
        (r) => r.date,
      ),
      recipe: recipe.isEmpty ? other.recipe : recipe,
      pinned: pinned == null
          ? other.pinned
          : {...pinned!, ...?other.pinned}.toList(),
      choices: {...other.choices, ...choices},
    );
  }

  static List<T> _newestFirst<T>(
    List<T> mine,
    Iterable<T> added,
    DateTime Function(T) date,
  ) => added.isEmpty
      ? mine
      : ([...mine, ...added]..sort((a, b) => date(b).compareTo(date(a))));

  /// The same folder on two phones. A bill still counts only once.
  static Folder _join(Folder mine, Folder other, Rates today) {
    final ids = {for (final s in mine.items) s.id};
    return mine.adding([
      for (final s in other.items)
        if (!ids.contains(s.id) &&
            (s.split == null || !mine.holdsSplit(s.split!.splitId)))
          s,
    ], today);
  }
}
