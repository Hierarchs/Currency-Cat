import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../logic/numbers.dart';
import '../screens/shell.dart';
import '../theme.dart';
import 'cat.dart';
import 'favorites.dart';
import 'folder_sheet.dart';
import 'motion.dart';
import 'scenery.dart';
import 'tool.dart';

/// Page frame: the title and the cat in a little landscape, with everything
/// else on a sheet that slides up over it.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.title,
    required this.tool,
    required this.children,
    this.beside,
    this.asleep = false,
    this.compact = false,
  });
  final String title;

  /// Decides the color and what the cat wears.
  final Tool tool;

  /// Sits under the title, to the left of the cat.
  final Widget? beside;
  final bool asleep;

  /// A shorter scene, for pages with tabs above.
  final bool compact;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final play = Entrance.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final inset = pageInset(context, box.maxWidth);
        return Stack(
          children: [
            // So pulling past the end doesn't show the section's color.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: box.maxHeight * .4,
              child: ColoredBox(color: surface),
            ),
            CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              paintOrder: SliverPaintOrder.lastIsTop,
              slivers: [
                SliverToBoxAdapter(
                  child: AnimatedBuilder(
                    animation: play,
                    // The sheet glides up as the page opens.
                    builder: (_, hero) => Padding(
                      padding: EdgeInsets.only(
                        bottom: 44 * (1 - easeOut.transform(play.value)),
                      ),
                      child: hero,
                    ),
                    child: _Hero(this, inset),
                  ),
                ),
                DecoratedSliver(
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(32),
                    ),
                  ),
                  sliver: SliverPadding(
                    padding: inset.copyWith(
                      top: 20,
                      bottom: 32 + MediaQuery.paddingOf(context).bottom,
                    ),
                    sliver: SliverFadeTransition(
                      opacity: play.drive(CurveTween(curve: easeOut)),
                      sliver: SliverList.list(children: children),
                    ),
                  ),
                ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ColoredBox(color: surface),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Side margins, wider on tablets so lines don't get too long.
EdgeInsets pageInset(BuildContext context, double width) {
  final safe = MediaQuery.paddingOf(context);
  final side = max(16.0, (width - 560) / 2);
  return EdgeInsets.only(
    left: max(side, safe.left + 16),
    right: max(side, safe.right + 16),
  );
}

class _Hero extends StatelessWidget {
  const _Hero(this.page, this.inset);
  final PageBody page;
  final EdgeInsets inset;

  @override
  Widget build(BuildContext context) {
    final position = Scrollable.of(context).position;
    return AnimatedBuilder(
      animation: position,
      // Scrolls away slower than the sheet, so the sheet slides over it.
      builder: (_, child) => Transform.translate(
        offset: Offset(0, max(0, position.pixels) * .4),
        child: child,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Runs on under the sheet, to show behind its round corners.
          Positioned.fill(bottom: -40, child: Scenery(page.tool.color)),
          Padding(
            padding: inset.copyWith(top: page.compact ? 0 : 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Enter(
                    from: const Offset(-16, 0),
                    end: .8,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: page.compact ? 14 : 0, // Clear of the tabs.
                        bottom: page.compact ? 18 : 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(page.title, style: pageTitleStyle),
                          if (page.beside != null) ...[
                            const SizedBox(height: 6),
                            page.beside!,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Pops up from behind the sheet.
                Enter(
                  from: const Offset(0, 80),
                  start: .15,
                  fade: false,
                  curve: Curves.easeOutBack,
                  child: Transform.translate(
                    offset: const Offset(-4, 7),
                    child: Cat(
                      page.tool.outfit,
                      size: page.compact ? 108 : 132,
                      asleep: page.asleep,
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

/// A rounded card. The [strong] one is charcoal and holds the answer.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.strong = false,
    this.onTap,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final bool strong;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final card = Material(
      color: !strong
          ? theme.colorScheme.surfaceContainer
          : light
          ? const Color(0xFF262522)
          : const Color(0xFF34312C),
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
    if (strong) return Theme(data: darkTheme, child: card);
    return onTap == null ? card : Pressable(child: card);
  }
}

/// Rows that belong together, on one card with hairlines between them.
class RowsCard extends StatelessWidget {
  const RowsCard(this.rows, {super.key});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const Divider(indent: 20, endIndent: 20),
          row,
        ],
      ],
    ),
  );
}

/// Pill-shaped tabs, for the top of a page. The highlight slides between them.
class PillTabs extends StatelessWidget {
  const PillTabs(this.labels, {super.key, this.controller});
  final List<String> labels;
  final TabController? controller;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: Padding(
        padding: pageInset(context, box.maxWidth).copyWith(top: 2, bottom: 4),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainer,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: IntrinsicWidth(
              child: TabBar(
                controller: controller,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                tabs: [for (final l in labels) Tab(text: l, height: 40)],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

const pageTitleStyle = TextStyle(
  fontWeight: FontWeight.w600,
  fontSize: 32,
  height: 1.1,
  letterSpacing: -.8,
);

const amountStyle = TextStyle(
  fontWeight: FontWeight.w600,
  fontSize: 40,
  height: 1.2,
  letterSpacing: -1,
);

/// The biggest text inside a card, below the amount.
const cardTitleStyle = TextStyle(
  fontWeight: FontWeight.w600,
  fontSize: 19,
  height: 1.25,
  letterSpacing: -.3,
);

/// The amount typed so far, or null if it's empty, zero or not a number.
double? parseTypedAmount(TextEditingController c) {
  final v = parseAmount(c.text);
  return v == 0 ? null : v;
}

/// Digits, separators and the fractions [parseAmount] understands.
final amountFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'[\d.,/ ¼½¾⅓⅔⅛⅜⅝⅞]')),
  LengthLimitingTextInputFormatter(18),
];

class AmountField extends StatefulWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.label = 'Amount',
    this.autofocus = false,
    this.isShowing,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String label;
  final bool autofocus;

  /// For boxes inside tabs: whether their tab is the open one.
  final bool Function()? isShowing;

  @override
  State<AmountField> createState() => AmountFieldState();
}

class AmountFieldState extends State<AmountField> {
  Set<AmountFieldState>? _fields;

  /// Whether the user can see this box right now.
  bool get isShowing =>
      Visibility.of(context) && (widget.isShowing?.call() ?? true);

  /// Replaces the amount, as if it had been typed.
  void fill(String text) {
    widget.controller.text = text;
    widget.onChanged(text);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fields = ShellScope.maybeOf(context)?.amountFields?..add(this);
  }

  @override
  void dispose() {
    _fields?.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    autofocus: widget.autofocus,
    onChanged: widget.onChanged,
    style: amountStyle,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: amountFormatters,
    decoration: InputDecoration(
      hintText: '0',
      semanticCounterText: '',
      labelText: widget.label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: const EdgeInsets.only(top: 4),
    ),
  );
}

/// A converted value. Shrinks to fit and copies on tap.
class ResultText extends StatelessWidget {
  const ResultText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () {
      Clipboard.setData(ClipboardData(text: text.replaceAll(',', '')));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Copied')));
    },
    child: RollingText(
      text,
      style: amountStyle,
      semanticsLabel: 'Result $text',
    ),
  );
}

/// An icon on a soft circle.
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color,
  });
  final String tooltip;
  final Widget icon;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: icon,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(46),
        foregroundColor: cs.onSurface,
        backgroundColor: color ?? cs.onSurface.withValues(alpha: .08),
        disabledBackgroundColor: cs.onSurface.withValues(alpha: .04),
      ),
    );
  }
}

