import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../logic/numbers.dart';
import '../screens/shell.dart';
import 'cat.dart';
import 'favorites.dart';
import 'folder_sheet.dart';

/// Page frame: title and controls, with the cat sitting on the first card.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.title,
    required this.outfit,
    required this.children,
    this.beside,
    this.asleep = false,
  });
  final String title;
  final Outfit outfit;

  /// Sits under the title, to the left of the cat.
  final Widget? beside;
  final bool asleep;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: pageTitleStyle),
                        if (beside != null) ...[
                          const SizedBox(height: 6),
                          beside!,
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 12, right: 12),
                  child: Cat(outfit, size: 104, asleep: asleep),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.strong = false,
    this.onTap,
  });
  final Widget child;
  final bool strong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: strong ? cs.surfaceContainerHighest : cs.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: strong ? BorderSide.none : BorderSide(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

const pageTitleStyle = TextStyle(
  fontWeight: FontWeight.w900,
  fontSize: 30,
  height: 1.1,
);

const amountStyle = TextStyle(
  fontWeight: FontWeight.w900,
  fontSize: 38,
  height: 1.15,
  fontFeatures: [FontFeature.tabularFigures()],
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
      labelStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      border: InputBorder.none,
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
    onTap: () {
      Clipboard.setData(ClipboardData(text: text.replaceAll(',', '')));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Copied')));
    },
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(text, style: amountStyle, semanticsLabel: 'Result $text'),
    ),
  );
}

/// Button showing the current unit or currency, opening a picker.
class PickButton extends StatelessWidget {
  const PickButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Icon(Icons.expand_more_rounded),
        ],
      ),
    ),
  );
}

/// From card, swap button, to card. Also remembers what was converted.
class ConvertCards extends StatefulWidget {
  const ConvertCards({
    super.key,
    required this.from,
    required this.to,
    required this.onSwap,
    required this.conversion,
  });
  final Widget from, to;

  /// What the star and folder buttons save. Null while there's no amount.
  final Conversion? conversion;
  final VoidCallback onSwap;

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
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(child: widget.from),
        Center(
          child: IconButton(
            tooltip: 'Swap',
            onPressed: widget.onSwap,
            color: cs.primary,
            iconSize: 28,
            icon: const Icon(Icons.swap_vert_rounded),
          ),
        ),
        Panel(
          strong: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: widget.to),
              Column(
                children: [
                  FavoriteButton(widget.conversion),
                  FolderButton(widget.conversion),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<T?> pickFromList<T>(
  BuildContext context,
  String title,
  List<(T, String)> options,
  T selected,
) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .75,
    ),
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20),
          ),
        ),
        for (final (value, label) in options)
          ListTile(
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

class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final (value, label) in options)
        ChoiceChip(
          label: Text(label),
          showCheckmark: false,
          selected: value == selected,
          onSelected: (_) => onChanged(value),
        ),
    ],
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
    ),
  );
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
  final bool dense;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 5 : 13),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            flex: 2,
            child: Text(label, style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(width: 12),
          Flexible(
            flex: 3,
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
