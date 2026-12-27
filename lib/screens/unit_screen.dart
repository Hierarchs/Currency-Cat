import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/numbers.dart';
import '../logic/units.dart';
import '../widgets/cat.dart';
import '../widgets/common.dart';

enum UnitKind {
  weight('Weight', Outfit.gym, 'kg', 'lb'),
  distance('Distance', Outfit.runner, 'km', 'mi'),
  volume('Volume', Outfit.scientist, 'l', 'gal');

  const UnitKind(this.title, this.outfit, this.from, this.to);
  final String title, from, to;
  final Outfit outfit;
}

/// Weight, distance and volume all work the same way.
class UnitScreen extends StatefulWidget {
  const UnitScreen(this.kind, {super.key});
  final UnitKind kind;
  @override
  State<UnitScreen> createState() => _UnitScreenState();
}

class _UnitScreenState extends State<UnitScreen> {
  final _amount = TextEditingController(text: '1');

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final kind = widget.kind;
    final uk = app.choice('volume_system', 'us') == 'uk';
    final units = switch (kind) {
      UnitKind.weight => weightUnits,
      UnitKind.distance => distanceUnits,
      UnitKind.volume => uk ? ukVolumeUnits : usVolumeUnits,
    };
    Unit saved(String side, String fallback) {
      final id = app.choice('${kind.name}_$side', fallback);
      return units.firstWhere(
        (u) => u.id == id,
        orElse: () => units.firstWhere((u) => u.id == fallback),
      );
    }

    final from = saved('from', kind.from), to = saved('to', kind.to);
    void set(String side, Unit u) => app.choose('${kind.name}_$side', u.id);
    void swap() {
      set('from', to);
      set('to', from);
    }

    final v = parseAmount(_amount.text);
    String inUnit(Unit u) =>
        v == null ? '–' : formatNumber(convertUnit(v, from, u));
    Widget pick(String side, Unit unit, Unit other) => PickButton(
      label: unit.name,
      onTap: () async {
        final u = await pickFromList(context, kind.title, [
          for (final u in units) (u, '${u.name} (${u.symbol})'),
        ], unit);
        if (u == null) return;
        u == other ? swap() : set(side, u);
      },
    );

    return ToolPage(
      title: kind.title,
      outfit: kind.outfit,
      beside: kind == UnitKind.volume
          ? ChoiceRow(
              options: const [('us', 'US sizes'), ('uk', 'UK sizes')],
              selected: uk ? 'uk' : 'us',
              onChanged: (s) => app.choose('volume_system', s),
            )
          : null,
      children: [
        ConvertCards(
          onSwap: swap,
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
            children: [ResultText(inUnit(to)), pick('to', to, from)],
          ),
        ),
        const SectionTitle('In other units'),
        for (final u in units)
          if (u != from && u != to) ...[
            ValueRow(
              label: u.name,
              value: '${inUnit(u)} ${u.symbol}',
              onTap: () => set('to', u),
            ),
            const Divider(),
          ],
      ],
    );
  }
}
