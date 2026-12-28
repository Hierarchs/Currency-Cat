import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../data/group_store.dart';
import '../logic/group.dart';
import '../logic/numbers.dart';
import '../logic/split.dart';
import 'common.dart';
import 'currency_picker.dart';
import 'motion.dart';
import 'people_card.dart';

const maxGroupPeople = maxPeople;

/// What this phone calls someone.
String nameIn(Group g, GroupPerson p) => p.id == g.me ? 'You' : p.name;

/// A name box that keeps to what fits online.
TextField _nameField(
  TextEditingController controller, {
  required String label,
  required String hint,
  required ValueChanged<String> onChanged,
  VoidCallback? onDone,
  bool autofocus = false,
}) => TextField(
  controller: controller,
  autofocus: autofocus,
  textCapitalization: TextCapitalization.words,
  textInputAction: onDone == null ? TextInputAction.next : TextInputAction.done,
  inputFormatters: [LengthLimitingTextInputFormatter(maxNameLength)],
  onChanged: onChanged,
  onSubmitted: onDone == null ? null : (_) => onDone(),
  decoration: InputDecoration(
    labelText: label,
    hintText: hint,
    floatingLabelBehavior: FloatingLabelBehavior.always,
  ),
);

/// Asks for a name, a currency and who the user is. Gives back the new group
/// without saving it, or null if the user backed out.
Future<Group?> newGroup(BuildContext context) =>
    showDialog<Group>(context: context, builder: (_) => const _NewGroup());

class _NewGroup extends StatefulWidget {
  const _NewGroup();
  @override
  State<_NewGroup> createState() => _NewGroupState();
}

class _NewGroupState extends State<_NewGroup> {
  late final _app = AppScope.read(context);
  final _name = TextEditingController();
  late final _me = TextEditingController(text: _app.choice('my_name', ''));
  late String _currency = _app.currencyChoice(
    'group_currency',
    _app.currencyChoice('folder_currency', 'USD'),
  );

  @override
  void dispose() {
    _name.dispose();
    _me.dispose();
    super.dispose();
  }

  bool get _ready => _name.text.trim().isNotEmpty && _me.text.trim().isNotEmpty;

  void _done() {
    if (!_ready) return;
    final me = GroupPerson(
      GroupPerson.newId(),
      clip(_me.text, maxNameLength),
      hasPhone: true,
    );
    _app
      ..choose('my_name', me.name)
      ..choose('group_currency', _currency);
    Navigator.pop(
      context,
      Group(
        id: _app.newId(),
        name: clip(_name.text, maxNameLength),
        currency: _currency,
        created: DateTime.now(),
        me: me.id,
        people: {me.id: me},
      ),
    );
  }

  void _refresh([Object? _]) => setState(() {});

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New group'),
    scrollable: true,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _nameField(
          _name,
          label: 'Name',
          hint: 'Japan trip',
          autofocus: true,
          onChanged: _refresh,
        ),
        const SizedBox(height: 14),
        _nameField(
          _me,
          label: 'Your name',
          hint: 'What friends call you',
          onChanged: _refresh,
          onDone: _done,
        ),
        const SizedBox(height: 16),
        const Text('Add up spending in'),
        PickButton(
          label:
              '${currencyFlag(_currency)}  $_currency · '
              '${currencyNames[_currency]}',
          onTap: () async {
            final c = await pickCurrency(context, _currency);
            if (c != null && mounted) setState(() => _currency = c);
          },
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _ready ? _done : null,
        child: const Text('Create'),
      ),
    ],
  );
}

/// Asks for a new name. Null if the user backed out.
Future<String?> askName(
  BuildContext context, {
  required String title,
  required String name,
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, name: name, hint: 'Japan trip'),
);

