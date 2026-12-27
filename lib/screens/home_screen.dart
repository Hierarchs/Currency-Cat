import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../widgets/cat.dart';
import '../widgets/common.dart';
import 'baking_screen.dart';
import 'currency_screen.dart';
import 'metals_screen.dart';
import 'unit_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static final _tools = <(String, Outfit, Color, Widget)>[
    (
      'Currency',
      Outfit.travel,
      const Color(0xFFBFE3E0),
      const CurrencyScreen(),
    ),
    (
      'Precious metals',
      Outfit.miner,
      const Color(0xFFFBE3A0),
      const MetalsScreen(),
    ),
    ('Baking', Outfit.chef, const Color(0xFFF9CFC4), const BakingScreen()),
    (
      'Weight',
      Outfit.gym,
      const Color(0xFFD5DBE1),
      const UnitScreen(UnitKind.weight),
    ),
    (
      'Distance',
      Outfit.runner,
      const Color(0xFFCBD3F0),
      const UnitScreen(UnitKind.distance),
    ),
    (
      'Volume',
      Outfit.scientist,
      const Color(0xFFCDE8C9),
      const UnitScreen(UnitKind.volume),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Conversion\nCat',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 38,
                                  height: 1.05,
                                  letterSpacing: -.5,
                                ),
                              ),
                            ),
                            Cat(Outfit.plain, size: 124, asleep: app.offline),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const RatesStatus(),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 240,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          mainAxisExtent: 172,
                        ),
                    itemCount: _tools.length,
                    itemBuilder: (context, i) => _Tile(_tools[i]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.tool);
  final (String, Outfit, Color, Widget) tool;

  @override
  Widget build(BuildContext context) {
    final (name, outfit, color, screen) = tool;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => screen),
        ),
        child: Column(
          children: [
            const SizedBox(height: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                      color: Color(0xFF33221A),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Cat(outfit, size: 112),
          ],
        ),
      ),
    );
  }
}
