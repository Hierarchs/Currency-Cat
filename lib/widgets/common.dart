import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../screens/shell.dart';
import 'cat.dart';
import 'favorites.dart';

/// Page frame: title, then the cat sitting on the first card.
class ToolPage extends StatelessWidget {
  const ToolPage({
    super.key,
    required this.title,
    required this.outfit,
    required this.children,
    this.beside,
    this.bottom,
    this.asleep = false,
  });
  final String title;
  final Outfit outfit;
  final List<Widget> children;

  /// Sits to the left of the cat.
  final Widget? beside;
  final PreferredSizeWidget? bottom;
  final bool asleep;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const ConverterMenu(),
      title: Text(title),
      bottom: bottom,
    ),
    body: PageBody(
      outfit: outfit,
      beside: beside,
      asleep: asleep,
      children: children,
    ),
  );
}

class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.outfit,
    required this.children,
    this.beside,
    this.asleep = false,
  });
  final Outfit outfit;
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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: beside ?? const SizedBox(),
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
  const Panel({super.key, required this.child, this.strong = false});
  final Widget child;
  final bool strong;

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
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}

const amountStyle = TextStyle(
  fontWeight: FontWeight.w900,
  fontSize: 38,
  height: 1.15,
  fontFeatures: [FontFeature.tabularFigures()],
);

class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.label = 'Amount',
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    style: amountStyle,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'[\d.,/ ¼½¾⅓⅔⅛⅜⅝⅞]')),
      LengthLimitingTextInputFormatter(18),
    ],
    decoration: InputDecoration(
      hintText: '0',
      semanticCounterText: '',
      labelText: label,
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

/// From card, swap button, to card.
class ConvertCards extends StatelessWidget {
  const ConvertCards({
    super.key,
    required this.from,
    required this.to,
    required this.onSwap,
    required this.conversion,
  });
  final Widget from, to;

  /// What the star saves. Null while there's no amount.
  final Conversion? conversion;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(child: from),
        Center(
          child: IconButton(
            tooltip: 'Swap',
            onPressed: onSwap,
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
              Expanded(child: to),
              FavoriteButton(conversion),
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
  });
  final String label, value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: const TextStyle(fontSize: 16))),
          const SizedBox(width: 12),
          Flexible(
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
