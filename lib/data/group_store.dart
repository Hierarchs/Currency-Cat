import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/group.dart';
import 'group_server.dart';

/// Why someone can't join a group.
enum JoinProblem { noSuchGroup, offline, refused }

class JoinException implements Exception {
  const JoinException(this.problem);
  final JoinProblem problem;
  @override
  String toString() => 'JoinException: ${problem.name}';
}

/// How a shared group is doing. Without internet, changes wait on the phone.
enum GroupStatus { upToDate, sending, offline, refused }

/// Groups live on the phone, so everything works without internet. The shared
/// ones are matched up with their online copy whenever there is some.
class GroupStore extends ChangeNotifier {
  GroupStore(this.prefs, this.server);

  final SharedPreferences prefs;

  /// Null when this version of the app has nowhere to share groups.
  final GroupServer? server;

  List<Group>? _all;

  /// Most recently used first.
  List<Group> get all => _all ??= [
    for (final s in prefs.getStringList('groups') ?? const <String>[])
      ?Group.tryDecode(s),
  ];

  set all(List<Group> groups) {
    _all = List.unmodifiable(groups);
    prefs.setStringList('groups', [for (final g in groups) g.encode()]);
    notifyListeners();
  }

  /// Reads them again, after the background job may have sent something.
  void reload() => _all = null;

  Group? find(int? id) => all.where((g) => g.id == id).firstOrNull;

  /// Saves a change the user made, and sends it when it can.
  void put(Group group) {
    all = [group, ...all.where((g) => g.id != group.id)];
    sync(group.id);
  }

  /// Takes it off this phone. It stays online for everyone else.
  void remove(int id) => all = all.where((g) => g.id != id).toList();

  /// The same group with something new, without moving it to the front.
  void _update(Group group) {
    if (find(group.id)?.encode() == group.encode()) return;
    all = [for (final g in all) g.id == group.id ? group : g];
  }

  /// Remembers that the user saw the comments on [spend].
  void markRead(int id, GroupSpend spend) {
    final group = find(id);
    if (group != null) _update(group.afterReading(spend));
  }

  /// Gives [group] a code, so that others can join.
  void share(Group group) => put(group.withCode(newGroupCode()));

  /// Looks up a group someone else shared. It isn't on this phone until it's
  /// [put] there, with who the user is filled in.
  Future<Group> lookUp(String code, {required int id}) async {
    final Map<String, dynamic>? online;
    try {
      online = await server!.get(code);
    } on RefusedException {
      throw const JoinException(JoinProblem.refused);
    } catch (e) {
      debugPrint('Could not look up a group: $e');
      throw const JoinException(JoinProblem.offline);
    }
    return Group.tryFromOnline(id, code, online) ??
        (throw const JoinException(JoinProblem.noSuchGroup));
  }

  /// Deletes it for everyone. Throws when that didn't work.
  Future<void> deleteForEveryone(Group group) async {
    await server!.delete(group.code!);
    remove(group.id);
  }

  final _running = <int, Future<void>>{};
  final _asked = <int>{};
  final _failed = <int, GroupStatus>{};

  GroupStatus statusOf(Group group) =>
      _failed[group.id] ??
      (group.unsent.isEmpty ? GroupStatus.upToDate : GroupStatus.sending);

  /// Gets what's new and sends what's waiting. Never throws: what couldn't be
  /// sent stays marked for next time.
  Future<void> sync(int id) {
    if (server == null || find(id)?.code == null) return Future.value();
    _asked.add(id);
    return _running[id] ??= _sync(id);
  }

  Future<void> _sync(int id) async {
    GroupStatus? failed;
    try {
      // Asked again halfway means there may be something newer.
      while (_asked.remove(id)) {
        await _syncOnce(id);
      }
    } on RefusedException catch (e) {
      debugPrint('A group was refused: $e');
      failed = GroupStatus.refused;
    } catch (e) {
      debugPrint('Could not reach a group: $e');
      failed = GroupStatus.offline;
    }
    _asked.remove(id);
    unawaited(_running.remove(id));
    if (_failed[id] == failed) return;
    failed == null ? _failed.remove(id) : _failed[id] = failed;
    notifyListeners();
  }

  Future<void> _syncOnce(int id) async {
    final code = find(id)?.code;
    if (code == null) return;
    final online = await server!.get(code);
    // It can have changed or gone while waiting.
    var group = find(id);
    if (group == null || group.code != code) return;
    if (online != null) {
      group = group.merged(online);
    } else if (group.wasOnline) {
      return _update(group.withCode(null));
    }
    _update(group);
    if (group.unsent.isEmpty) return;
    await server!.send(code, {
      for (final path in group.unsent) path: group.part(path),
    });
    final now = find(id);
    if (now != null && now.code == code) _update(now.afterSending(group));
  }

  Future<void> syncAll() =>
      Future.wait([for (final g in all.toList()) sync(g.id)]);

  /// Whether something still has to be sent.
  bool get isWaiting => server != null && all.any((g) => g.unsent.isNotEmpty);

  /// Whether the last try didn't get through to some group.
  bool get isOffline => _failed.containsValue(GroupStatus.offline);

  /// Follows a group as others change it, until the result is called.
  VoidCallback watch(int id) {
    final code = find(id)?.code;
    if (server == null || code == null) return () {};
    final watch = _Watch(this, id, code)..start();
    return watch.stop;
  }
}

/// Listens for changes to one group. Every so often it tries again whatever
/// didn't work.
class _Watch {
  _Watch(this.store, this.id, this.code);
  final GroupStore store;
  final int id;
  final String code;

  /// Null when not connected.
  StreamSubscription<void>? _changes;
  Timer? _clock;

  void start() {
    _connect();
    _clock = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_changes == null) {
        _connect();
      } else if (store._failed.containsKey(id)) {
        // Sending can fail while this connection lives on.
        store.sync(id);
      }
    });
  }

  void _connect() {
    _changes = store.server!
        .changes(code)
        .listen(
          (_) => store.sync(id),
          onError: (Object e) => debugPrint('Stopped hearing a group: $e'),
          onDone: () {
            _changes = null;
            // Shows that there's no internet, or finds out there is.
            store.sync(id);
          },
        );
  }

  void stop() {
    _clock?.cancel();
    _changes?.cancel();
  }
}
