import 'dart:math' as math;

import 'package:cashew_app/core/theme/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

double _channelLinear(double srgb) {
  return srgb <= 0.03928
      ? srgb / 12.92
      : math.pow((srgb + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color c) {
  final r = _channelLinear(c.r);
  final g = _channelLinear(c.g);
  final b = _channelLinear(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

Color _compositeOver(Color fg, Color bg) {
  final a = fg.a;
  final outR = fg.r * a + bg.r * (1 - a);
  final outG = fg.g * a + bg.g * (1 - a);
  final outB = fg.b * a + bg.b * (1 - a);
  return Color.from(alpha: 1.0, red: outR, green: outG, blue: outB);
}

double _contrastRatio(Color fg, Color bg) {
  final resolvedFg = fg.a < 1.0 ? _compositeOver(fg, bg) : fg;
  final l1 = _relativeLuminance(resolvedFg);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Cashew Design System WCAG 2.2 AA tokens (Figma 3:7)', () {
    test('matches exact authoritative Light & Dark AA hex values from 3:7 & design.md', () {
      const light = CashewColors.light;
      expect(light.canvas, const Color(0xFFF4F7FC));
      expect(light.surfaceCard, const Color(0xFFFFFFFF));
      expect(light.brandGradientStart, const Color(0xFF005CE6));
      expect(light.brandGradientEnd, const Color(0xFF0F70EB));
      expect(light.brandText, const Color(0xFF0066F0));
      expect(light.ink, const Color(0xFF0F172A));
      expect(light.ink2, const Color(0xFF526277));
      expect(light.ink3, const Color(0xFF5A6B80));
      expect(light.inputPlaceholderOnWhite, const Color(0xFF64748B));
      expect(light.expense, const Color(0xFFCF222E));
      expect(light.income, const Color(0xFF047857));
      expect(light.transfer, const Color(0xFF0369A1));
      expect(light.refund, const Color(0xFF526277));
      expect(light.pending, const Color(0xFFB45309));

      const dark = CashewColors.dark;
      expect(dark.canvas, const Color(0xFF0F131A));
      expect(dark.surfaceCard, const Color(0xFF1A2230));
      expect(dark.brandGradientStart, const Color(0xFF1D4ED8));
      expect(dark.brandGradientEnd, const Color(0xFF2563EB));
      expect(dark.brandText, const Color(0xFF60A5FA));
      expect(dark.ink, const Color(0xFFF8FAFC));
      expect(dark.ink2, const Color(0xFFCBD5E1));
      expect(dark.ink3, const Color(0xFF94A3B8));
      expect(dark.expense, const Color(0xFFF87171));
      expect(dark.income, const Color(0xFF34D399));
      expect(dark.transfer, const Color(0xFF38BDF8));
      expect(dark.refund, const Color(0xFFCBD5E1));
      expect(dark.pending, const Color(0xFFFBBF24));
    });

    test('Light AA palette meets >= 4.5:1 across all surfaces, glass, and gradients', () {
      const c = CashewColors.light;
      final glassOverCanvas = _compositeOver(c.glassCardFill, c.canvas);
      final dockOverCanvas = _compositeOver(c.dockFill, c.canvas);

      // White text over Electric Blue primary gradient endpoints & Hero ledger pill
      expect(
        _contrastRatio(Colors.white, c.brandGradientStart),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(Colors.white, c.brandGradientEnd),
        greaterThanOrEqualTo(4.5),
      );
      const heroPillFill = Color(0x4D001947);
      expect(
        _contrastRatio(
          Colors.white,
          _compositeOver(heroPillFill, c.brandGradientStart),
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          Colors.white,
          _compositeOver(heroPillFill, c.brandGradientEnd),
        ),
        greaterThanOrEqualTo(4.5),
      );
      // Light pending badge: white text over #B45309
      expect(
        _contrastRatio(Colors.white, c.pending),
        greaterThanOrEqualTo(4.5),
      );
      // Dark pending badge: #0F172A text over #FBBF24
      expect(
        _contrastRatio(const Color(0xFF0F172A), CashewColors.dark.pending),
        greaterThanOrEqualTo(4.5),
      );
      // Dark hero ledger pill: white text over 0x4D001947 composited on Dark hero gradient
      expect(
        _contrastRatio(
          Colors.white,
          _compositeOver(heroPillFill, CashewColors.dark.brandGradientStart),
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          Colors.white,
          _compositeOver(heroPillFill, CashewColors.dark.brandGradientEnd),
        ),
        greaterThanOrEqualTo(4.5),
      );

      // Actual rendered screen text on 01 Hero card (solid white over both gradient ends)
      expect(
        _contrastRatio(Colors.white, c.brandGradientStart),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(Colors.white, c.brandGradientEnd),
        greaterThanOrEqualTo(4.5),
      );
      // Actual rendered selected category label on 02 Record Transaction canvas & sub-category bubble
      final lightSubBubble = _compositeOver(
        c.segmentedTrack.withValues(alpha: 0.72),
        c.canvasRecordStart,
      );
      expect(
        _contrastRatio(c.expense, c.canvasRecordStart),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(c.expense, c.canvasRecordEnd),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(c.expense, lightSubBubble),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(c.income, lightSubBubble),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(Colors.white, c.expense),
        greaterThanOrEqualTo(4.5),
      );
      expect(_contrastRatio(Colors.white, c.income), greaterThanOrEqualTo(4.5));
      // Dark equivalents on 02 Record Transaction canvas & sub-category bubble
      const d = CashewColors.dark;
      final darkSubBubble = _compositeOver(
        d.segmentedTrack.withValues(alpha: 0.72),
        d.canvasRecordStart,
      );
      expect(
        _contrastRatio(d.expense, d.canvasRecordStart),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(d.expense, darkSubBubble),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(d.income, darkSubBubble),
        greaterThanOrEqualTo(4.5),
      );

      // Interactive brand text on canvas, card, dock, soft tint
      expect(_contrastRatio(c.brandText, c.canvas), greaterThanOrEqualTo(4.5));
      expect(
        _contrastRatio(c.brandText, c.surfaceCard),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(c.brandText, dockOverCanvas),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(c.brandText, c.brandSoftBg),
        greaterThanOrEqualTo(4.5),
      );

      // Neutral ink hierarchy
      for (final bg in [
        c.canvas,
        c.surfaceCard,
        glassOverCanvas,
        dockOverCanvas,
      ]) {
        expect(_contrastRatio(c.ink, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.ink2, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.ink3, bg), greaterThanOrEqualTo(4.5));
      }
      // CODING_STANDARDS §1.2 strict placeholder contrast checks
      expect(
        _contrastRatio(c.inputPlaceholderOnWhite, const Color(0xFFFFFFFF)),
        greaterThanOrEqualTo(4.7),
      );
      expect(_contrastRatio(c.ink3, c.canvas), greaterThanOrEqualTo(5.0));

      // Semantic finance colors on canvas, white card, and glass
      for (final bg in [c.canvas, c.surfaceCard, glassOverCanvas]) {
        expect(_contrastRatio(c.expense, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.income, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.transfer, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.refund, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.pending, bg), greaterThanOrEqualTo(4.5));
      }
    });

    test('Dark AA palette meets >= 4.5:1 across all surfaces, glass, and gradients', () {
      const c = CashewColors.dark;
      final glassOverCanvas = _compositeOver(c.glassCardFill, c.canvas);
      final dockOverCanvas = _compositeOver(c.dockFill, c.canvas);

      // White text over Dark Electric Blue gradient endpoints
      expect(
        _contrastRatio(Colors.white, c.brandGradientStart),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(Colors.white, c.brandGradientEnd),
        greaterThanOrEqualTo(4.5),
      );

      // Interactive brand text on dark surfaces
      expect(_contrastRatio(c.brandText, c.canvas), greaterThanOrEqualTo(4.5));
      expect(
        _contrastRatio(c.brandText, c.surfaceCard),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(c.brandText, dockOverCanvas),
        greaterThanOrEqualTo(4.5),
      );

      // Neutral ink hierarchy
      for (final bg in [
        c.canvas,
        c.surfaceCard,
        glassOverCanvas,
        dockOverCanvas,
      ]) {
        expect(_contrastRatio(c.ink, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.ink2, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.ink3, bg), greaterThanOrEqualTo(4.5));
      }

      // Semantic finance colors on dark canvas, card, and glass
      for (final bg in [c.canvas, c.surfaceCard, glassOverCanvas]) {
        expect(_contrastRatio(c.expense, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.income, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.transfer, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.refund, bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.pending, bg), greaterThanOrEqualTo(4.5));
      }
    });

    test('Ledger cover title scrim guarantees >= 4.5:1 AA on every selectable cover', () {
      // Matches _LedgerCoverCard title backdrop in ledgers_screen.dart (#0F172A @ 62%).
      const coverTitleScrim = Color(0x9E0F172A);
      // Sampled brightest title-band pixels across all 3 bundled Figma covers
      // (cover_electric_blue, cover_ocean_wave, cover_sunset_glass) plus pure white worst case.
      const worstCaseCoverPixels = [
        Color(0xFF6899AE), // cover_electric_blue brightest pixel
        Color(0xFF1D8DC5), // cover_ocean_wave brightest pixel
        Color(0xFFE7BA8B), // cover_sunset_glass brightest pixel
        Color(0xFFE3B687), // cover_sunset_glass center pixel
        Color(0xFFFFFFFF), // theoretical worst case
      ];
      for (final bgPixel in worstCaseCoverPixels) {
        final composited = _compositeOver(coverTitleScrim, bgPixel);
        expect(
          _contrastRatio(Colors.white, composited),
          greaterThanOrEqualTo(4.5),
          reason: 'White cover title over scrim on $bgPixel must meet WCAG AA',
        );
      }
    });

    test('ThemeData TextButton and Chip selected tokens meet >= 4.5:1 AA in Light & Dark', () {
      for (final (theme, colors) in [
        (CashewTheme.light(), CashewColors.light),
        (CashewTheme.dark(), CashewColors.dark),
      ]) {
        final cs = theme.colorScheme;
        // Selected ChoiceChip / FilterChip: onSecondaryContainer over secondaryContainer
        expect(
          _contrastRatio(cs.onSecondaryContainer, cs.secondaryContainer),
          greaterThanOrEqualTo(4.5),
        );
        // TextButton foreground over card and canvas surfaces
        final textBtnFg = theme.textButtonTheme.style?.foregroundColor?.resolve(
          {},
        );
        expect(textBtnFg, isNotNull);
        expect(
          _contrastRatio(textBtnFg!, colors.surfaceCard),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(textBtnFg, colors.canvas),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });
}
