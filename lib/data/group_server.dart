import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// The link to the Firebase database that keeps shared groups. The README says
/// how to make one. Without it, groups stay on one phone.
///
/// It's not a secret: the database's own rules only let people in who know a
/// group's code.
const groupsLink = String.fromEnvironment('GROUPS_LINK');

/// Null when there's no link.
final GroupServer? onlineGroups = groupsLink.isEmpty
    ? null
    : FirebaseGroups(Uri.parse(groupsLink));

/// The server answered, but wouldn't do it.
class RefusedException implements Exception {
  const RefusedException(this.status);
  final int status;
  @override
  String toString() => 'RefusedException: HTTP $status';
}

/// Keeps groups online, each under its code.
abstract interface class GroupServer {
  /// Everything in a group, or null when there's none with that code.
  Future<Map<String, dynamic>?> get(String code);

  /// Saves parts of a group, all of them or none. The keys are paths, such as
  /// `people/p2`.
  Future<void> send(String code, Map<String, Object> parts);

  /// Deletes a group for everyone.
  Future<void> delete(String code);

  /// Says so once it's connected, and then whenever anyone changes the group.
  /// Ends or fails when the connection is lost.
  Stream<void> changes(String code);
}

/// Talks to a Firebase Realtime Database over plain HTTPS.
class FirebaseGroups implements GroupServer {
  FirebaseGroups(this.link, {http.Client? client})
    : _client = client ?? http.Client();

  final Uri link;
  final http.Client _client;

  static const _patience = Duration(seconds: 15);

  /// The server normally says it's still there about every 30 seconds.
  static const _silence = Duration(seconds: 75);

  Uri _url(String path, {bool silent = false}) {
    // Firebase's test server needs the ones in the link.
    final query = {...link.queryParameters, if (silent) 'print': 'silent'};
    return link.replace(
      path: '/groups/$path.json',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  static void _check(int status) {
    if (status >= 500) throw http.ClientException('HTTP $status');
    if (status >= 300) throw RefusedException(status);
  }

  @override
  Future<Map<String, dynamic>?> get(String code) async {
    final res = await _client.get(_url(code)).timeout(_patience);
    _check(res.statusCode);
    final group = jsonDecode(utf8.decode(res.bodyBytes));
    return group is Map<String, dynamic> ? group : null;
  }

  @override
  Future<void> send(String code, Map<String, Object> parts) async {
    final res = await _client
        .patch(
          _url(code, silent: true),
          body: jsonEncode({
            ...parts,
            // Tells the other phones, which only watch this.
            'changed': {'.sv': 'timestamp'},
          }),
        )
        .timeout(_patience);
    _check(res.statusCode);
  }

  @override
  Future<void> delete(String code) async {
    final res = await _client.delete(_url(code)).timeout(_patience);
    _check(res.statusCode);
  }

  @override
  Stream<void> changes(String code) async* {
    final request = http.Request('GET', _url('$code/changed'))
      ..headers['Accept'] = 'text/event-stream';
    final res = await _client.send(request).timeout(_patience);
    _check(res.statusCode);
    final lines = res.stream
        .timeout(_silence)
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      switch (line) {
        case 'event: put' || 'event: patch':
          yield null;
        case 'event: cancel' || 'event: auth_revoked':
          return;
      }
    }
  }
}
