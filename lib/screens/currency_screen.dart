import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../logic/conversion.dart';
import '../logic/numbers.dart';
import '../widgets/common.dart';
import '../widgets/currency_picker.dart';
import '../widgets/tool.dart';

class CurrencyScreen extends StatefulWidget {
  const CurrencyScreen({super.key, this.preset});
  final Conversion? preset;
  @override
  State<CurrencyScreen> createState() => _CurrencyScreenState();
}

class _CurrencyScreenState extends State<CurrencyScreen> {
  late final _amount = TextEditingController(
    text: widget.preset?.amountText ?? '100',
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final from = app.currencyChoice('from', 'USD');
    final to = app.currencyChoice('to', 'EUR');
    final v = parseAmount(_amount.text);
    String inCode(String c) =>
        v == null ? '–' : formatMoney(app.rates.convert(v, from, c), c);
    void swap() {
      app.choose('from', to);
      app.choose('to', from);
    }

    Widget pick(String key, String code, String other) => PickButton(
      label: '${currencyFlag(code)}  $code · ${currencyNames[code]}',
      onTap: () async {
        final c = await pickCurrency(context, code);
        if (c == null) return;
        c == other ? swap() : app.choose(key, c);
      },
    );

    final pinned = app.pinned;
    return PageBody(
      title: 'Currency',
      tool: Tool.currency,
      asleep: app.offline,
      children: [
        ConvertCards(
          onSwap: swap,
          amount: v,
          each: Conversion(Kind.currency, 1, from, to),
          from: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AmountField(
                controller: _amount,
                onChanged: (_) => setState(() {}),
              ),
              pick('from', from, to),
            ],
          ),
          to: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [ResultText(inCode(to)), pick('to', to, from)],
          ),
        ),
        const SizedBox(height: 8),
        const RatesStatus(),
        SectionTitle(
          'Pinned currencies',
          action: ('Change', () => editPins(context)),
        ),
        if (pinned.isEmpty)
          const NoPins()
        else
          RowsCard([
            for (final c in pinned)
              ValueRow(
                label: '${currencyFlag(c)}  ${currencyNames[c]}',
                value: '${inCode(c)} $c',
                onTap: () => c == from ? swap() : app.choose('to', c),
              ),
          ]),
      ],
    );
  }
}
