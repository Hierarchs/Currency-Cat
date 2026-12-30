import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/group_store.dart';
import '../logic/group.dart';
import '../theme.dart';
import '../widgets/comments.dart';
import '../widgets/common.dart';
import '../widgets/group_sheets.dart';
import '../widgets/motion.dart';
import '../widgets/photo.dart';
import '../widgets/tool.dart';
import 'receipt_screen.dart';

void _say(BuildContext context, String text, {VoidCallback? undo}) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          persist: false,
          action: undo == null
              ? null
              : SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );

String _balance(Group g) => switch (g.myBalance) {
  0 => g.debts.isEmpty ? 'Everyone is even' : "You're even",
  final cents when cents > 0 => 'You get back ${g.money(cents)}',
  final cents => 'You owe ${g.money(-cents)}',
};

/// All groups, or one open group.
class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key, required this.openId});

  /// The open group's id, or null for the list. The shell owns this so the
  /// back button can close a group.
  final ValueNotifier<int?> openId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: openId,
    builder: (context, id, _) {
      final groups = AppScope.of(context).groups;
      final open = groups.find(id);
      return Entrance(
        trigger: open?.id,
        child: open == null
            ? _GroupList(groups, onOpen: (id) => openId.value = id)
            : _GroupPage(
                open,
                key: ValueKey(open.id),
                onClose: () => openId.value = null,
              ),
      );
    },
  );
}

