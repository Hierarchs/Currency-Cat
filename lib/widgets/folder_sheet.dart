import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../logic/conversion.dart';
import '../logic/folder.dart';
import '../logic/split.dart';
import '../screens/shell.dart';
import 'common.dart';
import 'currency_picker.dart';
import 'motion.dart';

/// Files the current result into a folder.
class FolderButton extends StatelessWidget {
  const FolderButton(this.conversion, {super.key});
  final Conversion? conversion;

  @override
  Widget build(BuildContext context) => RoundButton(
    tooltip: 'Save to a folder',
    icon: const Icon(Icons.create_new_folder_outlined),
    onPressed: conversion == null
        ? null
        : () => saveToFolder(context, [
            AppScope.of(context).snapshot(conversion!),
          ]),
  );
}

/// Asks which folder, saves [items] there, and says so. Returns false if the
/// user backed out.
Future<bool> saveToFolder(BuildContext context, List<SavedConversion> items) =>
    _file(
      context,
      _FolderPicker(items: items),
      (app, folder, note, _) => [
        // Fresh ids, so the same conversion can be filed more than once.
        for (final s in items)
          s.copyWith(id: app.newId(), note: note.isEmpty ? null : note),
      ],
    );

/// The same for a bill, asking whose share to count.
Future<bool> saveSplitToFolder(BuildContext context, BillSplit split) => _file(
  context,
  _FolderPicker(split: split),
  (app, folder, _, person) => [
    SavedConversion.ofSplit(
      split,
      person,
      folder.currency,
      app.rates,
      id: app.newId(),
    ),
  ],
);

typedef _Picked = (Folder folder, String note, int person);

Future<bool> _file(
  BuildContext context,
  _FolderPicker picker,
  List<SavedConversion> Function(AppState, Folder, String note, int person)
  items,
) async {
  final app = AppScope.of(context);
  final shell = ShellScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final picked = await showSheet<_Picked>(context, (_) => picker);
  if (picked == null) return false;
  final (folder, note, person) = picked;
  app.putFolder(folder.adding(items(app, folder, note, person), app.rates));
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('Saved to ${folder.name}'),
        persist: false,
        action: SnackBarAction(
          label: 'Open',
          onPressed: () => shell.openFolder(folder.id),
        ),
      ),
    );
  return true;
}

/// Everyone's share of [split], then the whole bill, to choose from.
List<(int, String)> shareOptions(BillSplit split) => [
  for (final (i, p) in split.people.indexed)
    (i, '${p.name}: ${split.format(split.shareOf(i))}'),
  (BillSplit.wholeBill, 'Whole bill: ${split.format(split.total)}'),
];

class _FolderPicker extends StatefulWidget {
  const _FolderPicker({this.items = const [], this.split});
  final List<SavedConversion> items;

  /// The bill being filed, instead of [items].
  final BillSplit? split;
  @override
  State<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<_FolderPicker> {
  final _note = TextEditingController();

  /// Whose share of the bill counts. The first person is the user.
  int _person = 0;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _choose(Folder f) =>
      Navigator.pop(context, (f, _note.text.trim(), _person));

  /// The money side of what's being saved is the best guess at what the user
  /// wants their total in.
  String? get _suggestedCurrency {
    for (final s in widget.items) {
      final c = s.conversion;
      if (c.kind == Kind.currency) return c.to;
      if (c.kind == Kind.metals) return c.toMoney ? c.to : c.from;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final items = widget.items, split = widget.split;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const Text('Save to a folder', style: sheetTitleStyle),
          const SizedBox(height: 4),
          Text(
            split != null
                ? '${split.title}, ${split.format(split.total)}'
                : items.length == 1
                ? '${items.first.conversion.question} = ${items.first.answer}'
                : '${items.length} conversions',
            style: const TextStyle(fontSize: 16),
          ),
          if (split != null) ...[
            const SizedBox(height: 14),
            const Text('How much of it counts?', style: _rowTitle),
            const SizedBox(height: 8),
            ChoiceRow(
              options: shareOptions(split),
              selected: _person,
              onChanged: (p) => setState(() => _person = p),
            ),
          ],
          if (items.length == 1) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [LengthLimitingTextInputFormatter(60)],
              decoration: const InputDecoration(
                labelText: 'What was it? (optional)',
                hintText: 'Ramen',
              ),
            ),
          ],
          const SizedBox(height: 16),
          RowsCard([
            for (final f in app.folders)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: const Icon(Icons.folder_rounded),
                title: Text(f.name, style: _rowTitle),
                subtitle: Text(
                  split != null && f.holdsSplit(split.id)
                      ? 'Already here. Saving again replaces it.'
                      : folderSubtitle(f),
                ),
                onTap: () => _choose(f),
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(Icons.add_rounded),
              title: const Text('New folder', style: _rowTitle),
              onTap: () async {
                final f = await editFolder(
                  context,
                  currency: _suggestedCurrency,
                );
                if (f != null && mounted) _choose(f);
              },
            ),
          ]),
        ],
      ),
    );
  }
}

