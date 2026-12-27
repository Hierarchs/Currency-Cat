import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../logic/conversion.dart';
import '../logic/numbers.dart';
import '../widgets/cat.dart';
import '../widgets/common.dart';
import '../widgets/currency_picker.dart';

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
    final conversion = v == null || v == 0
        ? null
        : Conversion(Kind.currency, v, from, to);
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

    final others = app.pinned.where((c) => c != from && c != to).toList();
    return PageBody(
      title: 'Currency',
      outfit: Outfit.travel,
      asleep: app.offline,
      beside: Text(
        '1 $from = ${formatNumber(app.rates.convert(1, from, to), digits: 5)} $to',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      children: [
        ConvertCards(
          onSwap: swap,
          conversion: conversion,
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
        if (others.isNotEmpty) ...[
          const SectionTitle('Pinned currencies'),
          for (final c in others) ...[
            ValueRow(
              label: '${currencyFlag(c)}  ${currencyNames[c]}',
              value: '${inCode(c)} $c',
              onTap: () => app.choose('to', c),
            ),
            const Divider(),
          ],
        ],
        const SizedBox(height: 12),
        Text(
          'Tap the star next to a currency in the list to pin it here.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
