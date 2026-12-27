import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/baking.dart';
import '../logic/conversion.dart';
import '../logic/numbers.dart';
import '../logic/recipe.dart';
import '../widgets/common.dart';
import '../widgets/tool.dart';
import 'unit_screen.dart';

class BakingScreen extends StatelessWidget {
  const BakingScreen({super.key, this.preset});
  final Conversion? preset;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    initialIndex: switch (preset?.kind) {
      Kind.volume => 1,
      Kind.oven => 2,
      _ => 0,
    },
    child: Column(
      children: [
        const PillTabs(['Ingredients', 'Volume', 'Oven', 'Recipe']),
        Expanded(
          child: TabBarView(
            children: [
              _Ingredients(preset?.kind == Kind.baking ? preset : null),
              UnitScreen(
                Kind.volume,
                preset: preset?.kind == Kind.volume ? preset : null,
                tab: 1,
              ),
              _Oven(preset?.kind == Kind.oven ? preset : null),
              const _Scale(),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Ingredients extends StatefulWidget {
  const _Ingredients(this.preset);
  final Conversion? preset;
  @override
  State<_Ingredients> createState() => _IngredientsState();
}

class _IngredientsState extends State<_Ingredients>
    with AutomaticKeepAliveClientMixin {
  late final _amount = TextEditingController(
    text: widget.preset?.amountText ?? '1',
  );
  late Ingredient _ingredient = widget.preset?.ingredient ?? ingredients.first;
  late String _from = widget.preset?.from ?? 'cup';
  late String _to = widget.preset?.to ?? 'g';

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _swap() => setState(() {
    final from = _from;
    _from = _to;
    _to = from;
  });

  Widget _pick(String unit, String other, ValueChanged<String> set) =>
      PickButton(
        label: kitchenUnits[unit]!,
        onTap: () async {
          final u = await pickFromList(context, 'Measure', [
            for (final e in kitchenUnits.entries) (e.key, e.value),
          ], unit);
          if (u == null) return;
          u == other ? _swap() : setState(() => set(u));
        },
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = AppScope.of(context);
    final system =
        MeasureSystem.values.asNameMap()[app.choice('baking_system', 'us')] ??
        MeasureSystem.us;
    final v = parseAmount(_amount.text);
    final conversion = v == null
        ? null
        : Conversion(
            Kind.baking,
            v,
            _from,
            _to,
            of: _ingredient.name,
            system: system.name,
          );

    return PageBody(
      title: 'Baking',
      tool: Tool.baking,
      compact: true,
      children: [
        ChoiceRow(
          scroll: true,
          options: [for (final s in MeasureSystem.values) (s, s.label)],
          selected: system,
          onChanged: (s) => app.choose('baking_system', s.name),
        ),
        const SizedBox(height: 12),
        Panel(
          onTap: () async {
            final i = await pickFromList(context, 'Ingredient', [
              for (final i in ingredients) (i, i.name),
            ], _ingredient);
            if (i != null) setState(() => _ingredient = i);
          },
          child: Row(
            children: [
              Expanded(child: Text(_ingredient.name, style: cardTitleStyle)),
              const Icon(Icons.expand_more_rounded),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ConvertCards(
          onSwap: _swap,
          conversion: v == 0 ? null : conversion,
          from: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AmountField(
                controller: _amount,
                isShowing: () => DefaultTabController.of(context).index == 0,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in ['¼', '⅓', '½', '⅔', '¾'])
                    ActionChip(
                      label: Text(f, style: const TextStyle(fontSize: 19)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      color: WidgetStatePropertyAll(
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                      ),
                      tooltip: 'Add $f',
                      onPressed: () => setState(() {
                        final whole = RegExp(r'^\d+(?=$|\s|[¼½¾⅓⅔⅛⅜⅝⅞])')
                            .stringMatch(_amount.text.trim());
                        _amount.text = whole == null || whole == '0'
                            ? f
                            : '$whole $f';
                      }),
                    ),
                ],
              ),
              _pick(_from, _to, (u) => _from = u),
            ],
          ),
          to: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ResultText(conversion?.value(app.rates) ?? '–'),
              _pick(_to, _from, (u) => _to = u),
            ],
          ),
        ),
        Hint(
          'Cup is ${formatNumber(system.cupMl, digits: 3)} ml, tablespoon is '
          '${formatNumber(system.tbspMl, digits: 3)} ml. Weights are typical '
          'values for a level cup and vary a little by brand.',
        ),
      ],
    );
  }
}

class _Oven extends StatefulWidget {
  const _Oven(this.preset);
  final Conversion? preset;
  @override
  State<_Oven> createState() => _OvenState();
}

class _OvenState extends State<_Oven> with AutomaticKeepAliveClientMixin {
  late final _temp = TextEditingController(
    text: widget.preset?.amountText ?? '350',
  );
  late bool _isF = widget.preset?.from != 'C';

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _temp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final v = parseAmount(_temp.text);
    final c = v == null ? null : (_isF ? fToC(v) : v);
    final gas = c == null ? null : nearestGasMark(c);
    final other = v == null ? null : (_isF ? fToC(v) : cToF(v));
    return PageBody(
      title: 'Baking',
      tool: Tool.baking,
      compact: true,
      children: [
        ConvertCards(
          onSwap: () => setState(() {
            if (other != null) _temp.text = other.round().toString();
            _isF = !_isF;
          }),
          conversion: v == null || v == 0
              ? null
              : Conversion(Kind.oven, v, _isF ? 'F' : 'C', _isF ? 'C' : 'F'),
          from: AmountField(
            controller: _temp,
            isShowing: () => DefaultTabController.of(context).index == 2,
            label: _isF ? 'Fahrenheit (°F)' : 'Celsius (°C)',
            onChanged: (_) => setState(() {}),
          ),
          to: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ResultText(
                other == null ? '–' : '${other.round()} ${_isF ? '°C' : '°F'}',
              ),
              const SizedBox(height: 6),
              Text(
                gas == null
                    ? 'No matching gas mark'
                    : 'Closest gas mark: ${gas.gas}',
                style: const TextStyle(fontSize: 16),
              ),
            ],
          ),
        ),
        const SectionTitle('Cookbook oven chart'),
        RowsCard([
          for (final s in ovenSteps)
            ValueRow(
              label: 'Gas ${s.gas} · ${s.feel}',
              value: '${s.c} °C / ${s.f} °F',
              onTap: () => setState(() => _temp.text = '${_isF ? s.f : s.c}'),
            ),
        ]),
      ],
    );
  }
}

class _Scale extends StatefulWidget {
  const _Scale();
  @override
  State<_Scale> createState() => _ScaleState();
}

class _ScaleState extends State<_Scale> with AutomaticKeepAliveClientMixin {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _custom = TextEditingController();
  String _unit = 'cup';
  double _factor = 2;
  String? _error;

