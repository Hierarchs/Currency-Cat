import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/folder.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/folder_sheet.dart';
import '../widgets/motion.dart';
import '../widgets/tool.dart';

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
      return Entrance(
        trigger: open?.id,
        child: IndexedStack(
          index: open == null ? 0 : 1,
          sizing: StackFit.expand,
          children: [
            DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  const PillTabs(['Folders', 'Recent']),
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
        ),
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
    tool: Tool.folders,
    compact: true,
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
          padding: const EdgeInsets.all(14),
          onTap: () => onOpen(f.id),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 26,
                backgroundColor: Color(0xFFE2E6A6),
                foregroundColor: onPeach,
                child: Icon(Icons.folder_rounded),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.name, style: cardTitleStyle),
                    Text(
                      folderSubtitle(f),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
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
      tool: Tool.folders,
      beside: Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            onPressed: onClose,
            style: TextButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
              padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
            ),
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('All folders'),
          ),
          PopupMenuButton<_FolderAction>(
            tooltip: 'Folder options',
            style: IconButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
              fixedSize: const Size.square(48),
            ),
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
                const Text('Total spent', style: TextStyle(fontSize: 16)),
                ResultText(f.spentText),
                if (local != null)
                  Text(local, style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
        if (measured.isNotEmpty) ...[
          if (f.hasSpending) const SizedBox(height: 8),
          Panel(
            strong: !f.hasSpending,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Added up', style: TextStyle(fontSize: 16)),
                const SizedBox(height: 4),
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
          const Hint(
            'Nothing here yet. Add spending above, or tap the folder button '
            'next to any result or saved bill to put it here.',
          ),
        for (final s in f.items) ...[
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
            child: Row(
              children: [
                _face(s),
                const SizedBox(width: 12),
                Expanded(
                  child: _ItemText(
                    title: s.note.isEmpty ? s.question : s.note,
                    detail: [
                      DateFormat('d MMM').format(s.date),
                      if (s.note.isNotEmpty) s.question,
                    ].join(' · '),
                    value: f.valueOf(s),
                  ),
                ),
                PopupMenuButton<_ItemAction>(
                  tooltip:
                      'Options for ${s.note.isEmpty ? s.question : s.note}',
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
          ),
          const SizedBox(height: 8),
        ],
        if (f.hasSpending)
          const Hint(
            'Each amount keeps the exchange rate from the day you converted it '
            'or added the bill.',
          ),
      ],
    );
  }
}

/// The cat for the kind of thing it is.
Widget _face(SavedConversion s) {
  final tool = s.split == null ? s.conversion.kind.tool : Tool.split;
  return FaceIcon(tool.outfit, tool.color, size: 44);
}

class _ItemText extends StatelessWidget {
  const _ItemText({
    required this.title,
    required this.detail,
    required this.value,
  });
  final String title, detail, value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SideBySide(
        label: Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
        ),
        value: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      const SizedBox(height: 2),
      Text(
        detail,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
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
            tool: Tool.folders,
            compact: true,
            beside: recents.isEmpty
                ? null
                : TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainer,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                    ),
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
                Panel(
                  padding: EdgeInsets.zero,
                  child: CheckboxListTile(
                    contentPadding: const EdgeInsets.fromLTRB(8, 4, 18, 4),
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
                ),
                const SizedBox(height: 8),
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
        ColoredBox(
          color: Theme.of(context).colorScheme.surface,
          child: AnimatedSize(
            duration: motion,
            curve: easeOut,
            alignment: Alignment.topCenter,
            child: chosen.isEmpty
                ? const SizedBox(width: double.infinity)
                : SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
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
        ),
      ],
    );
  }
}
