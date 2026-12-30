import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../logic/numbers.dart';
import '../logic/split.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/currency_picker.dart';
import '../widgets/folder_sheet.dart';
import '../widgets/motion.dart';
import '../widgets/people_card.dart';
import '../widgets/photo.dart';
import '../widgets/share_arc.dart';
import '../widgets/tool.dart';
import 'receipt_screen.dart';

/// Bills bigger than this are typos, and would overflow the cent sums.
const _maxBill = 1e12;

class SplitScreen extends StatefulWidget {
  const SplitScreen({super.key});
  @override
  State<SplitScreen> createState() => SplitScreenState();
}

class _PersonFields {
  final name = TextEditingController();
  final value = TextEditingController();
  void dispose() {
    name.dispose();
    value.dispose();
  }
}

class SplitScreenState extends State<SplitScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);
  final _bill = TextEditingController();
  final _tip = TextEditingController();
  final _tax = TextEditingController();
  final _title = TextEditingController();

  /// Can hold more than [_count] people, so names come back if someone is
  /// removed by accident.
  final _people = [_PersonFields(), _PersonFields()];
  int _count = 2;
  SplitMode _mode = SplitMode.equal;

  /// The saved split being changed, if any.
  BillSplit? _editing;

  @override
  void dispose() {
    _tabs.dispose();
    for (final c in [_bill, _tip, _tax, _title]) {
      c.dispose();
    }
    for (final p in _people) {
      p.dispose();
    }
    super.dispose();
  }

  void _refresh([Object? _]) => setState(() {});

  void _setCount(int n) => setState(() {
    _count = n.clamp(minPeople, maxPeople);
    while (_people.length < _count) {
      _people.add(_PersonFields());
    }
  });

  static double _read(TextEditingController c) => parseAmount(c.text) ?? 0;

  /// What's on screen right now, complete or not.
  BillSplit _current(String currency) {
    final people = [
      for (final (i, p) in _people.take(_count).indexed)
        SplitPerson(
          p.name.text.trim().isEmpty
              ? defaultPersonName(i)
              : p.name.text.trim(),
          _mode == SplitMode.equal ? 0 : _read(p.value).clamp(0, _maxBill),
        ),
    ];
    // With no bill typed in, add up what everyone had.
    final bill = _mode == SplitMode.amounts && _bill.text.trim().isEmpty
        ? people.fold(0.0, (sum, p) => sum + p.value)
        : _read(_bill);
    final title = _title.text.trim();
    return BillSplit(
      id: _editing?.id ?? DateTime.now().microsecondsSinceEpoch,
      title: title.isEmpty ? 'Bill' : title,
      date: _editing?.date ?? DateTime.now(),
      currency: currency,
      bill: bill > _maxBill ? 0 : bill,
      taxPercent: _read(_tax).clamp(0, 1000),
      tipPercent: _read(_tip).clamp(0, 1000),
      mode: _mode,
      people: people,
    );
  }

  /// Gets ready for the next bill, keeping the people and tip.
  void _clear() => setState(() {
    _editing = null;
    _bill.clear();
    _title.clear();
    for (final p in _people) {
      p.value.clear();
    }
  });

  void _save(AppState app, BillSplit split) {
    FocusManager.instance.primaryFocus?.unfocus();
    app.putSplit(split);
    _clear();
    _tabs.animateTo(1);
  }

  /// Puts a whole bill on screen.
  void _fill(AppState app, BillSplit s) {
    String text(double v) => v == 0 ? '' : plainNumber(v);
    app.choose('split_currency', s.currency);
    _setCount(s.people.length);
    setState(() {
      _mode = s.mode;
      _bill.text = text(s.bill);
      _tax.text = text(s.taxPercent);
      _tip.text = text(s.tipPercent);
      _title.text = s.title;
      for (final (i, p) in s.people.indexed) {
        _people[i].name.text = p.name == defaultPersonName(i) ? '' : p.name;
        _people[i].value.text = text(p.value);
      }
    });
  }

  void _edit(AppState app, BillSplit s) {
    _fill(app, s);
    _editing = s;
    _tabs.animateTo(0);
  }

  Future<void> _scan(BuildContext context) async {
    final path = await choosePhoto(context, PhotoUse.receipt);
    if (path == null || !context.mounted) return;
    await scanned(path);
  }

  /// Reads the receipt in a photo, and fills in the bill from it.
  Future<void> scanned(String path) async {
    final app = AppScope.read(context);
    final names = _current('USD').people.map((p) => p.name).toList();
    final bill = await ReceiptScreen.open(context, path, names);
    if (bill == null || !mounted) return;
    _fill(app, bill);
    _tabs.animateTo(0);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PillTabs(const ['New split', 'Saved'], controller: _tabs),
      Expanded(
        child: TabBarView(
          controller: _tabs,
          children: [
            _form(context),
            _Saved(onEdit: _edit),
          ],
        ),
      ),
    ],
  );

  Widget _form(BuildContext context) {
    final app = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final currency = app.currencyChoice(
      'split_currency',
      app.currencyChoice('from', 'USD'),
    );
    final split = _current(currency);
    final shares = split.shares;
    final tip = _read(_tip);

    return PageBody(
      title: _editing == null ? 'Bill split' : 'Edit split',
      tool: Tool.split,
      compact: true,
      beside: _editing == null
          ? null
          : TextButton(
              onPressed: _clear,
              style: TextButton.styleFrom(
                backgroundColor: cs.surfaceContainer,
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              child: const Text('Cancel editing'),
            ),
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AmountField(
                controller: _bill,
                isShowing: () => _tabs.index == 0,
                label: 'Bill',
                onChanged: _refresh,
              ),
              Row(
                children: [
                  Flexible(
                    child: PickButton(
                      label:
                          '${currencyFlag(currency)}  $currency · '
                          '${currencyNames[currency]}',
                      onTap: () async {
                        final c = await pickCurrency(context, currency);
                        if (c != null) app.choose('split_currency', c);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: RoundButton(
                      tooltip: 'Scan a receipt',
                      icon: const Icon(Icons.photo_camera_outlined),
                      onPressed: () => _scan(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _Result(split, shares),
        const SizedBox(height: 8),
        PeopleCard(count: _count, onChanged: _setCount),
        const SectionTitle('Tip and tax'),
        ChoiceRow<double>(
          options: const [(0, 'No tip'), (10, '10%'), (15, '15%'), (20, '20%')],
          selected: tip,
          onChanged: (t) =>
              setState(() => _tip.text = t == 0 ? '' : plainNumber(t)),
        ),
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(child: _SmallField(_tip, 'Tip %', onChanged: _refresh)),
              const SizedBox(width: 10),
              Expanded(child: _SmallField(_tax, 'Tax %', onChanged: _refresh)),
            ],
          ),
        ),
        const SectionTitle('Who pays what'),
        ChoiceRow(
          options: [for (final m in SplitMode.values) (m, m.label)],
          selected: _mode,
          onChanged: (m) => setState(() {
            _mode = m;
            // Amounts make no sense as percents, or the other way round.
            for (final p in _people) {
              p.value.clear();
            }
          }),
        ),
        if (_mode == SplitMode.amounts)
          const Hint(
            'Enter what each person had. Tip and tax are shared to match. '
            'Leave the bill empty and it adds up for you.',
          ),
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.all(14),
          child: AnimatedSize(
            duration: motion,
            curve: easeOut,
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                for (final (i, p) in _people.take(_count).indexed) ...[
                  if (i > 0) const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: TextField(
                          controller: p.name,
                          onChanged: _refresh,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(40),
                          ],
                          decoration: InputDecoration(
                            labelText: 'Name',
                            hintText: defaultPersonName(i),
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                          ),
                        ),
                      ),
                      if (_mode != SplitMode.equal) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: _SmallField(
                            p.value,
                            _mode == SplitMode.percent ? 'Percent' : 'Had',
                            onChanged: _refresh,
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: RollingText(
                            formatCash(shares[i], currency),
                            semanticsLabel:
                                '${split.people[i].name} pays '
                                '${split.format(shares[i])}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SectionTitle('Save it'),
        Panel(
          padding: const EdgeInsets.all(14),
          child: TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            decoration: const InputDecoration(
              labelText: 'What was it for?',
              hintText: 'Dinner',
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          // Reads the fields again, since the title doesn't trigger a rebuild.
          onPressed: split.isComplete
              ? () => _save(app, _current(currency))
              : null,
          child: Text(_editing == null ? 'Save split' : 'Save changes'),
        ),
      ],
    );
  }
}

/// The answer, or what's still missing.
class _Result extends StatelessWidget {
  const _Result(this.split, this.shares);
  final BillSplit split;
  final List<double> shares;

  @override
  Widget build(BuildContext context) {
    final equal = split.mode == SplitMode.equal;
    final uneven = shares.first != shares.last;
    final left = split.unassigned;
    final amount = split.mode == SplitMode.percent
        ? '${formatNumber(left.abs())}%'
        : split.format(left.abs());
    final detail = [
      if (equal) 'Total ${split.format(split.total)}',
      if (split.tip > 0) 'tip ${formatCash(split.tip, split.currency)}',
      if (split.tax > 0) 'tax ${formatCash(split.tax, split.currency)}',
    ].join(' · ');
    return Panel(
      strong: true,
      child: Column(
        children: [
          ShareArc(
            split,
            shares,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  equal ? (uneven ? 'Each pays about' : 'Each pays') : 'Total',
                  style: const TextStyle(fontSize: 15),
                ),
                ResultText(split.format(equal ? shares.last : split.total)),
              ],
            ),
          ),
          if (left != 0)
            Text(
              left > 0 ? '$amount still to assign' : '$amount too much',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: peach,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (detail.isNotEmpty)
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
          if (equal && uneven)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                "It doesn't divide evenly, so the exact shares are below.",
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}

class _SmallField extends StatelessWidget {
  const _SmallField(this.controller, this.label, {required this.onChanged});
  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: amountFormatters,
    decoration: InputDecoration(
      labelText: label,
      hintText: '0',
      floatingLabelBehavior: FloatingLabelBehavior.always,
    ),
  );
}

enum _Action { edit, copy, delete }

/// Everything saved so far, newest first.
class _Saved extends StatelessWidget {
  const _Saved({required this.onEdit});
  final void Function(AppState app, BillSplit split) onEdit;

  void _do(BuildContext context, _Action action, BillSplit split) {
    final app = AppScope.of(context);
    void say(String text, [SnackBarAction? undo]) =>
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(text), action: undo, persist: false),
          );
    switch (action) {
      case _Action.edit:
        onEdit(app, split);
      case _Action.copy:
        Clipboard.setData(ClipboardData(text: split.summary));
        say('Copied. Paste it into a chat to share it.');
      case _Action.delete:
        final before = app.splits;
        app.splits = before.where((s) => s.id != split.id).toList();
        say(
          'Deleted "${split.title}"',
          SnackBarAction(label: 'Undo', onPressed: () => app.splits = before),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final splits = app.splits, folders = app.folders;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return PageBody(
      title: 'Saved splits',
      tool: Tool.split,
      compact: true,
      children: [
        if (splits.isEmpty)
          const Panel(
            child: Text(
              'Nothing saved yet. Fill in a bill, then tap Save split to keep '
              'it here.',
              style: TextStyle(fontSize: 16),
            ),
          ),
        for (final s in splits) ...[
          Panel(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title, style: cardTitleStyle),
                          Text(
                            DateFormat('d MMM y').format(s.date),
                            style: TextStyle(color: muted),
                          ),
                        ],
                      ),
                    ),
                    RoundButton(
                      tooltip: 'Save ${s.title} to a folder',
                      icon: const Icon(Icons.create_new_folder_outlined),
                      onPressed: () => saveSplitToFolder(context, s),
                    ),
                    PopupMenuButton<_Action>(
                      tooltip: 'Options for ${s.title}',
                      onSelected: (a) => _do(context, a, s),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: _Action.edit, child: Text('Edit')),
                        PopupMenuItem(
                          value: _Action.copy,
                          child: Text('Copy to share'),
                        ),
                        PopupMenuItem(
                          value: _Action.delete,
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ValueRow(label: 'Total', value: s.format(s.total), dense: true),
                const Divider(height: 13),
                for (final (i, share) in s.shares.indexed)
                  ValueRow(
                    label: s.people[i].name,
                    value: s.format(share),
                    dense: true,
                  ),
                if ([
                      for (final f in folders)
                        if (f.holdsSplit(s.id)) f.name,
                    ]
                    case final names when names.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'In ${names.join(', ')}',
                      style: TextStyle(color: muted),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