  static const _units = ['cup', 'tbsp', 'tsp', 'g', 'oz', 'ml', 'whole'];

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _custom.dispose();
    super.dispose();
  }

  void _add(AppState app) {
    final a = parseAmount(_amount.text);
    if (a == null || a == 0) {
      setState(() => _error = 'Enter an amount, like 2 or 1/2');
      return;
    }
    final name = _name.text.trim();
    app.recipe = [
      ...app.recipe,
      RecipeLine(name.isEmpty ? 'Ingredient' : name, a, _unit),
    ];
    setState(() {
      _error = null;
      _name.clear();
      _amount.clear();
    });
  }

  String _show(double v, String unit) {
    final n = const {'g', 'ml'}.contains(unit)
        ? formatNumber(v, digits: 4)
        : formatKitchen(v);
    return unit == 'whole' ? n : '$n $unit';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = AppScope.of(context);
    final lines = app.recipe;
    return PageBody(
      title: 'Baking',
      tool: Tool.baking,
      compact: true,
      children: [
        ChoiceRow(
          scroll: true,
          options: const [
            (0.5, 'Half'),
            (1.5, '1½×'),
            (2.0, 'Double'),
            (3.0, 'Triple'),
          ],
          selected: _factor,
          onChanged: (f) => setState(() {
            _factor = f;
            _custom.clear();
          }),
        ),
        const SizedBox(height: 12),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Ingredient'),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amount,
                      keyboardType: TextInputType.datetime,
                      onSubmitted: (_) => _add(app),
                      decoration: InputDecoration(
                        labelText: 'Amount',
                        errorText: _error,
                        errorMaxLines: 2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _unit,
                      decoration: const InputDecoration(labelText: 'Measure'),
                      items: [
                        for (final u in _units)
                          DropdownMenuItem(value: u, child: Text(u)),
                      ],
                      onChanged: (u) => setState(() => _unit = u!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _add(app),
                child: const Text('Add ingredient'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _custom,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Or multiply by your own number',
          ),
          onChanged: (s) {
            final f = parseAmount(s);
            if (f != null && f > 0) setState(() => _factor = f);
          },
        ),
        SectionTitle('Recipe × ${formatKitchen(_factor)}'),
        if (lines.isEmpty)
          const Hint('Add your ingredients above to see the new amounts.')
        else
          RowsCard([
            for (final (i, l) in lines.indexed)
              Row(
                children: [
                  Expanded(
                    child: ValueRow(
                      label: '${l.name}\nwas ${_show(l.amount, l.unit)}',
                      value: _show(l.amount * _factor, l.unit),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove ${l.name}',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => app.recipe = [...lines]..removeAt(i),
                  ),
                  const SizedBox(width: 6),
                ],
              ),
          ]),
        if (lines.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                app.recipe = [];
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: const Text('Recipe cleared'),
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () => app.recipe = lines,
                      ),
                    ),
                  );
              },
              child: const Text('Clear recipe'),
            ),
          ),
      ],
    );
  }
}