const _rowTitle = TextStyle(fontWeight: FontWeight.w500, fontSize: 17);

String folderSubtitle(Folder f) {
  final n = f.items.length;
  return [
    n == 1 ? '1 item' : '$n items',
    if (f.hasSpending) f.spentText,
  ].join(' · ');
}

/// Asks for a name and the currency to add up in. Returns the new or changed
/// folder without saving it, or null if the user backed out.
Future<Folder?> editFolder(
  BuildContext context, {
  Folder? folder,
  String? currency,
}) => showDialog<Folder>(
  context: context,
  builder: (_) => _FolderDialog(folder, currency),
);

class _FolderDialog extends StatefulWidget {
  const _FolderDialog(this.folder, this.currency);
  final Folder? folder;
  final String? currency;
  @override
  State<_FolderDialog> createState() => _FolderDialogState();
}

class _FolderDialogState extends State<_FolderDialog> {
  late final _name = TextEditingController(text: widget.folder?.name);
  String? _currency;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done(AppState app, String currency) {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    app.choose('folder_currency', currency);
    final old =
        widget.folder ?? Folder(id: app.newId(), name: '', currency: '');
    Navigator.pop(
      context,
      old.copyWith(
        name: name,
        currency: currency,
        items: [for (final s in old.items) s.withCurrency(currency, app.rates)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final currency =
        _currency ??
        widget.folder?.currency ??
        widget.currency ??
        app.currencyChoice('folder_currency', 'USD');
    return AlertDialog(
      title: Text(widget.folder == null ? 'New folder' : 'Edit folder'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _done(app, currency),
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'Japan trip',
            ),
          ),
          const SizedBox(height: 16),
          const Text('Add up spending in'),
          PickButton(
            label:
                '${currencyFlag(currency)}  $currency · ${currencyNames[currency]}',
            onTap: () async {
              final c = await pickCurrency(context, currency);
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
          onPressed: _name.text.trim().isEmpty
              ? null
              : () => _done(app, currency),
          child: Text(widget.folder == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}

/// Picks a saved bill split and whose share of it to count in [folder].
Future<void> addSplitTo(BuildContext context, Folder folder) async {
  final app = AppScope.of(context);
  final split = await pickFromList<BillSplit?>(context, 'Which bill?', [
    for (final s in app.splits)
      if (!folder.holdsSplit(s.id))
        (
          s,
          '${s.title}, ${s.format(s.total)}, '
              '${DateFormat('d MMM').format(s.date)}',
        ),
  ], null);
  if (split == null || !context.mounted) return;
  final person = await pickFromList<int?>(
    context,
    'How much of it counts?',
    shareOptions(split),
    null,
  );
  if (person == null) return;
  app.putFolder(
    folder.adding([
      SavedConversion.ofSplit(
        split,
        person,
        folder.currency,
        app.rates,
        id: app.newId(),
      ),
    ], app.rates),
  );
}

/// Types spending straight into [folder], without visiting the converter.
Future<void> addSpending(BuildContext context, Folder folder) =>
    showSheet<void>(context, (_) => _SpendingSheet(folder));

class _SpendingSheet extends StatefulWidget {
  const _SpendingSheet(this.folder);
  final Folder folder;
  @override
  State<_SpendingSheet> createState() => _SpendingSheetState();
}

class _SpendingSheetState extends State<_SpendingSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _picked;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Whatever was used last in this folder, most likely the local currency.
  String _lastUsed(AppState app) {
    for (final s in widget.folder.items) {
      final c = s.conversion;
      if (c.kind != Kind.currency) continue;
      final code = c.from == widget.folder.currency ? c.to : c.from;
      if (app.rates.has(code)) return code;
    }
    return widget.folder.currency;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final folder = widget.folder;
    final currency = _picked ?? _lastUsed(app);
    final v = parseTypedAmount(_amount);
    final c = v == null
        ? null
        : Conversion(Kind.currency, v, currency, folder.currency);
    final usable = c != null && c.usableWith(app.rates);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('Add spending to ${folder.name}', style: sheetTitleStyle),
          const SizedBox(height: 16),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AmountField(
                  controller: _amount,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                ),
                PickButton(
                  label:
                      '${currencyFlag(currency)}  $currency · ${currencyNames[currency]}',
                  onTap: () async {
                    final p = await pickCurrency(context, currency);
                    if (p != null && mounted) setState(() => _picked = p);
                  },
                ),
                if (currency != folder.currency) ...[
                  const SizedBox(height: 12),
                  RollingText(
                    usable ? '= ${c.answer(app.rates)}' : ' ',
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
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            decoration: const InputDecoration(
              labelText: 'What was it? (optional)',
              hintText: 'Ramen',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: !usable
                ? null
                : () {
                    app.putFolder(
                      folder.adding([
                        app.snapshot(c, note: _note.text.trim()),
                      ], app.rates),
                    );
                    Navigator.pop(context);
                  },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