/// Adds someone, or changes [person]. Null if the user backed out.
Future<GroupPerson?> editPerson(
  BuildContext context,
  Group group, [
  GroupPerson? person,
]) async {
  final p = person;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(
      title: p == null
          ? 'Add someone'
          : p.id == group.me
          ? 'Your name'
          : p.name,
      name: p?.name ?? '',
      hint: 'Kai',
      other: p == null || p.id == group.me
          ? null
          : p.gone
          ? 'Bring back'
          : 'Remove from group',
      note: p == null
          ? "They don't need the app."
          : p.gone || p.id == group.me
          ? null
          : 'Whatever they paid or owe still counts after you remove them.',
    ),
  );
  if (name == null) return null;
  if (p == null) return GroupPerson(GroupPerson.newId(), name);
  // An empty name stands for the other button.
  return name.isEmpty ? p.copyWith(gone: !p.gone) : p.copyWith(name: name);
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.name,
    required this.hint,
    this.other,
    this.note,
  });
  final String title, name, hint;

  /// One more thing to do, which gives back an empty name.
  final String? other;
  final String? note;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    final name = clip(_name.text, maxNameLength);
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _nameField(
          _name,
          label: 'Name',
          hint: widget.hint,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onDone: _done,
        ),
        if (widget.note != null) Hint(widget.note!),
        if (widget.other != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: Text(widget.other!),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _name.text.trim().isEmpty ? null : _done,
        child: Text(widget.name.isEmpty ? 'Add' : 'Save'),
      ),
    ],
  );
}

EdgeInsets _sheetPadding(BuildContext context) => EdgeInsets.fromLTRB(
  20,
  0,
  20,
  24 + MediaQuery.viewInsetsOf(context).bottom,
);

/// Joins a group with its code. Gives back its id on this phone.
Future<int?> joinGroup(BuildContext context) =>
    showSheet<int>(context, (_) => const _JoinSheet());

class _JoinSheet extends StatefulWidget {
  const _JoinSheet();
  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  late final _app = AppScope.read(context);
  final _code = TextEditingController();
  late final _name = TextEditingController(text: _app.choice('my_name', ''));

  Group? _found;
  bool _busy = false;
  String? _problem;

  /// Who the user is, or null for someone new.
  String? _who;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final code = readGroupCode(_code.text);
    if (code == null) {
      return setState(
        () => _problem = 'A code has 9 letters and digits, like KX7-P3M-QRT.',
      );
    }
    final known = _app.groups.all.where((g) => g.code == code).firstOrNull;
    if (known != null) return Navigator.pop(context, known.id);
    setState(() {
      _busy = true;
      _problem = null;
    });
    Group? found;
    String? problem;
    try {
      found = await _app.groups.lookUp(code, id: _app.newId());
    } on JoinException catch (e) {
      problem = switch (e.problem) {
        JoinProblem.noSuchGroup =>
          'No group has that code. Check it with whoever sent it. If they '
              'just made it, their phone may still be offline.',
        JoinProblem.offline =>
          "Can't reach the group. You need internet to join, but not after "
              'that.',
        JoinProblem.refused => "Groups can't be reached right now.",
      };
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
      _found = found;
      // Most likely whoever has the same name.
      final name = _name.text.trim().toLowerCase();
      _who = found?.members
          .where((p) => p.name.toLowerCase() == name && !p.hasPhone)
          .firstOrNull
          ?.id;
    });
  }

  void _join() {
    final g = _found!;
    final name = clip(_name.text, maxNameLength);
    final me =
        g.people[_who]?.copyWith(hasPhone: true) ??
        GroupPerson(GroupPerson.newId(), name, hasPhone: true);
    _app.choose('my_name', me.name);
    // What was said before they came isn't news.
    _app.groups.put(g.copyWith(me: me.id).afterReading().withPerson(me));
    Navigator.pop(context, g.id);
  }

  @override
  Widget build(BuildContext context) {
    final g = _found;
    return ListView(
      shrinkWrap: true,
      padding: _sheetPadding(context),
      children: g == null ? _askCode(context) : _askWho(g),
    );
  }

  List<Widget> _askCode(BuildContext context) => [
    const Text('Join a group', style: sheetTitleStyle),
    const SizedBox(height: 16),
    TextField(
      controller: _code,
      autofocus: true,
      readOnly: _busy,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.done,
      inputFormatters: [LengthLimitingTextInputFormatter(20)],
      onChanged: (_) => setState(() => _problem = null),
      onSubmitted: (_) => _find(),
      style: amountStyle.copyWith(fontSize: 26),
      decoration: InputDecoration(
        labelText: 'Code',
        hintText: 'KX7-P3M-QRT',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        errorText: _problem,
        errorMaxLines: 5,
      ),
    ),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: _busy || _code.text.trim().isEmpty ? null : _find,
      child: Text(_busy ? 'Looking…' : 'Find group'),
    ),
    const Hint(
      'Whoever made the group can find the code at the top of it. Everyone in '
      'the group sees your name and what you add.',
    ),
  ];

  List<Widget> _askWho(Group g) {
    final isNew = _who == null;
    final full = g.members.length >= maxGroupPeople;
    return [
      Text(g.name, style: sheetTitleStyle),
      const SizedBox(height: 4),
      const Text('Which one are you?', style: TextStyle(fontSize: 16)),
      const SizedBox(height: 12),
      RowsCard([
        for (final p in g.members)
          _choice(
            p.name,
            p.hasPhone ? 'Already on a phone' : null,
            _who == p.id,
            () => setState(() => _who = p.id),
          ),
        if (!full)
          _choice(
            "I'm not on the list",
            null,
            isNew,
            () => setState(() => _who = null),
          ),
      ]),
      if (isNew && !full) ...[
        const SizedBox(height: 14),
        _nameField(
          _name,
          label: 'Your name',
          hint: 'What friends call you',
          onChanged: (_) => setState(() {}),
        ),
      ],
      const SizedBox(height: 16),
      FilledButton(
        onPressed: isNew && (full || _name.text.trim().isEmpty) ? null : _join,
        child: const Text('Join'),
      ),
    ];
  }

  Widget _choice(
    String name,
    String? detail,
    bool selected,
    VoidCallback onTap,
  ) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    title: Text(name),
    subtitle: detail == null ? null : Text(detail),
    selected: selected,
    trailing: selected ? const Icon(Icons.check_rounded) : null,
    onTap: onTap,
  );
}

