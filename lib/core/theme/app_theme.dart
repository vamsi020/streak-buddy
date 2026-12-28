import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'streak_buddy_tokens.dart';

export 'habit_icons.dart';
export 'streak_buddy_tokens.dart';

/// Controls the active [ThemeMode] (`system`, `light`, or `dark`).
///
/// Defaults to [ThemeMode.system] and is bound directly by [StreakBuddyApp]
/// and the Profile theme switcher.
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  /// Updates the active [ThemeMode].
  void setThemeMode(ThemeMode mode) {
    state = mode;
  }
}

/// Provides the application's active [ThemeMode] defaulting to
/// [ThemeMode.system].
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

/// Builds the "Slate Kinetic" Light and Dark Material 3 [ThemeData]
/// instances with [StreakBuddyColors], [StreakBuddySpacing], and
/// [StreakBuddyRadii] extensions registered.
abstract final class AppTheme {
  /// Light Material 3 theme ("Slate Kinetic").
  static ThemeData light() => _buildTheme(
    brightness: Brightness.light,
    colors: StreakBuddyColors.light,
  );

  /// Dark Material 3 theme ("Slate Kinetic").
  static ThemeData dark() =>
      _buildTheme(brightness: Brightness.dark, colors: StreakBuddyColors.dark);

  /// Common tabular-figures text style helper for streaks, counters, and metrics.
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  /// Platform monospace fallback used for cryptographic identifiers
  /// (`anonymous_id` and `public_key_fingerprint`) until custom fonts are
  /// bundled.
  static const String monospaceFontFamily = 'monospace';

  /// Builds the `codeMono` style (14sp medium monospace, 0.5 letter spacing)
  /// from the active [textTheme] for cryptographic IDs and fingerprints.
  static TextStyle codeMono(TextTheme textTheme, {Color? color}) {
    final base = textTheme.labelLarge ?? const TextStyle();
    return base.copyWith(
      fontFamily: monospaceFontFamily,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.5,
      color: color,
    );
  }

  static ThemeData _buildTheme({
    required Brightness brightness,
    required StreakBuddyColors colors,
  }) {
    const spacing = StreakBuddySpacing.standard;
    const radii = StreakBuddyRadii.standard;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.brandPrimary,
      onPrimary: colors.brandOnPrimary,
      primaryContainer: colors.brandPrimaryContainer,
      onPrimaryContainer: colors.brandOnPrimaryContainer,
      secondary: colors.habitAccent('ocean').accent,
      onSecondary: colors.habitAccent('ocean').onAccent,
      secondaryContainer: colors.habitAccent('ocean').container,
      onSecondaryContainer: colors.habitAccent('ocean').onContainer,
      tertiary: colors.habitAccent('forest').accent,
      onTertiary: colors.habitAccent('forest').onAccent,
      tertiaryContainer: colors.habitAccent('forest').container,
      onTertiaryContainer: colors.habitAccent('forest').onContainer,
      error: colors.error,
      onError: brightness == Brightness.light
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF1A0505),
      errorContainer: colors.errorContainer,
      onErrorContainer: colors.onErrorContainer,
      surface: colors.surfaceCard,
      onSurface: colors.textPrimary,
      onSurfaceVariant: colors.textSecondary,
      surfaceContainerLowest: colors.surfaceCard,
      surfaceContainerLow: colors.surfaceSubtle,
      surfaceContainer: colors.surfaceSubtle,
      surfaceContainerHigh: colors.surfaceSubtle,
      surfaceContainerHighest: colors.borderHairline,
      outline: colors.borderStrong,
      outlineVariant: colors.borderHairline,
      shadow: const Color(0xFF000000),
      scrim: const Color(0xFF000000),
      inverseSurface: colors.textPrimary,
      onInverseSurface: colors.surfaceCard,
      inversePrimary: colors.brandPrimaryContainer,
    );

    final baseTextTheme = brightness == Brightness.light
        ? Typography.material2021().black
        : Typography.material2021().white;

    final textTheme = baseTextTheme.copyWith(
      displaySmall: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 1.15,
        color: colors.textPrimary,
        fontFeatures: tabularFigures,
      ),
      headlineMedium: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: colors.textPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: colors.textPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: colors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: colors.textPrimary,
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: colors.textSecondary,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: colors.textPrimary,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.25,
        color: colors.textSecondary,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: colors.textSecondary,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.surfaceCanvas,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      textTheme: textTheme,
      dividerColor: colors.borderHairline,
      dividerTheme: DividerThemeData(
        color: colors.borderHairline,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surfaceCanvas,
        foregroundColor: colors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: colors.surfaceCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.card),
          side: BorderSide(color: colors.borderHairline, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: EdgeInsets.symmetric(
            horizontal: spacing.xl,
            vertical: spacing.md,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radii.control),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.symmetric(
            horizontal: spacing.lg,
            vertical: spacing.md,
          ),
          side: BorderSide(color: colors.borderStrong, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radii.control),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.symmetric(
            horizontal: spacing.md,
            vertical: spacing.sm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radii.control),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: Size(spacing.touchMin, spacing.touchMin),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(
            Size(spacing.touchMin, spacing.touchMin),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radii.control),
            ),
          ),
          side: WidgetStateProperty.resolveWith<BorderSide>((states) {
            if (states.contains(WidgetState.disabled)) {
              return BorderSide(color: colors.borderHairline, width: 1);
            }
            return BorderSide(color: colors.borderStrong, width: 1);
          }),
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) {
              return colors.surfaceSubtle;
            }
            if (states.contains(WidgetState.selected)) {
              return colors.brandPrimaryContainer;
            }
            return colors.surfaceSubtle;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) {
              return colors.textSecondary.withValues(alpha: 0.6);
            }
            if (states.contains(WidgetState.selected)) {
              return colors.textPrimary;
            }
            return colors.textSecondary;
          }),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceSubtle,
        contentPadding: EdgeInsets.symmetric(
          horizontal: spacing.lg,
          vertical: spacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.control),
          borderSide: BorderSide(color: colors.borderHairline, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.control),
          borderSide: BorderSide(color: colors.borderHairline, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.control),
          borderSide: BorderSide(color: colors.brandPrimary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.control),
          borderSide: BorderSide(color: colors.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.control),
          borderSide: BorderSide(color: colors.error, width: 1.5),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.brandPrimary,
        foregroundColor: colors.brandOnPrimary,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.card),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.control),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceCard,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.card),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceCard,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radii.sheetTop),
          ),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[colors, spacing, radii],
    );
  }
}
