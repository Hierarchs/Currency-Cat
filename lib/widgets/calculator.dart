import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/calculator.dart';
import '../theme.dart';
import 'common.dart';
import 'motion.dart';

/// What's in the calculator. It outlives the panel, so closing it to look
/// something up doesn't lose the sum.
class CalculatorModel extends ChangeNotifier {
  String expression = '';

  /// Just pressed equals, so a digit starts a new sum.
  bool _done = false;

  double? get value => calculate(expression);

  void press(String key) {
    if (key == '=') {
      final v = value;
      if (v == null) return;
      expression = calcText(v);
      _done = true;
    } else {
      final fresh = _done && (RegExp(r'^\d$').hasMatch(key) || key == '.');
      expression = pressKey(fresh ? '' : expression, key);
      _done = false;
    }
    notifyListeners();
  }
}

/// The calculator's place in the top bar, showing the last sum.
class CalculatorBar extends StatelessWidget {
  const CalculatorBar(
    this.model, {
    super.key,
    required this.open,
    required this.onTap,
  });
  final CalculatorModel model;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final e = model.expression, v = model.value;
        final answer = v == null ? '' : calcText(v);
        final text = open || e.isEmpty
            ? 'Calculator'
            : answer.isEmpty || answer == e
            ? prettyExpression(e)
            : '${prettyExpression(e)} = ${prettyExpression(answer)}';
        return Semantics(
          button: true,
          expanded: open,
          child: Material(
            color: cs.surfaceContainer,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 5, 5, 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: open || e.isEmpty
                                ? cs.onSurfaceVariant
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        child: AnimatedSwitcher(
                          duration: quick,
                          transitionBuilder: (child, a) =>
                              ScaleTransition(scale: a, child: child),
                          child: Icon(
                            open
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.calculate_outlined,
                            key: ValueKey(open),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The keypad that drops down from the top bar.
class CalculatorPanel extends StatelessWidget {
  const CalculatorPanel(
    this.model, {
    super.key,
    required this.useLabel,
    required this.onUse,
  });
  final CalculatorModel model;

  /// Names the screen the answer can go to, or null if it has no amount box.
  final String? useLabel;
  final ValueChanged<String> onUse;

  static const _rows = [
    ['C', '( )', '%', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '−'],
    ['1', '2', '3', '+'],
    ['0', '.', '⌫', '='],
  ];

  static const _spoken = {
    'C': 'Clear',
    '( )': 'Bracket',
    '%': 'Percent',
    '÷': 'Divide',
    '×': 'Times',
    '−': 'Minus',
    '+': 'Plus',
    '.': 'Point',
    '⌫': 'Delete',
    '=': 'Equals',
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            child: ListenableBuilder(
              listenable: model,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ..._display(cs),
                  const SizedBox(height: 8),
                  for (final row in _rows)
                    Row(
                      children: [
                        for (final k in row) Expanded(child: _key(cs, k)),
                      ],
                    ),
                  const SizedBox(height: 8),
                  _actions(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _display(ColorScheme cs) {
    final e = model.expression, v = model.value;
    final answer = v == null ? null : calcText(v);
    final stuck = v == null && RegExp(r'\d').hasMatch(e);
    Widget line(String text, TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(text, style: style),
    );
    return [
      line(e.isEmpty ? '0' : prettyExpression(e), amountStyle),
      line(
        stuck
            ? "That can't be worked out"
            : answer == null || answer == e
            ? ' '
            : '= ${prettyExpression(answer)}',
        TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w500,
          color: stuck ? cs.error : cs.tertiary,
        ),
      ),
    ];
  }

  Widget _key(ColorScheme cs, String k) {
    final (back, front) = k == '='
        ? (peach, onPeach)
        : RegExp(r'^[\d.]$').hasMatch(k)
        ? (cs.surfaceContainer, cs.onSurface)
        : (cs.surfaceContainerHighest, cs.onSurface);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Pressable(
        depth: .92,
        child: Material(
          color: back,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => model.press(k),
            child: SizedBox(
              height: 54,
              child: Center(
                child: k == '⌫'
                    ? Icon(
                        Icons.backspace_outlined,
                        color: front,
                        semanticLabel: 'Delete',
                      )
                    : FittedBox(
                        child: Text(
                          k,
                          semanticsLabel: _spoken[k],
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w500,
                            color: front,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final v = model.value;
    final text = v == null ? null : calcText(v);
    final copy = OutlinedButton(
      onPressed: text == null
          ? null
          : () {
              Clipboard.setData(ClipboardData(text: text.replaceAll('−', '-')));
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(const SnackBar(content: Text('Copied')));
            },
      child: const Text('Copy'),
    );
    if (useLabel == null) return copy;
    return Row(
      children: [
        copy,
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            // Amount boxes don't take negative numbers.
            onPressed: v == null || v < 0 ? null : () => onUse(text!),
            child: Text('Use in $useLabel', textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }
}
