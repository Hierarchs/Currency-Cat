import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../logic/numbers.dart';
import '../logic/rates.dart';
import '../logic/units.dart';
import '../widgets/cat.dart';
import '../widgets/common.dart';
import '../widgets/currency_picker.dart';

class MetalsScreen extends StatefulWidget {
  const MetalsScreen({super.key});
  @override
  State<MetalsScreen> createState() => _MetalsScreenState();
}

class _MetalsScreenState extends State<MetalsScreen> {
  final _amount = TextEditingController(text: '1');
  bool _toMoney = true;
  Metal _metal = Metal.gold;
  Unit _unit = troyOunce;
  int _karat = 24;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final cur = app.currencyChoice('metal_currency', 'USD');
    final purity = _metal == Metal.gold ? _karat / 24 : 1.0;
    final v = parseAmount(_amount.text);
    final result = v == null
        ? '–'
        : _toMoney
        ? formatMoney(metalValue(app.rates, _metal, v, _unit, purity, cur), cur)
        : formatNumber(
            metalWeight(app.rates, _metal, v, _unit, purity, cur),
            digits: 5,
          );

    final unitPick = PickButton(
      label: '${_unit.name} of ${_metal.label.toLowerCase()}',
      onTap: () async {
        final u = await pickFromList(context, 'Weight in', [
          for (final u in metalWeightUnits) (u, u.name),
        ], _unit);
        if (u != null) setState(() => _unit = u);
      },
    );
    final curPick = PickButton(
      label: '${currencyFlag(cur)}  $cur · ${currencyNames[cur]}',
      onTap: () async {
        final c = await pickCurrency(context, cur);
        if (c != null) app.choose('metal_currency', c);
      },
    );

    return ToolPage(
      title: 'Precious metals',
      outfit: Outfit.miner,
      asleep: app.offline,
      beside: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChoiceRow(
            options: [for (final m in Metal.values) (m, m.label)],
            selected: _metal,
            onChanged: (m) => setState(() => _metal = m),
          ),
        ],
      ),
      children: [
        ConvertCards(
          onSwap: () => setState(() => _toMoney = !_toMoney),
          from: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AmountField(
                controller: _amount,
                label: _toMoney ? 'Weight' : 'Money',
                onChanged: (_) => setState(() {}),
              ),
              _toMoney ? unitPick : curPick,
            ],
          ),
          to: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [ResultText(result), _toMoney ? curPick : unitPick],
          ),
        ),
        if (_metal == Metal.gold) ...[
          const SectionTitle('Gold purity'),
          ChoiceRow(
            options: [for (final k in goldKarats) (k, '${k}k')],
            selected: _karat,
            onChanged: (k) => setState(() => _karat = k),
          ),
        ],
        const SizedBox(height: 16),
        const RatesStatus(),
        const SizedBox(height: 4),
        Text(
          'These are market prices for the metal itself. A shop will charge '
          'more when you buy and pay less when you sell.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