/// Shows the code to give to friends, or offers to make one.
Future<void> showInvite(BuildContext context, int groupId) =>
    showSheet<void>(context, (_) => _InviteSheet(groupId));

class _InviteSheet extends StatelessWidget {
  const _InviteSheet(this.groupId);
  final int groupId;

  @override
  Widget build(BuildContext context) {
    final groups = AppScope.of(context).groups;
    final g = groups.find(groupId);
    if (g == null) return const SizedBox.shrink();
    final code = g.code;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      alignment: Alignment.topCenter,
      child: ListView(
        shrinkWrap: true,
        padding: _sheetPadding(context),
        children: [
          Text('Invite friends to ${g.name}', style: sheetTitleStyle),
          const SizedBox(height: 14),
          if (code == null) ...[
            const Text(
              'Get a code for this group and send it to your friends. They '
              'type it in on their own phone, and from then on everyone sees '
              'and adds to the same list.',
              style: TextStyle(fontSize: 16, height: 1.4),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => groups.share(g),
              child: const Text('Get a code'),
            ),
          ] else ...[
            Panel(
              strong: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Group code', style: TextStyle(fontSize: 16)),
                  Semantics(
                    label: code.split('').join(' '),
                    child: ExcludeSemantics(
                      child: ResultText(showGroupCode(code)),
                    ),
                  ),
                ],
              ),
            ),
            if (!g.wasOnline)
              Hint(
                groups.statusOf(g) == GroupStatus.sending
                    ? 'Putting the group online…'
                    : "You're offline. The code works once this phone has "
                          'been back online.',
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: g.invitation));
                Navigator.pop(context);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(
                      content: Text('Copied. Paste it into a chat.'),
                    ),
                  );
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy invitation'),
            ),
          ],
          const Hint(
            'Anyone with the code can see and change the group, so only give '
            'it to people you trust. Names, amounts, what they were for and '
            'comments are kept online, in a Google database. Receipt photos '
            'stay on your phone.',
          ),
        ],
      ),
    );
  }
}

