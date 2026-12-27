import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/folder.dart';
import '../widgets/cat.dart';
import '../widgets/common.dart';
import '../widgets/folder_sheet.dart';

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

/// All folders and recent conversions, or one open folder.
class FoldersScreen extends StatelessWidget {
  const FoldersScreen({super.key, required this.openId});

  /// The open folder's id, or null for the list. The shell owns this so the
  /// back button can close a folder.
  final ValueNotifier<int?> openId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: openId,
    builder: (context, id, _) {
      final folders = AppScope.of(context).folders;
      final open = folders.where((f) => f.id == id).firstOrNull;
      return IndexedStack(
        index: open == null ? 0 : 1,
        sizing: StackFit.expand,
        children: [
          DefaultTabController(
            length: 2,
            child: Column(
              children: [
                const TabBar(
                  tabs: [
                    Tab(text: 'Folders'),
                    Tab(text: 'Recent'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _FolderList(folders, onOpen: (id) => openId.value = id),
                      const _Recent(),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (open != null)
            _FolderPage(
              open,
              key: ValueKey(open.id),
              onClose: () => openId.value = null,
            ),
        ],
      );
    },
  );
}

class _FolderList extends StatelessWidget {
  const _FolderList(this.folders, {required this.onOpen});
  final List<Folder> folders;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) => PageBody(
    title: 'Folders',
    outfit: Outfit.archivist,
    beside: FilledButton.icon(
      onPressed: () async {
        final app = AppScope.of(context);
        final f = await editFolder(context);
        if (f == null) return;
        app.putFolder(f);
        onOpen(f.id);
      },
      icon: const Icon(Icons.add_rounded),
      label: const Text('New folder'),
    ),
    children: [
      if (folders.isEmpty)
        const Panel(
          child: Text(
            'Keep conversions together, like everything from one trip, and '
            'see the total.\n\n'
            'Make a folder here, or tap the folder button next to any result.',
            style: TextStyle(fontSize: 16),
          ),
        ),
      for (final f in folders) ...[
        Panel(
          onTap: () => onOpen(f.id),
          child: Row(
            children: [
              Icon(
                Icons.folder_rounded,
                size: 36,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(folderSubtitle(f)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    ],
  );
}

enum _FolderAction { edit, copy, delete }

enum _ItemAction { note, move, delete }

class _FolderPage extends StatelessWidget {
  const _FolderPage(this.folder, {super.key, required this.onClose});
  final Folder folder;
  final VoidCallback onClose;

  Future<void> _onFolder(BuildContext context, _FolderAction action) async {
    final app = AppScope.of(context);
    switch (action) {
      case _FolderAction.edit:
        final f = await editFolder(context, folder: folder);
        if (f != null) app.putFolder(f);
      case _FolderAction.copy:
        Clipboard.setData(ClipboardData(text: folder.summary));
        _say(context, 'Copied. Paste it into a chat to share it.');
      case _FolderAction.delete:
        final before = app.folders;
        onClose();
        app.folders = before.where((f) => f.id != folder.id).toList();
        _say(
          context,
          'Deleted "${folder.name}"',
          undo: () => app.folders = before,
        );
    }
  }

  Future<void> _onItem(
    BuildContext context,
    _ItemAction action,
    SavedConversion item,
  ) async {
    final app = AppScope.of(context);
    Folder without() => folder.copyWith(
      items: folder.items.where((s) => s.id != item.id).toList(),
    );
    switch (action) {
      case _ItemAction.note:
        final note = await showDialog<String>(
          context: context,
          builder: (_) => _NoteDialog(item.note),
        );
        if (note == null) return;
        app.putFolder(
          folder.copyWith(
            items: [
              for (final s in folder.items)
                s.id == item.id ? s.copyWith(note: note) : s,
            ],
          ),
        );
      case _ItemAction.move:
        final to = await pickFromList<Folder?>(context, 'Move to', [
          for (final f in app.folders)
            if (f.id != folder.id) (f, f.name),
        ], null);
        if (to == null) return;
        final before = app.folders;
        app.putFolder(without());
        app.putFolder(to.adding([item], app.rates));
        if (context.mounted) {
          _say(
            context,
            'Moved to ${to.name}',
            undo: () => app.folders = before,
          );
        }
      case _ItemAction.delete:
        final before = app.folders;
        app.putFolder(without());
        _say(context, 'Deleted', undo: () => app.folders = before);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = folder;
    final app = AppScope.of(context);
    final canMove = app.folders.length > 1;
    final canAddSplit = app.splits.any((s) => !f.holdsSplit(s.id));
    final local = f.spentLocally;
    final measured = f.measured;
    return PageBody(
      title: f.name,
      outfit: Outfit.archivist,
      beside: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            onPressed: onClose,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('All folders'),
          ),
          PopupMenuButton<_FolderAction>(
            tooltip: 'Folder options',
            onSelected: (a) => _onFolder(context, a),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _FolderAction.edit,
                child: Text('Name and currency'),
              ),
              PopupMenuItem(
                value: _FolderAction.copy,
                child: Text('Copy to share'),
              ),
              PopupMenuItem(
                value: _FolderAction.delete,
                child: Text('Delete folder'),
              ),
            ],
          ),
        ],
      ),
      children: [
        if (f.hasSpending || measured.isEmpty)
          Panel(
            strong: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Total spent',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                ResultText(f.spentText),
                if (local != null)
                  Text(local, style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
        if (measured.isNotEmpty) ...[
          if (f.hasSpending) const SizedBox(height: 12),
          Panel(
            strong: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Added up',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                for (final (label, total) in measured)
                  ValueRow(label: label, value: total, dense: true),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => addSpending(context, f),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add spending'),
        ),
        if (canAddSplit) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => addSplitTo(context, f),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Add a bill split'),
          ),
        ],
        const SizedBox(height: 12),
        if (f.items.isEmpty)
          const Text(
            'Nothing here yet. Add spending above, or tap the folder button '
            'next to any result or saved bill to put it here.',
            style: TextStyle(fontSize: 16),
          ),
        for (final s in f.items) ...[
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: _ItemText(
                    title: s.note.isEmpty ? s.question : s.note,
                    detail: [
                      DateFormat('d MMM').format(s.date),
                      if (s.note.isNotEmpty) s.question,
                    ].join(' · '),
                    value: f.valueOf(s),
                  ),
                ),
              ),
              PopupMenuButton<_ItemAction>(
                tooltip: 'Options for ${s.note.isEmpty ? s.question : s.note}',
                onSelected: (a) => _onItem(context, a, s),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: _ItemAction.note,
                    child: Text(s.note.isEmpty ? 'Add a note' : 'Edit note'),
                  ),
                  if (canMove)
                    const PopupMenuItem(
                      value: _ItemAction.move,
                      child: Text('Move to another folder'),
                    ),
                  const PopupMenuItem(
                    value: _ItemAction.delete,
                    child: Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
          const Divider(),
        ],
        if (f.hasSpending) ...[
          const SizedBox(height: 12),
          Text(
            'Each amount keeps the exchange rate from the day you converted it '
            'or added the bill.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _ItemText extends StatelessWidget {
  const _ItemText({
    required this.title,
    required this.detail,
    required this.value,
  });
  final String title, detail, value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Flexible(
        flex: 5,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              detail,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 10),
      Flexible(
        flex: 4,
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    ],
  );
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog(this.note);
  final String note;
  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _text = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, _text.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Note'),
    content: TextField(
      controller: _text,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(60)],
      onSubmitted: (_) => _done(),
      decoration: const InputDecoration(
        labelText: 'What was it?',
        hintText: 'Ramen',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _done, child: const Text('Save')),
    ],
  );
}

/// Past conversions, which can be ticked and filed together.
class _Recent extends StatefulWidget {
  const _Recent();
  @override
  State<_Recent> createState() => _RecentState();
}

class _RecentState extends State<_Recent> with AutomaticKeepAliveClientMixin {
  final _ticked = <int>{};

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = AppScope.of(context);
    final recents = app.recents;
    final chosen = recents.where((s) => _ticked.contains(s.id)).toList();
    final all = recents.isNotEmpty && chosen.length == recents.length;
    return Column(
      children: [
        Expanded(
          child: PageBody(
            title: 'Recent',
            outfit: Outfit.archivist,
            beside: recents.isEmpty
                ? null
                : TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => setState(() {
                      _ticked.clear();
                      if (!all) _ticked.addAll(recents.map((s) => s.id));
                    }),
                    child: Text(all ? 'Clear selection' : 'Select all'),
                  ),
            children: [
              if (recents.isEmpty)
                const Panel(
                  child: Text(
                    'Conversions you make will show up here, so you can save '
                    'them to a folder later.',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
              for (final s in recents) ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _ticked.contains(s.id),
                  onChanged: (on) => setState(
                    () => on! ? _ticked.add(s.id) : _ticked.remove(s.id),
                  ),
                  title: _ItemText(
                    title: s.conversion.question,
                    detail: DateFormat('d MMM, HH:mm').format(s.date),
                    value: s.answer,
                  ),
                ),
                const Divider(),
              ],
              if (recents.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      app.recents = [];
                      _say(
                        context,
                        'Recent conversions cleared',
                        undo: () => app.recents = recents,
                      );
                    },
                    child: const Text('Clear recent conversions'),
                  ),
                ),
            ],
          ),
        ),
        if (chosen.isNotEmpty)
          Material(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final saved = await saveToFolder(context, chosen);
                      if (saved && mounted) setState(_ticked.clear);
                    },
                    child: Text('Save ${chosen.length} to a folder'),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
