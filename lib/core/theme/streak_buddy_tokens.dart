import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../domain/models/habit_models.dart';

/// Semantic color triplet for one of the 6 allowlisted habit accent keys
/// (`ember`, `ocean`, `forest`, `sunset`, `violet`, `slate`).
@immutable
final class HabitAccentPalette {
  /// Primary accent used for check-in fill, progress indicators, and highlights.
  final Color accent;

  /// Soft tinted container background used for icon badges and selected chips.
  final Color container;

  /// High-contrast foreground rendered on top of [container] (WCAG AA >= 4.5:1).
  final Color onContainer;

  /// High-contrast foreground rendered on top of [accent] (e.g. checkmark icon).
  final Color onAccent;

  /// Accessible human-readable color name (e.g. `'Ember orange'`).
  final String semanticLabel;

  const HabitAccentPalette({
    required this.accent,
    required this.container,
    required this.onContainer,
    required this.onAccent,
    required this.semanticLabel,
  });

  /// Linearly interpolates between two [HabitAccentPalette] instances.
  static HabitAccentPalette lerp(
    HabitAccentPalette a,
    HabitAccentPalette b,
    double t,
  ) {
    return HabitAccentPalette(
      accent: Color.lerp(a.accent, b.accent, t)!,
      container: Color.lerp(a.container, b.container, t)!,
      onContainer: Color.lerp(a.onContainer, b.onContainer, t)!,
      onAccent: Color.lerp(a.onAccent, b.onAccent, t)!,
      semanticLabel: t < 0.5 ? a.semanticLabel : b.semanticLabel,
    );
  }
}

/// Semantic visual token pair + icon + label for a [StreakStatus].
///
/// Always pairs color with a distinct icon and text label so status is never
/// conveyed by color alone.
@immutable
final class StreakStatusPalette {
  /// Foreground color for icon and label text (WCAG AA >= 4.5:1 on [container]).
  final Color foreground;

  /// Pill background container color.
  final Color container;

  /// Distinct Material rounded icon paired with this status.
  final IconData icon;

  /// Concise human-readable status label.
  final String label;

  const StreakStatusPalette({
    required this.foreground,
    required this.container,
    required this.icon,
    required this.label,
  });

  /// Linearly interpolates between two [StreakStatusPalette] instances.
  static StreakStatusPalette lerp(
    StreakStatusPalette a,
    StreakStatusPalette b,
    double t,
  ) {
    return StreakStatusPalette(
      foreground: Color.lerp(a.foreground, b.foreground, t)!,
      container: Color.lerp(a.container, b.container, t)!,
      icon: t < 0.5 ? a.icon : b.icon,
      label: t < 0.5 ? a.label : b.label,
    );
  }
}

/// "Slate Kinetic" semantic color tokens exposed as a Flutter
/// [ThemeExtension] for Light and Dark themes.
@immutable
final class StreakBuddyColors extends ThemeExtension<StreakBuddyColors> {
  final Color brandPrimary;
  final Color brandOnPrimary;
  final Color brandPrimaryContainer;
  final Color brandOnPrimaryContainer;

  final Color surfaceCanvas;
  final Color surfaceCard;
  final Color surfaceSubtle;

  final Color borderHairline;
  final Color borderStrong;

  final Color textPrimary;
  final Color textSecondary;

  final Color error;
  final Color errorContainer;
  final Color onErrorContainer;

  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;

  final Map<String, HabitAccentPalette> habitAccents;

  final StreakStatusPalette statusActive;
  final StreakStatusPalette statusAtRisk;
  final StreakStatusPalette statusProtected;
  final StreakStatusPalette statusBroken;

  const StreakBuddyColors({
    required this.brandPrimary,
    required this.brandOnPrimary,
    required this.brandPrimaryContainer,
    required this.brandOnPrimaryContainer,
    required this.surfaceCanvas,
    required this.surfaceCard,
    required this.surfaceSubtle,
    required this.borderHairline,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.error,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.habitAccents,
    required this.statusActive,
    required this.statusAtRisk,
    required this.statusProtected,
    required this.statusBroken,
  });

