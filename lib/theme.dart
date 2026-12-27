import 'package:material_ui/material_ui.dart';

ThemeData appTheme(Brightness b) {
  final light = b == Brightness.light;
  final cs =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFFE07B2A),
        brightness: b,
      ).copyWith(
        primary: light ? const Color(0xFF9A4A0B) : const Color(0xFFFFB77C),
        surface: light ? const Color(0xFFFDF3E4) : const Color(0xFF1E1713),
        onSurface: light ? const Color(0xFF33221A) : const Color(0xFFF6E8DA),
        onSurfaceVariant: light
            ? const Color(0xFF6E584A)
            : const Color(0xFFCDB8A7),
        surfaceContainer: light
            ? const Color(0xFFFFFCF7)
            : const Color(0xFF2B221C),
        surfaceContainerHighest: light
            ? const Color(0xFFF6E5CD)
            : const Color(0xFF3A2E26),
        outlineVariant: light
            ? const Color(0xFFE9D6BC)
            : const Color(0xFF4A3C32),
      );
  return ThemeData(
    colorScheme: cs,
    fontFamily: 'Nunito',
    scaffoldBackgroundColor: cs.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: cs.surface,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Nunito',
        fontWeight: FontWeight.w900,
        fontSize: 24,
        color: cs.onSurface,
      ),
    ),
    dividerTheme: DividerThemeData(color: cs.outlineVariant, space: 1),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: cs.surface),
  );
}
