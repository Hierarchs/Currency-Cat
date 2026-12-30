import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/backup.dart';
import '../widgets/common.dart';
import '../widgets/tool.dart';
import 'shell.dart';

final _day = DateFormat('d\u00A0MMM\u00A0y'); // Keeps the date on one line.
final _minute = DateFormat('d\u00A0MMM\u00A0y, HH:mm');

/// What to do with what's already on the phone.
enum _Restore { add, replace }

/// Saves everything to a file, and brings it back.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  /// While one of the phone's file screens is open.
  bool _busy = false;

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 6)),
    );

  Future<void> _during(Future<void> Function() work, String failed) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } catch (e) {
      debugPrint('$failed: $e');
      if (mounted) _say(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _during(() async {
    final app = AppScope.read(context);
    final backup = app.backUp();
    final day = DateFormat('yyyy-MM-dd').format(backup.date);
    final saved = await app.files.save(
      'conversion-cat-$day.json',
      backup.encode(),
    );
    if (!saved || !mounted) return;
    app.lastBackup = backup.date;
    _say('Backup saved');
  }, "Couldn't save the backup");

  Future<void> _open() => _during(() async {
    final app = AppScope.read(context);
    final file = await app.files.open();
    if (file == null || !mounted) return;
    final Backup backup;
    try {
      backup = Backup.decode(file);
    } on BackupException catch (e) {
      return _say(switch (e.problem) {
        BackupProblem.unreadable => "That isn't a Conversion Cat backup",
        BackupProblem.tooNew =>
          'That backup is from a newer version of the app. Update this one '
              'first.',
      });
    }
    final here = app.backUp();
    final how = await showSheet<_Restore>(
      context,
      (_) => _RestoreSheet(backup, here),
    );
    if (how == null || !mounted) return;
    await _restore(
      how == _Restore.add ? here.adding(backup, app.rates) : backup,
      'Backup restored',
    );
  }, "Couldn't open that file");

  Future<void> _restore(Backup backup, String done) async {
    final shell = ShellScope.of(context);
    await AppScope.read(context).restore(backup);
    shell.startOver();
    if (mounted) _say(done);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final here = app.backUp();
    final last = app.lastBackup, before = app.beforeRestore;
    return PageBody(
      title: 'Backup',
      tool: Tool.backup,
      beside: Text(
        last == null ? 'Not saved yet' : 'Last saved ${_day.format(last)}',
        style: const TextStyle(fontSize: 16),
      ),
      children: [
        Panel(
          strong: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('On this phone', style: cardTitleStyle),
              const SizedBox(height: 14),
              _Counts(here),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _busy || here.isEmpty ? null : _save,
                icon: const Icon(Icons.save_alt_rounded),
                label: const Text('Save a backup'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy ? null : _open,
          icon: const Icon(Icons.settings_backup_restore_rounded),
          label: const Text('Restore a backup'),
        ),
        if (before != null && !before.isEmpty) ...[
          const SizedBox(height: 10),
          Panel(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'What was here before you restored, on '
                  '${_minute.format(before.date)}, is kept for 30 days.',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: _busy
                      ? null
                      : () => _during(
                          () => _restore(before, 'Put back'),
                          "Couldn't put it back",
                        ),
                  child: const Text('Put it back'),
                ),
              ],
            ),
          ),
        ],
        const SectionTitle('Moving to a new phone'),
        Panel(
          child: Column(
            children: [
              for (final (i, step) in const [
                'Save a backup somewhere your new phone can reach, such as '
                    'Google Drive.',
                'Install Conversion Cat on the new phone.',
                'There, open Settings, then Backup and restore. Tap Restore a '
                    'backup, and pick the file.',
              ].indexed) ...[
                if (i > 0) const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: Tool.backup.color,
                      foregroundColor: const Color(0xFF232220),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          step,
                          style: const TextStyle(fontSize: 16, height: 1.35),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const Hint(
          'The file has your favorites, folders, bills, groups, recent '
          'conversions, recipe and settings. Languages for the translator have to be '
          "downloaded again. The file isn't locked with a password, so keep it "
          'somewhere only you can open.',
        ),
        if (defaultTargetPlatform == TargetPlatform.android)
          const Hint(
            'If backup is turned on in your phone\'s settings, Android also '
            'keeps a copy in your Google account by itself.',
          ),
      ],
    );
  }
}

/// How much there is of everything, in large numbers.
class _Counts extends StatelessWidget {
  const _Counts(this.backup);
  final Backup backup;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (n, one, many) in [
        (backup.favorites.length, 'favorite', 'favorites'),
        (backup.folders.length, 'folder', 'folders'),
        (backup.splits.length, 'bill', 'bills'),
        (backup.groups.length, 'group', 'groups'),
      ])
        Expanded(
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$n', style: amountStyle),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    n == 1 ? one : many,
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

/// Shows what's in the file, and asks what to do with what's already here.
class _RestoreSheet extends StatelessWidget {
  const _RestoreSheet(this.backup, this.here);
  final Backup backup, here;

  @override
  Widget build(BuildContext context) {
    final lost = backup.unreadable;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        const Text('Restore this backup?', style: sheetTitleStyle),
        const SizedBox(height: 4),
        Text(
          'Saved ${_minute.format(backup.date)}',
          style: const TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 16),
        Panel(strong: true, child: _Counts(backup)),
        if (lost > 0)
          Hint(
            lost == 1
                ? "One thing in it couldn't be read, and will be left out."
                : "$lost things in it couldn't be read, and will be left out.",
          ),
        const SizedBox(height: 16),
        if (here.isEmpty)
          FilledButton(
            onPressed: () => Navigator.pop(context, _Restore.replace),
            child: const Text('Restore'),
          )
        else ...[
          FilledButton(
            onPressed: () => Navigator.pop(context, _Restore.add),
            child: const Text("Add to what's on this phone"),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, _Restore.replace),
            child: const Text("Replace what's on this phone"),
          ),
          const Hint(
            'Adding keeps everything here and brings in what\'s missing. '
            'Replacing makes this phone match the backup.',
          ),
        ],
      ],
    );
  }
}