  /// Light theme semantic color tokens ("Slate Kinetic").
  static const StreakBuddyColors light = StreakBuddyColors(
    brandPrimary: Color(0xFFE85426),
    brandOnPrimary: Color(0xFF161920),
    brandPrimaryContainer: Color(0xFFFDEEE8),
    brandOnPrimaryContainer: Color(0xFF8C2D04),
    surfaceCanvas: Color(0xFFF6F7F9),
    surfaceCard: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFEFF1F5),
    borderHairline: Color(0xFFE2E6EC),
    borderStrong: Color(0xFF858E9E),
    textPrimary: Color(0xFF161920),
    textSecondary: Color(0xFF525A69),
    error: Color(0xFFC81E1E),
    errorContainer: Color(0xFFFEF2F2),
    onErrorContainer: Color(0xFF7F1D1D),
    warning: Color(0xFF92400E),
    warningContainer: Color(0xFFFEF6E6),
    onWarningContainer: Color(0xFF7A4B00),
    habitAccents: {
      'ember': HabitAccentPalette(
        accent: Color(0xFFE85426),
        container: Color(0xFFFDEEE8),
        onContainer: Color(0xFF8C2D04),
        onAccent: Color(0xFF161920),
        semanticLabel: 'Ember orange',
      ),
      'ocean': HabitAccentPalette(
        accent: Color(0xFF0E7AA8),
        container: Color(0xFFEAF6FC),
        onContainer: Color(0xFF085475),
        onAccent: Color(0xFFFFFFFF),
        semanticLabel: 'Ocean blue',
      ),
      'forest': HabitAccentPalette(
        accent: Color(0xFF14805A),
        container: Color(0xFFEAF7F2),
        onContainer: Color(0xFF0D5C40),
        onAccent: Color(0xFFFFFFFF),
        semanticLabel: 'Forest green',
      ),
      'sunset': HabitAccentPalette(
        accent: Color(0xFFC9820B),
        container: Color(0xFFFEF6E6),
        onContainer: Color(0xFF7A4B00),
        onAccent: Color(0xFF161920),
        semanticLabel: 'Sunset amber',
      ),
      'violet': HabitAccentPalette(
        accent: Color(0xFF6D28D9),
        container: Color(0xFFF3E8FF),
        onContainer: Color(0xFF4C1D95),
        onAccent: Color(0xFFFFFFFF),
        semanticLabel: 'Violet purple',
      ),
      'slate': HabitAccentPalette(
        accent: Color(0xFF525A69),
        container: Color(0xFFEFF1F5),
        onContainer: Color(0xFF161920),
        onAccent: Color(0xFFFFFFFF),
        semanticLabel: 'Slate gray',
      ),
    },
    statusActive: StreakStatusPalette(
      foreground: Color(0xFF0D5C40),
      container: Color(0xFFEAF7F2),
      icon: Icons.check_circle_rounded,
      label: 'Active',
    ),
    statusAtRisk: StreakStatusPalette(
      foreground: Color(0xFF8C2D04),
      container: Color(0xFFFDEEE8),
      icon: Icons.schedule_rounded,
      label: 'At risk',
    ),
    statusProtected: StreakStatusPalette(
      foreground: Color(0xFF085475),
      container: Color(0xFFEAF6FC),
      icon: Icons.shield_rounded,
      label: 'Protected',
    ),
    statusBroken: StreakStatusPalette(
      foreground: Color(0xFF525A69),
      container: Color(0xFFEFF1F5),
      icon: Icons.restart_alt_rounded,
      label: 'Start fresh',
    ),
  );

  /// Dark theme semantic color tokens ("Slate Kinetic").
  static const StreakBuddyColors dark = StreakBuddyColors(
    brandPrimary: Color(0xFFFF6B3D),
    brandOnPrimary: Color(0xFF161920),
    brandPrimaryContainer: Color(0xFF2E1E19),
    brandOnPrimaryContainer: Color(0xFFFFD6C4),
    surfaceCanvas: Color(0xFF161920),
    surfaceCard: Color(0xFF1E222B),
    surfaceSubtle: Color(0xFF262B37),
    borderHairline: Color(0xFF313746),
    borderStrong: Color(0xFF6E7787),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFFA1A8B5),
    error: Color(0xFFF87171),
    errorContainer: Color(0xFF3F1515),
    onErrorContainer: Color(0xFFFECACA),
    warning: Color(0xFFF5B73B),
    warningContainer: Color(0xFF2B2416),
    onWarningContainer: Color(0xFFFDE68A),
    habitAccents: {
      'ember': HabitAccentPalette(
        accent: Color(0xFFFF6B3D),
        container: Color(0xFF2E1E19),
        onContainer: Color(0xFFFFD6C4),
        onAccent: Color(0xFF161920),
        semanticLabel: 'Ember orange',
      ),
      'ocean': HabitAccentPalette(
        accent: Color(0xFF4CC3F7),
        container: Color(0xFF162936),
        onContainer: Color(0xFFC7ECFC),
        onAccent: Color(0xFF161920),
        semanticLabel: 'Ocean blue',
      ),
      'forest': HabitAccentPalette(
        accent: Color(0xFF34D399),
        container: Color(0xFF132B24),
        onContainer: Color(0xFFC8F2DC),
        onAccent: Color(0xFF161920),
        semanticLabel: 'Forest green',
      ),
      'sunset': HabitAccentPalette(
        accent: Color(0xFFF5B73B),
        container: Color(0xFF2B2416),
        onContainer: Color(0xFFFDE68A),
        onAccent: Color(0xFF161920),
        semanticLabel: 'Sunset amber',
      ),
      'violet': HabitAccentPalette(
        accent: Color(0xFFA78BFA),
        container: Color(0xFF261842),
        onContainer: Color(0xFFE9D5FF),
        onAccent: Color(0xFF161920),
        semanticLabel: 'Violet purple',
      ),
      'slate': HabitAccentPalette(
        accent: Color(0xFFA1A8B5),
        container: Color(0xFF262B37),
        onContainer: Color(0xFFE2E8F0),
        onAccent: Color(0xFF161920),
        semanticLabel: 'Slate gray',
      ),
    },
    statusActive: StreakStatusPalette(
      foreground: Color(0xFF34D399),
      container: Color(0xFF132B24),
      icon: Icons.check_circle_rounded,
      label: 'Active',
    ),
    statusAtRisk: StreakStatusPalette(
      foreground: Color(0xFFFF6B3D),
      container: Color(0xFF2E1E19),
      icon: Icons.schedule_rounded,
      label: 'At risk',
    ),
    statusProtected: StreakStatusPalette(
      foreground: Color(0xFF4CC3F7),
      container: Color(0xFF162936),
      icon: Icons.shield_rounded,
      label: 'Protected',
    ),
    statusBroken: StreakStatusPalette(
      foreground: Color(0xFFA1A8B5),
      container: Color(0xFF262B37),
      icon: Icons.restart_alt_rounded,
      label: 'Start fresh',
    ),
  );

  /// Resolves the [HabitAccentPalette] for [colorKey], falling back to `'ember'`.
  HabitAccentPalette habitAccent(String colorKey) {
    return habitAccents[colorKey] ?? habitAccents['ember']!;
  }

  /// Resolves the [StreakStatusPalette] for [status].
  StreakStatusPalette statusPalette(StreakStatus status) {
    return switch (status) {
      StreakStatus.active => statusActive,
      StreakStatus.atRisk => statusAtRisk,
      StreakStatus.protected => statusProtected,
      StreakStatus.broken => statusBroken,
    };
  }

  @override
  StreakBuddyColors copyWith({
    Color? brandPrimary,
    Color? brandOnPrimary,
    Color? brandPrimaryContainer,
    Color? brandOnPrimaryContainer,
    Color? surfaceCanvas,
    Color? surfaceCard,
    Color? surfaceSubtle,
    Color? borderHairline,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? error,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? warning,
    Color? warningContainer,
    Color? onWarningContainer,
    Map<String, HabitAccentPalette>? habitAccents,
    StreakStatusPalette? statusActive,
    StreakStatusPalette? statusAtRisk,
    StreakStatusPalette? statusProtected,
    StreakStatusPalette? statusBroken,
  }) {
    return StreakBuddyColors(
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandOnPrimary: brandOnPrimary ?? this.brandOnPrimary,
      brandPrimaryContainer:
          brandPrimaryContainer ?? this.brandPrimaryContainer,
      brandOnPrimaryContainer:
          brandOnPrimaryContainer ?? this.brandOnPrimaryContainer,
      surfaceCanvas: surfaceCanvas ?? this.surfaceCanvas,
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      borderHairline: borderHairline ?? this.borderHairline,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      error: error ?? this.error,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      habitAccents: habitAccents ?? this.habitAccents,
      statusActive: statusActive ?? this.statusActive,
      statusAtRisk: statusAtRisk ?? this.statusAtRisk,
      statusProtected: statusProtected ?? this.statusProtected,
      statusBroken: statusBroken ?? this.statusBroken,
    );
  }

  @override
  StreakBuddyColors lerp(ThemeExtension<StreakBuddyColors>? other, double t) {
    if (other is! StreakBuddyColors) return this;
    final lerpedAccents = <String, HabitAccentPalette>{};
    for (final key in habitAccents.keys) {
      final a = habitAccents[key]!;
      final b = other.habitAccents[key] ?? a;
      lerpedAccents[key] = HabitAccentPalette.lerp(a, b, t);
    }
    return StreakBuddyColors(
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandOnPrimary: Color.lerp(brandOnPrimary, other.brandOnPrimary, t)!,
      brandPrimaryContainer: Color.lerp(
        brandPrimaryContainer,
        other.brandPrimaryContainer,
        t,
      )!,
      brandOnPrimaryContainer: Color.lerp(
        brandOnPrimaryContainer,
        other.brandOnPrimaryContainer,
        t,
      )!,
      surfaceCanvas: Color.lerp(surfaceCanvas, other.surfaceCanvas, t)!,
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      borderHairline: Color.lerp(borderHairline, other.borderHairline, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onErrorContainer: Color.lerp(
        onErrorContainer,
        other.onErrorContainer,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      onWarningContainer: Color.lerp(
        onWarningContainer,
        other.onWarningContainer,
        t,
      )!,
      habitAccents: lerpedAccents,
      statusActive: StreakStatusPalette.lerp(
        statusActive,
        other.statusActive,
        t,
      ),
      statusAtRisk: StreakStatusPalette.lerp(
        statusAtRisk,
        other.statusAtRisk,
        t,
      ),
      statusProtected: StreakStatusPalette.lerp(
        statusProtected,
        other.statusProtected,
        t,
      ),
      statusBroken: StreakStatusPalette.lerp(
        statusBroken,
        other.statusBroken,
        t,
      ),
    );
  }
}

/// Spacing scale tokens (4dp base grid) exposed as a [ThemeExtension].
@immutable
final class StreakBuddySpacing extends ThemeExtension<StreakBuddySpacing> {
  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double xxl;
  final double xxxl;
  final double touchMin;

  /// Bottom scroll clearance reserving room for the extended FAB (`88dp`).
  final double fabClearance;

  const StreakBuddySpacing({
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.xxl,
    required this.xxxl,
    required this.touchMin,
    required this.fabClearance,
  });

  /// Canonical 4dp-grid spacing scale.
  static const StreakBuddySpacing standard = StreakBuddySpacing(
    xs: 4,
    sm: 8,
    md: 12,
    lg: 16,
    xl: 20,
    xxl: 24,
    xxxl: 32,
    touchMin: 48,
    fabClearance: 88,
  );

  @override
  StreakBuddySpacing copyWith({
    double? xs,
    double? sm,
    double? md,
    double? lg,
    double? xl,
    double? xxl,
    double? xxxl,
    double? touchMin,
    double? fabClearance,
  }) {
    return StreakBuddySpacing(
      xs: xs ?? this.xs,
      sm: sm ?? this.sm,
      md: md ?? this.md,
      lg: lg ?? this.lg,
      xl: xl ?? this.xl,
      xxl: xxl ?? this.xxl,
      xxxl: xxxl ?? this.xxxl,
      touchMin: touchMin ?? this.touchMin,
      fabClearance: fabClearance ?? this.fabClearance,
    );
  }

  @override
  StreakBuddySpacing lerp(ThemeExtension<StreakBuddySpacing>? other, double t) {
    if (other is! StreakBuddySpacing) return this;
    return StreakBuddySpacing(
      xs: lerpDouble(xs, other.xs, t)!,
      sm: lerpDouble(sm, other.sm, t)!,
      md: lerpDouble(md, other.md, t)!,
      lg: lerpDouble(lg, other.lg, t)!,
      xl: lerpDouble(xl, other.xl, t)!,
      xxl: lerpDouble(xxl, other.xxl, t)!,
      xxxl: lerpDouble(xxxl, other.xxxl, t)!,
      touchMin: lerpDouble(touchMin, other.touchMin, t)!,
      fabClearance: lerpDouble(fabClearance, other.fabClearance, t)!,
    );
  }
}

/// Border radius tokens exposed as a [ThemeExtension].
@immutable
final class StreakBuddyRadii extends ThemeExtension<StreakBuddyRadii> {
  final double card;
  final double control;
  final double pill;
  final double sheetTop;

  const StreakBuddyRadii({
    required this.card,
    required this.control,
    required this.pill,
    required this.sheetTop,
  });

  /// Canonical corner radii for cards, controls, pills, and bottom sheets
  /// ("Slate Kinetic").
  static const StreakBuddyRadii standard = StreakBuddyRadii(
    card: 18,
    control: 14,
    pill: 999,
    sheetTop: 24,
  );

  /// Corner radius for the Today streak hero card (`22dp`).
  double get heroCard => 22;

  /// Corner radius for the floating bottom navigation pill (`20dp`).
  double get navBar => 20;

  /// Corner radius for 44x44 habit/identity icon containers (`12dp`).
  double get iconBox => 12;

  @override
  StreakBuddyRadii copyWith({
    double? card,
    double? control,
    double? pill,
    double? sheetTop,
  }) {
    return StreakBuddyRadii(
      card: card ?? this.card,
      control: control ?? this.control,
      pill: pill ?? this.pill,
      sheetTop: sheetTop ?? this.sheetTop,
    );
  }

  @override
  StreakBuddyRadii lerp(ThemeExtension<StreakBuddyRadii>? other, double t) {
    if (other is! StreakBuddyRadii) return this;
    return StreakBuddyRadii(
      card: lerpDouble(card, other.card, t)!,
      control: lerpDouble(control, other.control, t)!,
      pill: lerpDouble(pill, other.pill, t)!,
      sheetTop: lerpDouble(sheetTop, other.sheetTop, t)!,
    );
  }
}

/// Convenience [BuildContext] accessors for Streak Buddy theme extensions and
/// reduced-motion settings.
extension StreakBuddyThemeContext on BuildContext {
  /// Returns the active [StreakBuddyColors] extension, falling back to light.
  StreakBuddyColors get sbColors =>
      Theme.of(this).extension<StreakBuddyColors>() ?? StreakBuddyColors.light;

  /// Returns the active [StreakBuddySpacing] extension.
  StreakBuddySpacing get sbSpacing =>
      Theme.of(this).extension<StreakBuddySpacing>() ??
      StreakBuddySpacing.standard;

  /// Returns the active [StreakBuddyRadii] extension.
  StreakBuddyRadii get sbRadii =>
      Theme.of(this).extension<StreakBuddyRadii>() ?? StreakBuddyRadii.standard;

  /// Whether the platform requests reduced motion (`MediaQuery.disableAnimationsOf`).
  bool get sbReducedMotion => MediaQuery.disableAnimationsOf(this);

  /// Collapses [normal] animation duration to [Duration.zero] when reduced
  /// motion is enabled.
  Duration sbDuration(Duration normal) =>
      sbReducedMotion ? Duration.zero : normal;

  /// WCAG AA-safe foreground for body-size link and outlined-label text.
  ///
  /// Light uses `brandOnPrimaryContainer` (`#8C2D04`, 7.86–8.43:1) instead of
  /// `brandPrimary` (`#E85426`, 3.42–3.67:1 on Light surfaces). Dark keeps
  /// `brandPrimary` (`#FF6B3D`, 5.63:1 on card surfaces). `brandPrimary`
  /// remains reserved for fills, progress, and non-text accents.
  Color get sbLinkColor => Theme.of(this).brightness == Brightness.dark
      ? sbColors.brandPrimary
      : sbColors.brandOnPrimaryContainer;
}
