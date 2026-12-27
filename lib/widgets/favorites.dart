import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../theme.dart';
import 'cat.dart';
import 'common.dart';
import 'motion.dart';
import 'scenery.dart';
import 'tool.dart';

/// Saves or removes a conversion. Removing can be undone.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton(this.conversion, {super.key});

  /// Null when there is nothing worth saving yet.
  final Conversion? conversion;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final c = conversion;
    final saved = c != null && app.favorites.contains(c);
    return RoundButton(
      tooltip: saved ? 'Remove from favorites' : 'Save to favorites',
      // The star pops when it changes.
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        reverseDuration: const Duration(milliseconds: 60),
        switchInCurve: Curves.easeOutBack,
        transitionBuilder: (child, a) =>
            ScaleTransition(scale: a, child: child),
        child: Icon(
          saved ? Icons.star_rounded : Icons.star_border_rounded,
          key: ValueKey(saved),
          color: saved && cs.brightness == Brightness.dark ? peach : null,
        ),
      ),
      onPressed: c == null
          ? null
          : () {
              final before = app.favorites;
              final messenger = ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar();
              app.favorites = saved
                  ? before.where((f) => f != c).toList()
                  : [...before, c];
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    saved ? 'Removed from favorites' : 'Saved to favorites',
                  ),
                  persist: false,
                  action: saved
                      ? SnackBarAction(
                          label: 'Undo',
                          onPressed: () => app.favorites = before,
                        )
                      : null,
                ),
              );
            },
    );
  }
}

/// The first favorite, large, with the cat out in its scenery.
class FeaturedCard extends StatelessWidget {
  const FeaturedCard(this.conversion, {super.key, required this.onOpen});
  final Conversion conversion;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tool = conversion.kind.tool;
    return Pressable(
      child: Material(
        color: tintFor(context, tool.color),
        borderRadius: BorderRadius.circular(32),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Stack(
            children: [
              Positioned.fill(
                child: Scenery(tool.color, sun: const Alignment(.6, -.1)),
              ),
              Positioned(
                right: 14,
                bottom: -6,
                child: Enter(
                  from: const Offset(0, 90),
                  start: .15,
                  fade: false,
                  curve: Curves.easeOutBack,
                  child: Cat(tool.outfit, size: 150, asleep: app.offline),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tool.title,
                                  style: const TextStyle(fontSize: 15),
                                ),
                                Text(
                                  conversion.question,
                                  style: cardTitleStyle,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FavoriteButton(conversion),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 128),
                      child: RollingText(
                        conversion.answer(app.rates),
                        style: amountStyle,
                      ),
                    ),
                    const SizedBox(height: 30),
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 5, 5, 5),
                      decoration: ShapeDecoration(
                        color: cs.surfaceContainer.withValues(alpha: .72),
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Convert',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 16),
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: cs.primary,
                            foregroundColor: cs.onPrimary,
                            child: const Icon(Icons.arrow_forward_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A conversion with its current answer. Tapping opens the converter.
class FavoriteCard extends StatelessWidget {
  const FavoriteCard(this.conversion, {super.key, required this.onOpen});
  final Conversion conversion;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final rates = AppScope.of(context).rates;
    final tool = conversion.kind.tool;
    return Panel(
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      child: Row(
        children: [
          FaceIcon(tool.outfit, tool.color, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  conversion.question,
                  style: TextStyle(
                    fontSize: 15,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                RollingText(
                  conversion.answer(rates),
                  style: const TextStyle(
                    fontSize: 25,
                    height: 1.25,
                    letterSpacing: -.6,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FavoriteButton(conversion),
        ],
      ),
    );
  }
}
