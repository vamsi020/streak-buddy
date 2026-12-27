import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/core/theme/app_theme.dart';

double _relativeLuminance(Color color) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linearize(color.r) +
      0.7152 * linearize(color.g) +
      0.0722 * linearize(color.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('Slate Kinetic tokens', () {
    test('dark colors match slate-kinetic-tokens.json 1:1', () {
      const c = StreakBuddyColors.dark;
      expect(c.surfaceCanvas, const Color(0xFF161920));
      expect(c.surfaceCard, const Color(0xFF1E222B));
      expect(c.surfaceSubtle, const Color(0xFF262B37));
      expect(c.borderHairline, const Color(0xFF313746));
      expect(c.brandPrimary, const Color(0xFFFF6B3D));
      expect(c.brandPrimaryContainer, const Color(0xFF2E1E19));
      expect(c.textPrimary, const Color(0xFFF3F4F6));
      expect(c.textSecondary, const Color(0xFFA1A8B5));
      expect(c.statusActive.foreground, const Color(0xFF34D399));
      expect(c.statusActive.container, const Color(0xFF132B24));
      expect(c.statusAtRisk.foreground, const Color(0xFFFF6B3D));
      expect(c.statusAtRisk.container, const Color(0xFF2E1E19));
      expect(c.statusProtected.foreground, const Color(0xFF4CC3F7));
      expect(c.statusProtected.container, const Color(0xFF162936));
      expect(c.statusBroken.foreground, const Color(0xFFA1A8B5));
      expect(c.statusBroken.container, const Color(0xFF262B37));
      expect(
        c.habitAccents.keys,
        containsAll(['ember', 'ocean', 'forest', 'sunset', 'violet', 'slate']),
      );
    });

    test('light colors match slate-kinetic-tokens.json 1:1', () {
      const c = StreakBuddyColors.light;
      expect(c.surfaceCanvas, const Color(0xFFF6F7F9));
      expect(c.surfaceCard, const Color(0xFFFFFFFF));
      expect(c.surfaceSubtle, const Color(0xFFEFF1F5));
      expect(c.borderHairline, const Color(0xFFE2E6EC));
      expect(c.brandPrimary, const Color(0xFFE85426));
      expect(c.brandPrimaryContainer, const Color(0xFFFDEEE8));
      expect(c.textPrimary, const Color(0xFF161920));
      expect(c.textSecondary, const Color(0xFF525A69));
      expect(c.statusActive.foreground, const Color(0xFF0D5C40));
      expect(c.statusActive.container, const Color(0xFFEAF7F2));
      expect(c.statusAtRisk.foreground, const Color(0xFF8C2D04));
      expect(c.statusAtRisk.container, const Color(0xFFFDEEE8));
      expect(c.statusProtected.foreground, const Color(0xFF085475));
      expect(c.statusProtected.container, const Color(0xFFEAF6FC));
      expect(c.statusBroken.foreground, const Color(0xFF525A69));
      expect(c.statusBroken.container, const Color(0xFFEFF1F5));
      expect(
        c.habitAccents.keys,
        containsAll(['ember', 'ocean', 'forest', 'sunset', 'violet', 'slate']),
      );
    });

    test('radii and spacing match Slate Kinetic scale', () {
      expect(StreakBuddyRadii.standard.card, 18);
      expect(StreakBuddyRadii.standard.control, 14);
      expect(StreakBuddyRadii.standard.pill, 999);
      expect(StreakBuddyRadii.standard.sheetTop, 24);
      expect(StreakBuddySpacing.standard.touchMin, 48);
    });
  });

  group('AppTheme configuration', () {
    for (final (name, theme, colors) in [
      ('light', AppTheme.light(), StreakBuddyColors.light),
      ('dark', AppTheme.dark(), StreakBuddyColors.dark),
    ]) {
      test('$name theme registers extensions and flat hairline styling', () {
        expect(theme.useMaterial3, isTrue);
        expect(theme.scaffoldBackgroundColor, colors.surfaceCanvas);
        expect(theme.extension<StreakBuddyColors>(), same(colors));
        expect(
          theme.extension<StreakBuddySpacing>(),
          same(StreakBuddySpacing.standard),
        );
        expect(
          theme.extension<StreakBuddyRadii>(),
          same(StreakBuddyRadii.standard),
        );

        expect(theme.appBarTheme.elevation, 0);
        expect(theme.cardTheme.elevation, 0);
        final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
        expect(cardShape.borderRadius, BorderRadius.circular(18));
        expect(cardShape.side.color, colors.borderHairline);
        expect(cardShape.side.width, 1);

        final enabledBorder =
            theme.inputDecorationTheme.enabledBorder! as OutlineInputBorder;
        expect(enabledBorder.borderRadius, BorderRadius.circular(14));
        expect(enabledBorder.borderSide.color, colors.borderHairline);
        expect(enabledBorder.borderSide.width, 1);

        final focusedBorder =
            theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder;
        expect(focusedBorder.borderRadius, BorderRadius.circular(14));
        expect(focusedBorder.borderSide.color, colors.brandPrimary);
        expect(focusedBorder.borderSide.width, 1.5);

        expect(
          theme.textTheme.displaySmall?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
      });
    }
  });

  group('WCAG AA contrast', () {
    for (final (name, c) in [
      ('light', StreakBuddyColors.light),
      ('dark', StreakBuddyColors.dark),
    ]) {
      test('$name text, brand, accent, and border contrast', () {
        expect(_contrastRatio(c.textPrimary, c.surfaceCanvas), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textPrimary, c.surfaceCard), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textPrimary, c.surfaceSubtle), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textSecondary, c.surfaceCanvas), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textSecondary, c.surfaceCard), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textSecondary, c.surfaceSubtle), greaterThanOrEqualTo(4.5));

        expect(
          _contrastRatio(c.brandOnPrimary, c.brandPrimary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(c.brandOnPrimaryContainer, c.brandPrimaryContainer),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(c.onErrorContainer, c.errorContainer),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(c.onWarningContainer, c.warningContainer),
          greaterThanOrEqualTo(4.5),
        );

        expect(_contrastRatio(c.borderStrong, c.surfaceCanvas), greaterThanOrEqualTo(3.0));
        expect(_contrastRatio(c.borderStrong, c.surfaceCard), greaterThanOrEqualTo(3.0));

        for (final entry in c.habitAccents.entries) {
          final p = entry.value;
          expect(
            _contrastRatio(p.onAccent, p.accent),
            greaterThanOrEqualTo(4.5),
            reason: '$name ${entry.key} onAccent on accent',
          );
          expect(
            _contrastRatio(p.onContainer, p.container),
            greaterThanOrEqualTo(4.5),
            reason: '$name ${entry.key} onContainer on container',
          );
        }
      });
    }

    for (final (name, c) in [
      ('light', StreakBuddyColors.light),
      ('dark', StreakBuddyColors.dark),
    ]) {
      test('$name status pills meet WCAG AA 4.5:1 contrast', () {
        for (final (label, p) in [
          ('active', c.statusActive),
          ('atRisk', c.statusAtRisk),
          ('protected', c.statusProtected),
          ('broken', c.statusBroken),
        ]) {
          expect(
            _contrastRatio(p.foreground, p.container),
            greaterThanOrEqualTo(4.5),
            reason: '$name status $label',
          );
        }
      });
    }
  });
}
