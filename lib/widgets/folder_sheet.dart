import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../logic/conversion.dart';
import '../logic/folder.dart';
import '../screens/shell.dart';
import 'common.dart';
import 'currency_picker.dart';

/// Files the current result into a folder.
class FolderButton extends StatelessWidget {
  const FolderButton(this.conversion, {super.key});
  final Conversion? conversion;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Save to a folder',
    color: Theme.of(context).colorScheme.primary,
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
Future<bool> saveToFolder(
  BuildContext context,
  List<SavedConversion> items,
) async {
  final app = AppScope.of(context);
  final shell = ShellScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final picked = await showModalBottomSheet<(Folder, String)>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _FolderPicker(items),
  );
  if (picked == null) return false;
  final (folder, note) = picked;
  app.putFolder(
    folder.adding([
      // Fresh ids, so the same conversion can be filed more than once.
      for (final s in items)
        SavedConversion(
          id: app.newId(),
          conversion: s.conversion,
          date: s.date,
          rates: s.rates,
          note: note.isEmpty ? s.note : note,
        ),
    ], app.rates),
  );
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

class _FolderPicker extends StatefulWidget {
  const _FolderPicker(this.items);
  final List<SavedConversion> items;
  @override
  State<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<_FolderPicker> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _choose(Folder f) => Navigator.pop(context, (f, _note.text.trim()));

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
    final items = widget.items;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const Text('Save to a folder', style: _sheetTitle),
          const SizedBox(height: 4),
          Text(
            items.length == 1
                ? '${items.first.conversion.question} = ${items.first.answer}'
                : '${items.length} conversions',
            style: const TextStyle(fontSize: 16),
          ),
          if (items.length == 1)
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [LengthLimitingTextInputFormatter(60)],
              decoration: const InputDecoration(
                labelText: 'What was it? (optional)',
                hintText: 'Ramen',
              ),
            ),
          const SizedBox(height: 12),
          for (final f in app.folders)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_rounded),
              title: Text(f.name, style: _rowTitle),
              subtitle: Text(folderSubtitle(f)),
              onTap: () => _choose(f),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.add_rounded),
            title: const Text('New folder', style: _rowTitle),
            onTap: () async {
              final f = await editFolder(context, currency: _suggestedCurrency);
              if (f != null && mounted) _choose(f);
            },
          ),
        ],
      ),
    );
  }
}

const _sheetTitle = TextStyle(fontWeight: FontWeight.w900, fontSize: 22);
const _rowTitle = TextStyle(fontWeight: FontWeight.w700, fontSize: 17);

String folderSubtitle(Folder f) {
  final n = f.items.length;
  return [
    n == 1 ? '1 conversion' : '$n conversions',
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

/// Types spending straight into [folder], without visiting the converter.
Future<void> addSpending(BuildContext context, Folder folder) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SpendingSheet(folder),
    );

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
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text('Add spending to ${folder.name}', style: _sheetTitle),
          const SizedBox(height: 12),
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
          if (currency != folder.currency)
            Text(
              usable ? '= ${c.answer(app.rates)}' : ' ',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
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