/// Button showing the current unit or currency, opening a picker.
class PickButton extends StatelessWidget {
  const PickButton({
    super.key,
    required this.label,
    required this.onTap,
    this.shrink = false,
  });
  final String label;

  /// Makes a label that doesn't fit smaller, instead of cutting it off.
  final bool shrink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
      overflow: TextOverflow.ellipsis,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Pressable(
        child: Material(
          color: cs.onSurface.withValues(alpha: .08),
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 10, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: shrink
                          ? FittedBox(fit: BoxFit.scaleDown, child: text)
                          : text,
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.expand_more_rounded, size: 22),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// From card, swap button, to card. Also remembers what was converted.
class ConvertCards extends StatefulWidget {
  const ConvertCards({
    super.key,
    required this.from,
    required this.to,
    required this.onSwap,
    required this.each,
    required this.amount,
  });
  final Widget from, to;

  /// The conversion for an amount of 1.
  final Conversion each;

  /// Null while nothing usable has been typed.
  final double? amount;
  final VoidCallback onSwap;

  /// What the star and folder buttons save.
  Conversion? get conversion => switch (amount) {
    null || 0 => null,
    final v => each.withAmount(v),
  };

  @override
  State<ConvertCards> createState() => _ConvertCardsState();
}

class _ConvertCardsState extends State<ConvertCards> {
  Timer? _settle;

  @override
  void didUpdateWidget(ConvertCards old) {
    super.didUpdateWidget(old);
    final c = widget.conversion;
    if (c == old.conversion) return;
    // Wait for a pause, so half-typed amounts don't count.
    _settle?.cancel();
    if (c == null) return;
    final app = AppScope.of(context);
    _settle = Timer(const Duration(milliseconds: 1500), () => app.remember(c));
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final each = widget.each.each(AppScope.of(context).rates);
    return SwapCards(
      from: widget.from,
      to: each == null
          ? widget.to
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                widget.to,
                const SizedBox(height: 10),
                // The cards are always charcoal, so this needs their theme.
                Builder(
                  builder: (context) => Text(
                    each,
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
      onSwap: widget.onSwap,
      actions: [
        FavoriteButton(widget.conversion),
        FolderButton(widget.conversion),
      ],
    );
  }
}

/// Two cards with a swap button between them. The lower one has the answer.
class SwapCards extends StatefulWidget {
  const SwapCards({
    super.key,
    required this.from,
    required this.to,
    required this.onSwap,
    required this.actions,
  });
  final Widget from, to;
  final VoidCallback onSwap;

  /// Round buttons, down the side of the answer.
  final List<Widget> actions;

  @override
  State<SwapCards> createState() => _SwapCardsState();
}

class _SwapCardsState extends State<SwapCards> with WidgetsBindingObserver {
  Timer? _keyboardSettles;
  bool _keyboardUp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _keyboardSettles?.cancel();
    _focus.dispose();
    super.dispose();
  }

  /// The keyboard would cover the answer on most phones, so once it's up the
  /// cards move to the top of the page.
  @override
  void didChangeMetrics() {
    _keyboardSettles?.cancel();
    _keyboardSettles = Timer(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      final up = View.of(context).viewInsets.bottom > 0;
      if (up == _keyboardUp) return;
      _keyboardUp = up;
      if (up && _focus.hasFocus) {
        Scrollable.ensureVisible(context, duration: motion, curve: easeOut);
      }
    });
  }

  /// Knows when something in the cards is being typed in.
  final _focus = FocusNode(canRequestFocus: false, skipTraversal: true);

  /// Half turns so far, so the arrows keep spinning the same way.
  int _swaps = 0;

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _focus, child: _cards(context));

  Widget _cards(BuildContext context) => _Overlap(
    children: [
      // Leaves room for the button over the seam.
      Panel(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
        child: widget.from,
      ),
      Panel(
        strong: true,
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: widget.to),
            if (widget.actions.isNotEmpty) const SizedBox(width: 8),
            Column(spacing: 8, children: widget.actions),
          ],
        ),
      ),
      Pressable(
        depth: .9,
        child: Tooltip(
          message: 'Swap',
          child: Material(
            color: peach,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              // A ring of page color, as if cut out of both cards.
              side: BorderSide(
                color: Theme.of(context).colorScheme.surface,
                width: 5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                setState(() => _swaps++);
                widget.onSwap();
              },
              child: SizedBox.square(
                dimension: 60,
                child: AnimatedRotation(
                  turns: _swaps / 2,
                  duration: motion,
                  curve: Curves.easeOutBack,
                  child: const Icon(
                    Icons.swap_vert_rounded,
                    color: onPeach,
                    size: 28,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// Two cards, one above the other, with a button over the seam.
class _Overlap extends MultiChildRenderObjectWidget {
  const _Overlap({required super.children});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOverlap();
}

class _OverlapData extends ContainerBoxParentData<RenderBox> {}

class _RenderOverlap extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _OverlapData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _OverlapData> {
  static const _gap = 8.0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _OverlapData) child.parentData = _OverlapData();
  }

  @override
  void performLayout() {
    final top = firstChild!, bottom = childAfter(top)!, button = lastChild!;
    final width = constraints.maxWidth;
    final wide = BoxConstraints.tightFor(width: width);
    top.layout(wide, parentUsesSize: true);
    bottom.layout(wide, parentUsesSize: true);
    button.layout(const BoxConstraints(), parentUsesSize: true);
    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _OverlapData).offset = Offset(x, y);
    final seam = top.size.height + _gap / 2;
    place(top, 0, 0);
    place(bottom, 0, top.size.height + _gap);
    place(
      button,
      (width - button.size.width) / 2,
      seam - button.size.height / 2,
    );
    size = constraints.constrain(
      Size(width, top.size.height + _gap + bottom.size.height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Slides up a sheet. It takes its look from the app rather than from
/// [context], which may be inside a charcoal card.
Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: Navigator.of(context).context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 340),
        reverseDuration: Duration(milliseconds: 220),
        curve: easeOut,
      ),
      builder: builder,
    );

Future<T?> pickFromList<T>(
  BuildContext context,
  String title,
  List<(T, String)> options,
  T selected,
) => showSheet<T>(
  context,
  (context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .75,
    ),
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text(title, style: sheetTitleStyle),
        ),
        for (final (value, label) in options)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text(label),
            selected: value == selected,
            trailing: value == selected
                ? const Icon(Icons.check_rounded)
                : null,
            onTap: () => Navigator.pop(context, value),
          ),
      ],
    ),
  ),
);

