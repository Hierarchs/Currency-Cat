import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import 'cat.dart';
import 'tool.dart';

/// Saves or removes a conversion. Removing can be undone.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton(this.conversion, {super.key, this.color});

  /// Null when there is nothing worth saving yet.
  final Conversion? conversion;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = conversion;
    final saved = c != null && app.favorites.contains(c);
    return IconButton(
      tooltip: saved ? 'Remove from favorites' : 'Save to favorites',
      isSelected: saved,
      color: color ?? Theme.of(context).colorScheme.primary,
      icon: Icon(saved ? Icons.star_rounded : Icons.star_border_rounded),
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

/// A conversion with its current answer. Tapping opens the converter.
class FavoriteCard extends StatelessWidget {
  const FavoriteCard(this.conversion, {super.key, required this.onOpen});
  final Conversion conversion;
  final VoidCallback onOpen;

  static const _ink = Color(0xFF33221A);

  @override
  Widget build(BuildContext context) {
    final rates = AppScope.of(context).rates;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: conversion.kind.tool.color,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            conversion.question,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              conversion.answer(rates),
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 28,
                                height: 1.2,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Cat(conversion.kind.tool.outfit, size: 76),
                  const SizedBox(width: 48),
                ],
              ),
              Positioned(
                top: 2,
                right: 2,
                child: FavoriteButton(conversion, color: _ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
