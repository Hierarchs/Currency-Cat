import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../logic/numbers.dart';
import '../logic/units.dart';
import '../widgets/common.dart';
import '../widgets/tool.dart';

/// Weight, distance and volume all work the same way. Volume is a tab in
/// Baking.
class UnitScreen extends StatefulWidget {
  const UnitScreen(this.kind, {super.key, this.preset, this.tab});
  final Kind kind;
  final Conversion? preset;

  /// Which tab this is, when it's inside another screen.
  final int? tab;
  @override
  State<UnitScreen> createState() => _UnitScreenState();
}

class _UnitScreenState extends State<UnitScreen>
    with AutomaticKeepAliveClientMixin {
  late final _amount = TextEditingController(
    text: widget.preset?.amountText ?? '1',
  );

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = AppScope.of(context);
    final kind = widget.kind, tab = widget.tab;
    final uk = app.choice('volume_system', 'us') == 'uk';
    final units = unitsFor(kind, system: uk ? 'uk' : 'us');
    final (fromDefault, toDefault) = switch (kind) {
      Kind.weight => ('kg', 'lb'),
      Kind.distance => ('km', 'mi'),
      _ => ('l', 'gal'),
    };
    Unit saved(String side, String fallback) {
      final id = app.choice('${kind.name}_$side', fallback);
      return units.firstWhere(
        (u) => u.id == id,
        orElse: () => units.firstWhere((u) => u.id == fallback),
      );
    }

    final from = saved('from', fromDefault), to = saved('to', toDefault);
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
        final u = await pickFromList(context, 'Unit', [
          for (final u in units) (u, '${u.name} (${u.symbol})'),
        ], unit);
        if (u == null) return;
        u == other ? swap() : set(side, u);
      },
    );

    return PageBody(
      title: kind == Kind.volume ? 'Volume' : kind.tool.title,
      tool: kind.tool,
      compact: tab != null,
      children: [
        if (kind == Kind.volume) ...[
          ChoiceRow(
            scroll: true,
            options: const [('us', 'US sizes'), ('uk', 'UK sizes')],
            selected: uk ? 'uk' : 'us',
            onChanged: (s) => app.choose('volume_system', s),
          ),
          const SizedBox(height: 12),
        ],
        ConvertCards(
          onSwap: swap,
          conversion: v == null || v == 0
              ? null
              : Conversion(
                  kind,
                  v,
                  from.id,
                  to.id,
                  system: kind == Kind.volume && uk ? 'uk' : 'us',
                ),
          from: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AmountField(
                controller: _amount,
                isShowing: tab == null
                    ? null
                    : () => DefaultTabController.of(context).index == tab,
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
        RowsCard([
          for (final u in units)
            if (u != from && u != to)
              ValueRow(
                label: u.name,
                value: '${inUnit(u)} ${u.symbol}',
                onTap: () => set('to', u),
              ),
        ]),
      ],
    );
  }
}