/// A scanned receipt as spending, still to be checked and saved. The bill's
/// people are [people], in that order.
GroupSpend spendFromBill(Group g, BillSplit bill, List<GroupPerson> people) {
  final scale = cashScale(bill.currency);
  final shares = bill.shares;
  return GroupSpend(
    id: GroupSpend.newId(),
    title: bill.title,
    payer: g.me,
    cents: (bill.total * scale).round(),
    currency: bill.currency,
    date: bill.date,
    shares: {
      for (final (i, p) in people.indexed)
        if (shares[i] > 0) p.id: (shares[i] * scale).round(),
    },
    by: g.me,
  );
}

/// Adds spending or changes [spend]. Gives back what to save, or null if the
/// user backed out.
Future<GroupSpend?> editSpend(
  BuildContext context,
  Group group, {
  GroupSpend? spend,
  required bool isNew,
}) => showSheet<GroupSpend>(
  context,
  (_) => _SpendSheet(group, spend, isNew: isNew),
);

class _SpendSheet extends StatefulWidget {
  const _SpendSheet(this.group, this.spend, {required this.isNew});
  final Group group;
  final GroupSpend? spend;
  final bool isNew;
  @override
  State<_SpendSheet> createState() => _SpendSheetState();
}

class _SpendSheetState extends State<_SpendSheet> {
  late final _app = AppScope.read(context);
  Group get _group => widget.group;

  /// Everyone who can be picked: who's in it now, and whoever this was for.
  late final List<GroupPerson> _people = [
    ..._group.members,
    for (final p in _group.people.values)
      if (p.gone &&
          (p.id == widget.spend?.payer || widget.spend?.shares[p.id] != null))
        p,
  ];

  late final _amount = TextEditingController(
    text: switch (widget.spend) {
      final s? => _typed(s.cents, s.currency),
      null => '',
    },
  );
  late final _title = TextEditingController(text: widget.spend?.title);
  late String _currency = widget.spend?.currency ?? _lastUsed;
  late String _payer = widget.spend?.payer ?? _people.first.id;
  late bool _equal = widget.spend?.isEqual ?? true;
  late final Set<String> _for = {
    ...widget.spend?.shares.keys ?? _group.members.map((p) => p.id),
  };
  late final Map<String, TextEditingController> _had = {
    for (final p in _people)
      p.id: TextEditingController(
        text: switch (widget.spend?.shares[p.id]) {
          final cents? when !_equal => _typed(cents, _currency),
          _ => '',
        },
      ),
  };

  /// 6.5 as 6.50, the way it's on the bill.
  static String _typed(int cents, String currency) =>
      (cents / cashScale(currency)).toStringAsFixed(currencyDecimals(currency));