const sheetTitleStyle = TextStyle(
  fontWeight: FontWeight.w600,
  fontSize: 24,
  letterSpacing: -.5,
);

/// Pills to pick one thing from. With [scroll] they stay on one line, for the
/// top of a page.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.scroll = false,
  });
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final (value, label) in options)
        ChoiceChip(
          label: Text(label),
          showCheckmark: false,
          selected: value == selected,
          onSelected: (_) => onChanged(value),
        ),
    ];
    if (!scroll) return Wrap(spacing: 8, runSpacing: 4, children: chips);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(spacing: 8, children: chips),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.count, this.action});
  final String text;

  /// Shown in a small badge.
  final int? count;

  /// A small button at the end of the line.
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    final title = Row(
      children: [
        Flexible(
          child: Text(
            text,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 21,
              letterSpacing: -.4,
            ),
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 8),
          Container(
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            padding: const EdgeInsets.symmetric(horizontal: 7),
            alignment: Alignment.center,
            decoration: const ShapeDecoration(
              color: peach,
              shape: StadiumBorder(),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                color: onPeach,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
    return switch (action) {
      null => Padding(
        padding: const EdgeInsets.fromLTRB(4, 28, 4, 12),
        child: title,
      ),
      // The button is taller than the text, so it needs less space around it.
      (final label, final onTap) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 0, 3),
        child: Row(
          children: [
            Expanded(child: title),
            const SizedBox(width: 8),
            TextButton(onPressed: onTap, child: Text(label)),
          ],
        ),
      ),
    };
  }
}

