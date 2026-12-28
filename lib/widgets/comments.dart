import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/group_store.dart';
import '../logic/group.dart';
import '../theme.dart';
import 'common.dart';
import 'group_sheets.dart';

/// How many comments the user hasn't seen, or nothing when that's none.
class NewComments extends StatelessWidget {
  const NewComments(this.count, {super.key, this.short = false});
  final int count;

  /// Whether it's clear from what's around it that these are comments.
  final bool short;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    final text = count == 1 ? '1 new comment' : '$count new comments';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: const ShapeDecoration(color: peach, shape: StadiumBorder()),
      child: Text(
        short ? '$count new' : text,
        semanticsLabel: text,
        style: const TextStyle(
          color: onPeach,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// The last comment on [spend], or a place to write the first.
class CommentLine extends StatelessWidget {
  const CommentLine(this.group, this.spend, {super.key});
  final Group group;
  final GroupSpend spend;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final comments = group.commentsOn(spend);
    final unread = group.unreadOn(spend);
    final last = comments.lastOrNull;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => showComments(context, group.id, spend.id),
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(
                last == null
                    ? Icons.add_comment_outlined
                    : Icons.chat_bubble_outline_rounded,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  last == null
                      ? 'Add a comment'
                      : '${nameIn(group, group.people[last.by]!)}: '
                            '${last.text.replaceAll(RegExp(r'\s+'), ' ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontWeight: unread > 0 ? FontWeight.w600 : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (unread > 0)
                NewComments(unread, short: true)
              else if (comments.length > 1)
                Text(
                  '${comments.length}',
                  semanticsLabel: '${comments.length} comments',
                  style: TextStyle(color: color),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Everything written about one thing that was paid, and a box to add to it.
Future<void> showComments(BuildContext context, int groupId, String spendId) =>
    showSheet<void>(context, (_) => _CommentsSheet(groupId, spendId));

class _CommentsSheet extends StatefulWidget {
  const _CommentsSheet(this.groupId, this.spendId);
  final int groupId;
  final String spendId;
  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  late final GroupStore _groups = AppScope.read(context).groups;
  final _text = TextEditingController();
  final _box = FocusNode();

  /// Deleted while this was open, so it can still be undone.
  GroupComment? _deleted;

  @override
  void dispose() {
    _text.dispose();
    _box.dispose();
    super.dispose();
  }

  /// Saves [c] into the group as it is now.
  void _save(GroupComment c) {
    final now = _groups.find(widget.groupId);
    if (now != null) _groups.put(now.withComment(c));
  }

  void _send(String me) {
    final text = clip(_text.text, maxCommentLength);
    if (text.isEmpty) return;
    _save(
      GroupComment(
        id: GroupComment.newId(),
        spend: widget.spendId,
        by: me,
        text: text,
        date: DateTime.now(),
      ),
    );
    setState(() {
      _deleted = null;
      _text.clear();
    });
    _box.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final groups = AppScope.of(context).groups;
    final g = groups.find(widget.groupId), s = g?.spends[widget.spendId];
    if (g == null || s == null) return const SizedBox.shrink();
    if (g.unreadOn(s) > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _groups.markRead(g.id, s);
      });
    }
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final comments = g.commentsOn(s);
    final deleted = _deleted;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            // Upside down, so the newest is what shows above the keyboard.
            child: ListView(
              reverse: true,
              shrinkWrap: true,
              children: [
                const SizedBox(height: 14),
                if (deleted != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('Comment deleted', style: TextStyle(color: muted)),
                        TextButton(
                          onPressed: () {
                            _save(deleted);
                            setState(() => _deleted = null);
                          },
                          child: const Text('Undo'),
                        ),
                      ],
                    ),
                  ),
                for (final c in comments.reversed)
                  _Comment(
                    g,
                    c,
                    key: ValueKey(c.id),
                    status: !g.unsent.contains('comments/${c.id}')
                        ? commentTime(c.date)
                        : groups.statusOf(g) == GroupStatus.sending
                        ? 'Sending…'
                        : 'Will be sent later',
                    onDelete: () {
                      _save(c.copyWith(isDeleted: true));
                      setState(() => _deleted = c);
                    },
                  ),
                if (comments.isEmpty && deleted == null)
                  Text(
                    [
                      'Say what this was for, or ask about it.',
                      if (g.code != null)
                        'Friends see it when they open the group. They '
                            "don't get a notification.",
                    ].join(' '),
                    style: const TextStyle(fontSize: 16, height: 1.4),
                  ),
                const SizedBox(height: 14),
                Text(
                  '${s.amountText} · ${groupDate(s.date)}',
                  style: TextStyle(color: muted),
                ),
                Text(s.title, style: sheetTitleStyle),
              ],
            ),
          ),
          if (s.isDeleted)
            Text(
              'Someone deleted this spending.',
              style: TextStyle(color: muted),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    focusNode: _box,
                    minLines: 1,
                    // Large text would push the comments off the screen.
                    maxLines: MediaQuery.textScalerOf(context).scale(10) > 14
                        ? 2
                        : 4,
                    keyboardType: TextInputType.text,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(maxCommentLength),
                    ],
                    onEditingComplete: () => _send(g.me),
                    decoration: const InputDecoration(
                      hintText: 'Write a comment',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Part of the box, so that tapping it keeps the keyboard open.
                TextFieldTapRegion(
                  child: ValueListenableBuilder(
                    valueListenable: _text,
                    builder: (_, text, _) => IconButton.filled(
                      tooltip: 'Send',
                      onPressed: text.text.trim().isEmpty
                          ? null
                          : () => _send(g.me),
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(52),
                      ),
                      icon: const Icon(Icons.arrow_upward_rounded),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Comment extends StatelessWidget {
  const _Comment(
    this.group,
    this.comment, {
    super.key,
    required this.status,
    required this.onDelete,
  });
  final Group group;
  final GroupComment comment;

  /// When it was written, or that it still has to be sent.
  final String status;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mine = comment.by == group.me;
    final small = TextStyle(fontSize: 13, color: cs.onSurfaceVariant);
    return Padding(
      padding: EdgeInsets.fromLTRB(mine ? 40 : 0, 8, mine ? 0 : 40, 0),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? cs.primary : cs.surfaceContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              comment.text,
              style: TextStyle(
                fontSize: 16,
                height: 1.35,
                color: mine ? cs.onPrimary : cs.onSurface,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '${nameIn(group, group.people[comment.by]!)} · $status',
                    style: small,
                  ),
                ),
                if (mine)
                  TextButton(
                    onPressed: onDelete,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(48, 36),
                    ),
                    child: const Text(
                      'Delete',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