class _GroupList extends StatelessWidget {
  const _GroupList(this.groups, {required this.onOpen});
  final GroupStore groups;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) => PageBody(
    title: 'Groups',
    tool: Tool.groups,
    children: [
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () async {
                final g = await newGroup(context);
                if (g == null) return;
                groups.put(g);
                onOpen(g.id);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('New group'),
            ),
          ),
          if (groups.server != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final id = await joinGroup(context);
                  if (id != null) onOpen(id);
                },
                child: const Text('Join'),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      if (groups.all.isEmpty)
        const Panel(
          child: Text(
            'See how much everyone has spent, and who owes whom.\n\n'
            'Make a group for a trip or a shared home, and put in what each '
            'person pays, by hand or from a receipt.',
            style: TextStyle(fontSize: 16),
          ),
        ),
      for (final g in groups.all) ...[
        Panel(
          padding: const EdgeInsets.all(14),
          onTap: () => onOpen(g.id),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: Tool.groups.color,
                foregroundColor: onPeach,
                child: const Icon(Icons.group_rounded),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.name, style: cardTitleStyle),
                    Text(
                      [
                        g.members.length == 1
                            ? '1 person'
                            : '${g.members.length} people',
                        if (g.total > 0) _balance(g),
                      ].join(' · '),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (g.unread > 0) ...[
                      const SizedBox(height: 6),
                      NewComments(g.unread),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ],
  );
}

enum _GroupAction { rename, copy, remove, deleteForEveryone }

enum _SpendAction { edit, delete }

class _GroupPage extends StatefulWidget {
  const _GroupPage(this.group, {super.key, required this.onClose});
  final Group group;
  final VoidCallback onClose;

  @override
  State<_GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<_GroupPage> {
  Group get _group => widget.group;
  late final GroupStore _store = AppScope.read(context).groups;

  /// Follows what others change, but only while someone is looking.
  late final AppLifecycleListener _app;
  VoidCallback? _stopWatching;
  bool _onScreen = true, _inFront = true;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(
      onHide: () => _look(inFront: false),
      onShow: () => _look(inFront: true),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onScreen = Visibility.of(context);
    _look();
  }

  @override
  void didUpdateWidget(_GroupPage old) {
    super.didUpdateWidget(old);
    if (old.group.code != _group.code) {
      _stopWatching?.call();
      _stopWatching = null;
      _look();
    }
  }

  void _look({bool? inFront}) {
    _inFront = inFront ?? _inFront;
    if (_onScreen && _inFront) {
      _stopWatching ??= _store.watch(_group.id);
    } else {
      _stopWatching?.call();
      _stopWatching = null;
    }
  }

  @override
  void dispose() {
    _stopWatching?.call();
    _app.dispose();
    super.dispose();
  }

  /// Changes the group as it is now, which may be newer than what's on screen
  /// when a sheet was opened.
  void _change(Group Function(Group) change) {
    final now = _store.find(_group.id);
    if (now != null) _store.put(change(now));
  }

  Future<void> _onAction(_GroupAction action) async {
    switch (action) {
      case _GroupAction.rename:
        final name = await askName(
          context,
          title: 'Rename group',
          name: _group.name,
        );
        if (name != null) _change((g) => g.renamed(name));
      case _GroupAction.copy:
        Clipboard.setData(ClipboardData(text: _group.summary));
        _say(context, 'Copied. Paste it into a chat to share it.');
      case _GroupAction.remove:
        final before = _store.all, name = _group.name;
        widget.onClose();
        _store.remove(_group.id);
        _say(
          context,
          _group.code == null
              ? 'Deleted "$name"'
              : 'Took "$name" off this phone',
          undo: () => _store.all = before,
        );
      case _GroupAction.deleteForEveryone:
        await _deleteForEveryone();
    }
  }

  Future<void> _deleteForEveryone() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete for everyone?'),
        content: const Text(
          'This deletes the group online and takes it off this phone. Others '
          "keep the copy on their phones, but it won't be shared any more. "
          "You can't undo this.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context), name = _group.name;
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    try {
      await _store.deleteForEveryone(_group);
      say('Deleted "$name" for everyone');
    } catch (e) {
      debugPrint('Could not delete a group: $e');
      say("Couldn't delete it. This needs internet.");
    }
  }

  Future<void> _spend({GroupSpend? spend, bool isNew = true}) async {
    final s = await editSpend(context, _group, spend: spend, isNew: isNew);
    if (s != null) _change((g) => g.withSpend(s));
  }

  Future<void> _scan() async {
    final app = AppScope.read(context);
    final path = await choosePhoto(context, PhotoUse.receipt);
    if (path == null || !mounted) return;
    final people = _group.members;
    final bill = await ReceiptScreen.open(context, path, [
      for (final p in people) nameIn(_group, p),
    ], fixed: true);
    if (bill == null || !mounted) return;
    app.choose('split_currency', bill.currency);
    await _spend(spend: spendFromBill(_group, bill, people));
  }

  void _delete(GroupSpend s) {
    _change((g) => g.withSpend(s.copyWith(isDeleted: true, by: g.me)));
    _say(
      context,
      'Deleted "${s.title}"',
      undo: () => _change((g) => g.withSpend(s)),
    );
  }

  void _settle(Debt d) {
    final paid = GroupSpend(
      id: GroupSpend.newId(),
      title: 'Paid back',
      payer: d.from.id,
      cents: d.cents,
      currency: _group.currency,
      date: DateTime.now(),
      shares: {d.to.id: d.cents},
      isPayment: true,
      by: _group.me,
    );
    _change((g) => g.withSpend(paid));
    _say(
      context,
      'Marked as paid',
      undo: () => _change((g) => g.withSpend(paid.copyWith(isDeleted: true))),
    );
  }

  Future<void> _onPerson(GroupPerson p) async {
    final change = await editPerson(context, _group, p);
    if (change != null) _change((g) => g.withPerson(change));
  }

  @override
  Widget build(BuildContext context) {
    final g = _group;
    final cs = Theme.of(context).colorScheme;
    final muted = TextStyle(color: cs.onSurfaceVariant);
    final live = g.live, standings = g.standings, debts = g.debts;
    final total = g.total;
    final others = {
      for (final s in live)
        if (s.currency != g.currency) s.currency,
    };
    return PageBody(
      title: g.name,
      tool: Tool.groups,
      beside: Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            onPressed: widget.onClose,
            style: TextButton.styleFrom(
              backgroundColor: cs.surfaceContainer,
              padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
            ),
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Groups'),
          ),
          PopupMenuButton<_GroupAction>(
            tooltip: 'Group options',
            style: IconButton.styleFrom(
              backgroundColor: cs.surfaceContainer,
              fixedSize: const Size.square(48),
            ),
            onSelected: _onAction,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: _GroupAction.rename,
                child: Text('Rename'),
              ),
              const PopupMenuItem(
                value: _GroupAction.copy,
                child: Text('Copy to share'),
              ),
              PopupMenuItem(
                value: _GroupAction.remove,
                child: Text(
                  g.code == null ? 'Delete group' : 'Take off this phone',
                ),
              ),
              if (g.code != null && _store.server != null)
                const PopupMenuItem(
                  value: _GroupAction.deleteForEveryone,
                  child: Text('Delete for everyone'),
                ),
            ],
          ),
        ],
      ),
      children: [
        Panel(
          strong: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Total spent', style: TextStyle(fontSize: 16)),
              ResultText(g.money(total)),
              if (live.isNotEmpty)
                Text(
                  _balance(g),
                  style: const TextStyle(
                    color: peach,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        if (_store.server != null) ...[
          const SizedBox(height: 8),
          _Sharing(g, _store),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _spend,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add spending'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _scan,
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('Scan a receipt'),
        ),
        SectionTitle('Who spent what', count: g.members.length),
        RowsCard([
          for (final s in standings)
            _PersonRow(g, s, total, onTap: () => _onPerson(s.person)),
        ]),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: g.members.length >= maxGroupPeople
              ? null
              : () async {
                  final p = await editPerson(context, g);
                  if (p != null) _change((g) => g.withPerson(p));
                },
          icon: const Icon(Icons.person_add_alt_rounded),
          label: const Text('Add someone'),
        ),
        if (debts.isNotEmpty) ...[
          const SectionTitle('Settle up'),
          RowsCard([
            // The user's own first.
            for (final d in debts)
              if (d.from.id == g.me || d.to.id == g.me) _debt(d),
            for (final d in debts)
              if (d.from.id != g.me && d.to.id != g.me) _debt(d),
          ]),
        ],
        if (live.isNotEmpty) SectionTitle('Spending', count: live.length),
        for (final s in live) ...[
          Panel(
            padding: const EdgeInsets.fromLTRB(20, 12, 4, 4),
            onTap: s.isPayment ? null : () => _spend(spend: s, isNew: false),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SideBySide(
                            label: Text(
                              s.title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            value: Text(
                              s.amountText,
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(_detail(s), style: muted),
                        ],
                      ),
                    ),
                    PopupMenuButton<_SpendAction>(
                      tooltip: 'Options for ${s.title}',
                      onSelected: (a) => switch (a) {
                        _SpendAction.edit => _spend(spend: s, isNew: false),
                        _SpendAction.delete => _delete(s),
                      },
                      itemBuilder: (_) => [
                        if (!s.isPayment)
                          const PopupMenuItem(
                            value: _SpendAction.edit,
                            child: Text('Edit'),
                          ),
                        const PopupMenuItem(
                          value: _SpendAction.delete,
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: CommentLine(g, s),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (others.isNotEmpty)
          const Hint(
            'Amounts in other currencies keep the exchange rate from the day '
            'they were added.',
          ),
      ],
    );
  }

  String _detail(GroupSpend s) {
    final g = _group;
    String name(String id, [String you = 'You']) =>
        id == g.me ? you : g.people[id]!.name;
    return [
      groupDate(s.date),
      if (s.isPayment)
        '${name(s.payer)} paid ${name(s.shares.keys.single, 'you')}'
      else ...[
        '${name(s.payer)} paid',
        if (s.shares.length == 1)
          'for ${name(s.shares.keys.single, 'you')}'
        else
          'for ${s.shares.length} people',
      ],
      if (s.currency != g.currency) g.money(g.valueOf(s)),
    ].join(' · ');
  }

  Widget _debt(Debt d) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
    // The button goes underneath when the text is large.
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d.from.id == _group.me
                    ? 'You pay ${d.to.name}'
                    : '${d.from.name} pays '
                          '${d.to.id == _group.me ? 'you' : d.to.name}',
                style: TextStyle(
                  fontSize: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                _group.money(d.cents),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: () => _settle(d),
            child: const Text('Mark as paid'),
          ),
        ],
      ),
    ),
  );
}

