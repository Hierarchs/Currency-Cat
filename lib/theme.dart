import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

const _ink = Color(0xFF232220);
const _paper = Color(0xFFF4F1EA);

/// Fills only, always under dark text: it's too light to read as text itself.
const peach = Color(0xFFFF9F6E);
const onPeach = _ink;

final _light = appTheme(Brightness.light);
final _dark = appTheme(Brightness.dark);

/// For the charcoal cards, which look the same in light and dark mode.
ThemeData get darkTheme => _dark;
ThemeData get lightTheme => _light;

/// A section's color as a page background. Dark mode keeps only a hint of it.
Color tintFor(BuildContext context, Color color) =>
    Theme.of(context).brightness == Brightness.light
    ? color
    : Color.lerp(color, const Color(0xFF171615), .76)!;

/// The one curve and pace the app moves with.
const motion = Duration(milliseconds: 380);
const quick = Duration(milliseconds: 200);
const easeOut = Curves.easeOutCubic;

ThemeData appTheme(Brightness b) {
  final light = b == Brightness.light;
  final ink = light ? _ink : const Color(0xFFF5F2EC);
  final cs = ColorScheme.fromSeed(seedColor: peach, brightness: b).copyWith(
    primary: ink,
    onPrimary: light ? Colors.white : _ink,
    secondary: peach,
    onSecondary: onPeach,
    // Orange that's strong enough for text.
    tertiary: light ? const Color(0xFFA9480F) : const Color(0xFFFFB48A),
    surface: light ? _paper : const Color(0xFF171615),
    onSurface: ink,
    onSurfaceVariant: light ? const Color(0xFF6B675F) : const Color(0xFFB5B0A6),
    surfaceContainer: light ? Colors.white : const Color(0xFF242321),
    surfaceContainerHighest: light
        ? const Color(0xFFECE8DF)
        : const Color(0xFF35332F),
    outlineVariant: light ? const Color(0xFFE8E4DA) : const Color(0xFF3A3834),
    error: light ? const Color(0xFFB3261E) : const Color(0xFFFFB4A9),
  );

  const label = TextStyle(
    fontFamily: 'DM Sans',
    fontWeight: FontWeight.w600,
    fontSize: 16,
  );
  final soft = RoundedRectangleBorder(borderRadius: BorderRadius.circular(24));
  final fieldShape = UnderlineInputBorder(
    borderSide: BorderSide.none,
    borderRadius: BorderRadius.circular(18),
  );

  return ThemeData(
    colorScheme: cs,
    // Material's wide letter spacing is made for Roboto.
    typography: Typography.material2021(
      platform: defaultTargetPlatform,
      colorScheme: cs,
      englishLike: Typography.englishLike2021.apply(letterSpacingFactor: 0),
    ),
    fontFamily: 'DM Sans',
    scaffoldBackgroundColor: cs.surface,
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: cs.outlineVariant, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: cs.surface,
      dragHandleColor: cs.outlineVariant,
      dragHandleSize: const Size(44, 5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      titleTextStyle: TextStyle(
        fontFamily: 'DM Sans',
        fontWeight: FontWeight.w600,
        fontSize: 24,
        letterSpacing: -.4,
        color: ink,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: cs.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      shape: soft,
      elevation: 6,
      shadowColor: Colors.black38,
      position: PopupMenuPosition.under,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        backgroundColor: cs.surfaceContainer,
        side: BorderSide.none,
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        textStyle: label,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      color: WidgetStateColor.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? cs.primary : cs.surfaceContainer,
      ),
      labelStyle: TextStyle(
        fontFamily: 'DM Sans',
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: WidgetStateColor.resolveWith(
          (s) => s.contains(WidgetState.selected) ? cs.onPrimary : ink,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorAnimation: TabIndicatorAnimation.linear,
      indicator: ShapeDecoration(
        shape: const StadiumBorder(),
        color: cs.primary,
      ),
      labelColor: cs.onPrimary,
      unselectedLabelColor: ink,
      labelStyle: const TextStyle(
        fontFamily: 'DM Sans',
        fontWeight: FontWeight.w500,
        fontSize: 15,
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: 18),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.focused)
            ? Color.alphaBlend(
                peach.withValues(alpha: light ? .26 : .18),
                cs.surfaceContainer,
              )
            : cs.surfaceContainerHighest,
      ),
      border: fieldShape,
      enabledBorder: fieldShape,
      focusedBorder: fieldShape,
      errorBorder: fieldShape,
      focusedErrorBorder: fieldShape,
      contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      labelStyle: TextStyle(color: cs.onSurfaceVariant),
      floatingLabelStyle: TextStyle(color: cs.onSurfaceVariant),
      hintStyle: TextStyle(color: cs.onSurfaceVariant),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: BorderSide(color: cs.onSurfaceVariant, width: 1.6),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: TextStyle(
        fontFamily: 'DM Sans',
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
      selectedColor: cs.tertiary,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: light ? _ink : const Color(0xFF3A3834),
      contentTextStyle: const TextStyle(
        fontFamily: 'DM Sans',
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: Colors.white,
      ),
      actionTextColor: peach,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: cs.onSurface),
  );
}