  /// Most likely the local currency.
  String get _lastUsed {
    final last = _group.live.where((s) => !s.isPayment).firstOrNull?.currency;
    return last != null && _app.rates.has(last) ? last : _group.currency;
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    for (final c in _had.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _refresh([Object? _]) => setState(() {});

  bool _tooMuch(double amount) =>
      amount * cashScale(_currency) > maxCents ||
      amount * (_rate ?? 1) * cashScale(_group.currency) > maxCents;

  /// What's typed in, complete or not.
  BillSplit get _bill {
    final people = [
      for (final p in _people)
        if (!_equal || _for.contains(p.id))
          SplitPerson(p.id, _equal ? 0 : parseAmount(_had[p.id]!.text) ?? 0),
    ];
    // With no amount typed in, add up what everyone had.
    final amount = !_equal && _amount.text.trim().isEmpty
        ? people.fold(0.0, (sum, p) => sum + p.value)
        : parseTypedAmount(_amount) ?? 0;
    return BillSplit(
      id: 0,
      title: '',
      date: DateTime.now(),
      currency: _currency,
      bill: _tooMuch(amount) ? 0 : amount,
      mode: _equal ? SplitMode.equal : SplitMode.amounts,
      people: people,
    );
  }

  /// What one [_currency] is worth in the group's. Null when that isn't known.
  double? get _rate {
    if (_currency == _group.currency) return 1;
    final old = widget.spend;
    if (old != null && !widget.isNew && old.currency == _currency) {
      return old.rate;
    }
    final rates = _app.rates;
    return rates.has(_currency) && rates.has(_group.currency)
        ? rates.convert(1, _currency, _group.currency)
        : null;
  }

  void _save(BillSplit bill, double rate) {
    final scale = cashScale(_currency), shares = bill.shares;
    final title = clip(_title.text, maxTitleLength);
    Navigator.pop(
      context,
      GroupSpend(
        id: widget.spend?.id ?? GroupSpend.newId(),
        title: title.isEmpty ? 'Spending' : title,
        payer: _payer,
        cents: (bill.total * scale).round(),
        currency: _currency,
        rate: rate,
        date: widget.spend?.date ?? DateTime.now(),
        shares: {
          for (final (i, p) in bill.people.indexed)
            if (shares[i] > 0) p.name: (shares[i] * scale).round(),
        },
        by: _group.me,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bill = _bill, rate = _rate;
    final shares = bill.shares, left = bill.unassigned;
    final cs = Theme.of(context).colorScheme;
    return ListView(
      shrinkWrap: true,
      padding: _sheetPadding(context),
      children: [
        Text(
          widget.isNew ? 'Add spending' : 'Edit spending',
          style: sheetTitleStyle,
        ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AmountField(
                controller: _amount,
                autofocus: widget.spend == null,
                onChanged: _refresh,
              ),
              PickButton(
                label:
                    '${currencyFlag(_currency)}  $_currency · '
                    '${currencyNames[_currency] ?? ''}',
                onTap: () async {
                  final c = await pickCurrency(context, _currency);
                  if (c != null && mounted) setState(() => _currency = c);
                },
              ),
              if (_currency != _group.currency) ...[
                const SizedBox(height: 12),
                RollingText(
                  bill.bill > 0 && rate != null
                      ? '= ${formatCash(bill.total * rate, _group.currency)} '
                            '${_group.currency}'
                      : ' ',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(maxTitleLength)],
          decoration: const InputDecoration(
            labelText: 'What was it? (optional)',
            hintText: 'Dinner',
          ),
        ),
        const _SheetHeading('Who paid?'),
        ChoiceRow<String>(
          options: [for (final p in _people) (p.id, nameIn(_group, p))],
          selected: _payer,
          onChanged: (id) => setState(() => _payer = id),
        ),
        const _SheetHeading('Who was it for?'),
        ChoiceRow<bool>(
          options: const [(true, 'Split equally'), (false, 'By amount')],
          selected: _equal,
          onChanged: (e) => setState(() => _equal = e),
        ),
        const SizedBox(height: 10),
        if (_equal)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final p in _people)
                FilterChip(
                  label: Text(nameIn(_group, p)),
                  checkmarkColor: cs.onPrimary,
                  color: WidgetStateProperty.resolveWith(
                    (s) => s.contains(WidgetState.selected)
                        ? cs.primary
                        : cs.surfaceContainerHighest,
                  ),
                  selected: _for.contains(p.id),
                  onSelected: (on) =>
                      setState(() => on ? _for.add(p.id) : _for.remove(p.id)),
                ),
            ],
          )
        else
          for (final p in _people) ...[
            // Read out as one: the name, then the amount.
            MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      nameIn(_group, p),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _had[p.id],
                      onChanged: _refresh,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: amountFormatters,
                      decoration: const InputDecoration(hintText: '0'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        Hint(switch (bill) {
          _ when rate == null =>
            "There's no exchange rate for this currency yet.",
          _ when bill.people.isEmpty => 'Pick at least one person.',
          _ when bill.bill == 0 => 'Enter how much it was.',
          _ when left > 0 => '${bill.format(left)} still to assign.',
          _ when left < 0 => '${bill.format(-left)} too much.',
          _ when _equal && bill.people.length > 1 =>
            shares.first == shares.last
                ? '${bill.format(shares.first)} each.'
                : 'About ${bill.format(shares.last)} each.',
          _ => 'Adds up to ${bill.format(bill.total)}.',
        }),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: bill.isComplete && rate != null
              ? () => _save(bill, rate)
              : null,
          child: Text(widget.isNew ? 'Add' : 'Save'),
        ),
      ],
    );
  }
}

class _SheetHeading extends StatelessWidget {
  const _SheetHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
    ),
  );
}