/// The code, and whether everyone sees the same.
class _Sharing extends StatelessWidget {
  const _Sharing(this.group, this.store);
  final Group group;
  final GroupStore store;

  @override
  Widget build(BuildContext context) {
    final g = group, code = g.code;
    final cs = Theme.of(context).colorScheme;
    final waiting = g.unsent.length;
    final (icon, status) = switch (store.statusOf(g)) {
      _ when code == null => (
        Icons.person_add_alt_rounded,
        g.isLeftOver
            ? 'Someone deleted this group for everyone. This copy is only on '
                  'your phone.'
            : 'Friends can join from their own phones, and everyone sees the '
                  'same.',
      ),
      GroupStatus.upToDate => (Icons.cloud_done_outlined, 'Up to date'),
      GroupStatus.sending => (Icons.cloud_upload_outlined, 'Sending…'),
      GroupStatus.offline => (
        Icons.cloud_off_rounded,
        switch (waiting) {
          0 => 'Offline. Shows what this phone saw last.',
          1 => 'Offline. 1 change will be sent later.',
          _ => 'Offline. $waiting changes will be sent later.',
        },
      ),
      GroupStatus.refused => (
        Icons.error_outline_rounded,
        "Couldn't be shared right now. Everything is safe on your phone.",
      ),
    };
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: () => showInvite(context, g.id),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Tool.groups.color,
            foregroundColor: onPeach,
            child: Icon(icon),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  code == null ? 'Invite friends' : showGroupCode(code),
                  style: cardTitleStyle,
                ),
                Text(status, style: TextStyle(color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow(this.group, this.standing, this.total, {this.onTap});
  final Group group;
  final Standing standing;
  final int total;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = standing, p = s.person;
    final me = p.id == group.me;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 20, 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: me ? peach : cs.surfaceContainerHighest,
              foregroundColor: me ? onPeach : cs.onSurface,
              child: ExcludeSemantics(
                child: Text(
                  p.name.characters.first.toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SideBySide(
                    label: Text(
                      me ? '${p.name} (you)' : p.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    value: RollingText(
                      group.money(s.paid),
                      semanticsLabel: 'spent ${group.money(s.paid)}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // How much of everything they paid for.
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: TweenAnimationBuilder(
                      tween: Tween(end: total == 0 ? 0.0 : s.paid / total),
                      duration: motion,
                      curve: easeOut,
                      builder: (_, part, _) => ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: part,
                          minHeight: 6,
                          color: me ? peach : cs.onSurfaceVariant,
                          backgroundColor: cs.surfaceContainerHighest,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (p.gone) 'Left',
                      if (s.balance > 0)
                        'Gets back ${group.money(s.balance)}'
                      else if (s.balance < 0)
                        'Owes ${group.money(-s.balance)}'
                      else
                        'Even',
                    ].join(' · '),
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