class ValueRow extends StatelessWidget {
  const ValueRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
    this.dense = false,
  });
  final String label, value;
  final VoidCallback? onTap;

  /// For use inside a card that already has its own padding.
  final bool dense;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: dense
          ? const EdgeInsets.symmetric(vertical: 5)
          : const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: SideBySide(
        label: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        value: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
    ),
  );
}

/// The value takes the width it needs, up to a point, and the label gets the
/// rest.
class SideBySide extends StatelessWidget {
  const SideBySide({super.key, required this.label, required this.value});
  final Widget label, value;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Row(
      children: [
        Expanded(child: label),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth * .58),
          child: value,
        ),
      ],
    ),
  );
}

/// Small print under the cards.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
    child: Text(
      text,
      style: TextStyle(
        height: 1.45,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// How old the rates are, with a manual update button.
class RatesStatus extends StatelessWidget {
  const RatesStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final date = DateFormat(
      'd\u00A0MMM\u00A0y', // Keeps the date on one line.
    ).format(app.rates.date);
    return Row(
      children: [
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            [
              'Rates last updated: $date',
              if (app.offline) "Couldn't get new rates. Using saved ones.",
            ].join('\n'),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        app.updating
            ? const SizedBox(
                width: 48,
                height: 48,
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              )
            : IconButton(
                tooltip: 'Update rates',
                onPressed: app.refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
      ],
    );
  }
}
