import 'package:material_ui/material_ui.dart';

/// Authoritative WCAG 2.2 AA Apple Electric Blue Frosted Glass palette
/// restored 1:1 from Figma `00 Design System & Tokens` (`0:1` / `3:7`),
/// `docs/design.md` §3.1, and `CODING_STANDARDS.md` §1.2.
@immutable
class CashewColors extends ThemeExtension<CashewColors> {
  const CashewColors({
    required this.canvas,
    required this.canvasGradientEnd,
    required this.canvasRecordStart,
    required this.canvasRecordEnd,
    required this.surfaceCard,
    required this.surfaceSubtle,
    required this.surfaceMuted,
    required this.keypadDock,
    required this.segmentedTrack,
    required this.borderHairline,
    required this.divider,
    required this.borderSubtle,
    required this.brandGradientStart,
    required this.brandGradientEnd,
    required this.brandText,
    required this.brandSoftBg,
    required this.brandIcon,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.inputPlaceholderOnWhite,
    required this.inkLabel,
    required this.expense,
    required this.expenseSoftBg,
    required this.income,
    required this.incomeSoftBg,
    required this.transfer,
    required this.transferSoftBg,
    required this.refund,
    required this.pending,
    required this.pendingSoftBg,
    required this.scrim,
    required this.dockFill,
    required this.dockBorder,
    required this.glassCardFill,
    required this.glassCardBorder,
    required this.drawerFill,
    required this.keypadKeyFill,
    required this.inputFill,
    required this.shadowAmbient,
    required this.shadowDock,
    required this.shadowDrawer,
    required this.shadowFabBlue,
    required this.shadowHeroBlue,
    required this.homeIndicator,
  });

  final Color canvas;
  final Color canvasGradientEnd;
  final Color canvasRecordStart;
  final Color canvasRecordEnd;
  final Color surfaceCard;
  final Color surfaceSubtle;
  final Color surfaceMuted;
  final Color keypadDock;
  final Color segmentedTrack;
  final Color borderHairline;
  final Color divider;
  final Color borderSubtle;
  final Color brandGradientStart;
  final Color brandGradientEnd;
  final Color brandText;
  final Color brandSoftBg;
  final Color brandIcon;
  final Color ink;
  final Color ink2;
  final Color ink3;

  /// Per `CODING_STANDARDS.md` §1.2: Light `#64748B` (4.76:1) is strictly
  /// permitted ONLY on pure `#FFFFFF` input surfaces; use [ink3] (`#5A6B80`)
  /// on `#F4F7FC` canvas or translucent glass surfaces.
  final Color inputPlaceholderOnWhite;
  final Color inkLabel;
  final Color expense;
  final Color expenseSoftBg;
  final Color income;
  final Color incomeSoftBg;
  final Color transfer;
  final Color transferSoftBg;
  final Color refund;
  final Color pending;
  final Color pendingSoftBg;
  final Color scrim;
  final Color dockFill;
  final Color dockBorder;
  final Color glassCardFill;
  final Color glassCardBorder;
  final Color drawerFill;
  final Color keypadKeyFill;
  final Color inputFill;
  final Color shadowAmbient;
  final Color shadowDock;
  final Color shadowDrawer;
  final Color shadowFabBlue;
  final Color shadowHeroBlue;
  final Color homeIndicator;

  /// Light Mode WCAG 2.2 AA (1:1 from Figma `3:7` + `3:259` + `3:414` + `10:2105`).
  static const CashewColors light = CashewColors(
    canvas: Color(0xFFF4F7FC),
    canvasGradientEnd: Color(0xFFEBF1FA),
    canvasRecordStart: Color(0xFFF6F8FC),
    canvasRecordEnd: Color(0xFFF2F6FC),
    surfaceCard: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF8FAFC),
    surfaceMuted: Color(0xFFF1F5F9),
    keypadDock: Color(0xFFECF1F8),
    segmentedTrack: Color(0xFFE9EEF6),
    borderHairline: Color(0xFFE6EDF7),
    divider: Color(0xFFEEF2F7),
    borderSubtle: Color(0xFFE2E8F0),
    brandGradientStart: Color(0xFF005CE6),
    brandGradientEnd: Color(0xFF0F70EB),
    brandText: Color(0xFF0066F0),
    brandSoftBg: Color(0xFFEFF6FF),
    brandIcon: Color(0xFF007AFF),
    ink: Color(0xFF0F172A),
    ink2: Color(0xFF526277),
    ink3: Color(0xFF5A6B80),
    inputPlaceholderOnWhite: Color(0xFF64748B),
    inkLabel: Color(0xFF475569),
    expense: Color(0xFFCF222E),
    expenseSoftBg: Color(0xFFFFECEC),
    income: Color(0xFF047857),
    incomeSoftBg: Color(0xFFE6F9F1),
    transfer: Color(0xFF0369A1),
    transferSoftBg: Color(0xFFE0F2FE),
    refund: Color(0xFF526277),
    pending: Color(0xFFB45309),
    pendingSoftBg: Color(0xFFFEF3C7),
    scrim: Color(0x700F172A), // #0F172A @ 44%
    dockFill: Color(0xEBFFFFFF), // #FFFFFF @ 92%
    dockBorder: Color(0xF5FFFFFF), // #FFFFFF @ 96%
    glassCardFill: Color(0xF2FFFFFF), // #FFFFFF @ 95%
    glassCardBorder: Color(0xFFFFFFFF),
    drawerFill: Color(0xFAF4F7FC), // #F4F7FC @ 98%
    keypadKeyFill: Color(0xFFFFFFFF),
    inputFill: Color(0xFFFFFFFF),
    shadowAmbient: Color(0x0E0F1C38), // #0F1C38 @ 5.5%
    shadowDock: Color(0x1F0F1C38), // #0F1C38 @ 12%
    shadowDrawer: Color(0x290F1729), // #0F1729 @ 16%
    shadowFabBlue: Color(0x520073FF), // #0073FF @ 32%
    shadowHeroBlue: Color(0x3D006BF2), // #006BF2 @ 24%
    homeIndicator: Color(0x400F172A), // #0F172A @ 25%
  );

  /// Dark Mode WCAG 2.2 AA (1:1 from `docs/design.md` §3.1 + `design-system-3-7.md`).
  static const CashewColors dark = CashewColors(
    canvas: Color(0xFF0F131A),
    canvasGradientEnd: Color(0xFF141A24),
    canvasRecordStart: Color(0xFF0F131A),
    canvasRecordEnd: Color(0xFF141A24),
    surfaceCard: Color(0xFF1A2230),
    surfaceSubtle: Color(0xFF222C3D),
    surfaceMuted: Color(0xFF222C3D),
    keypadDock: Color(0xFF141B26),
    segmentedTrack: Color(0xFF222C3D),
    borderHairline: Color(0xFF293345),
    divider: Color(0xFF293345),
    borderSubtle: Color(0xFF334155),
    brandGradientStart: Color(0xFF1D4ED8),
    brandGradientEnd: Color(0xFF2563EB),
    brandText: Color(0xFF60A5FA),
    brandSoftBg: Color(0xFF1E3A5F),
    brandIcon: Color(0xFF60A5FA),
    ink: Color(0xFFF8FAFC),
    ink2: Color(0xFFCBD5E1),
    ink3: Color(0xFF94A3B8),
    inputPlaceholderOnWhite: Color(0xFF94A3B8),
    inkLabel: Color(0xFFCBD5E1),
    expense: Color(0xFFF87171),
    expenseSoftBg: Color(0xFF3B1820),
    income: Color(0xFF34D399),
    incomeSoftBg: Color(0xFF0F3329),
    transfer: Color(0xFF38BDF8),
    transferSoftBg: Color(0xFF0C2D42),
    refund: Color(0xFFCBD5E1),
    pending: Color(0xFFFBBF24),
    pendingSoftBg: Color(0xFF3B2809),
    scrim: Color(0x99000000), // #000000 @ 60%
    dockFill: Color(0xE01A2230), // #1A2230 @ 88%
    dockBorder: Color(0x1AFFFFFF), // #FFFFFF @ 10%
    glassCardFill: Color(0xF01A2230), // #1A2230 @ 94%
    glassCardBorder: Color(0xFF293345),
    drawerFill: Color(0xFA141A24), // #141A24 @ 98%
    keypadKeyFill: Color(0xFF232D3F),
    inputFill: Color(0xFF1E2736),
    shadowAmbient: Color(0x33000000),
    shadowDock: Color(0x4D000000),
    shadowDrawer: Color(0x66000000),
    shadowFabBlue: Color(0x522563EB),
    shadowHeroBlue: Color(0x471D4ED8),
    homeIndicator: Color(0x4DF8FAFC),
  );

  LinearGradient get primaryGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: const Alignment(0.43, 0.43),
    colors: [brandGradientStart, brandGradientEnd],
  );

  LinearGradient get primaryHorizontalGradient => LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [brandGradientStart, brandGradientEnd],
  );

  LinearGradient get canvasGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: const Alignment(0.43, 0.43),
    colors: [canvas, canvasGradientEnd],
  );

  @override
  CashewColors copyWith({
    Color? canvas,
    Color? canvasGradientEnd,
    Color? canvasRecordStart,
    Color? canvasRecordEnd,
    Color? surfaceCard,
    Color? surfaceSubtle,
    Color? surfaceMuted,
    Color? keypadDock,
    Color? segmentedTrack,
    Color? borderHairline,
    Color? divider,
    Color? borderSubtle,
    Color? brandGradientStart,
    Color? brandGradientEnd,
    Color? brandText,
    Color? brandSoftBg,
    Color? brandIcon,
    Color? ink,
    Color? ink2,
    Color? ink3,
    Color? inputPlaceholderOnWhite,
    Color? inkLabel,
    Color? expense,
    Color? expenseSoftBg,
    Color? income,
    Color? incomeSoftBg,
    Color? transfer,
    Color? transferSoftBg,
    Color? refund,
    Color? pending,
    Color? pendingSoftBg,
    Color? scrim,
    Color? dockFill,
    Color? dockBorder,
    Color? glassCardFill,
    Color? glassCardBorder,
    Color? drawerFill,
    Color? keypadKeyFill,
    Color? inputFill,
    Color? shadowAmbient,
    Color? shadowDock,
    Color? shadowDrawer,
    Color? shadowFabBlue,
    Color? shadowHeroBlue,
    Color? homeIndicator,
  }) {
    return CashewColors(
      canvas: canvas ?? this.canvas,
      canvasGradientEnd: canvasGradientEnd ?? this.canvasGradientEnd,
      canvasRecordStart: canvasRecordStart ?? this.canvasRecordStart,
      canvasRecordEnd: canvasRecordEnd ?? this.canvasRecordEnd,
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      keypadDock: keypadDock ?? this.keypadDock,
      segmentedTrack: segmentedTrack ?? this.segmentedTrack,
      borderHairline: borderHairline ?? this.borderHairline,
      divider: divider ?? this.divider,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      brandGradientStart: brandGradientStart ?? this.brandGradientStart,
      brandGradientEnd: brandGradientEnd ?? this.brandGradientEnd,
      brandText: brandText ?? this.brandText,
      brandSoftBg: brandSoftBg ?? this.brandSoftBg,
      brandIcon: brandIcon ?? this.brandIcon,
      ink: ink ?? this.ink,
      ink2: ink2 ?? this.ink2,
      ink3: ink3 ?? this.ink3,
      inputPlaceholderOnWhite:
          inputPlaceholderOnWhite ?? this.inputPlaceholderOnWhite,
      inkLabel: inkLabel ?? this.inkLabel,
      expense: expense ?? this.expense,
      expenseSoftBg: expenseSoftBg ?? this.expenseSoftBg,
      income: income ?? this.income,
      incomeSoftBg: incomeSoftBg ?? this.incomeSoftBg,
      transfer: transfer ?? this.transfer,
      transferSoftBg: transferSoftBg ?? this.transferSoftBg,
      refund: refund ?? this.refund,
      pending: pending ?? this.pending,
      pendingSoftBg: pendingSoftBg ?? this.pendingSoftBg,
      scrim: scrim ?? this.scrim,
      dockFill: dockFill ?? this.dockFill,
      dockBorder: dockBorder ?? this.dockBorder,
      glassCardFill: glassCardFill ?? this.glassCardFill,
      glassCardBorder: glassCardBorder ?? this.glassCardBorder,
      drawerFill: drawerFill ?? this.drawerFill,
      keypadKeyFill: keypadKeyFill ?? this.keypadKeyFill,
      inputFill: inputFill ?? this.inputFill,
      shadowAmbient: shadowAmbient ?? this.shadowAmbient,
      shadowDock: shadowDock ?? this.shadowDock,
      shadowDrawer: shadowDrawer ?? this.shadowDrawer,
      shadowFabBlue: shadowFabBlue ?? this.shadowFabBlue,
      shadowHeroBlue: shadowHeroBlue ?? this.shadowHeroBlue,
      homeIndicator: homeIndicator ?? this.homeIndicator,
    );
  }

  @override
  CashewColors lerp(ThemeExtension<CashewColors>? other, double t) {
    if (other is! CashewColors) return this;
    return CashewColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      canvasGradientEnd: Color.lerp(
        canvasGradientEnd,
        other.canvasGradientEnd,
        t,
      )!,
      canvasRecordStart: Color.lerp(
        canvasRecordStart,
        other.canvasRecordStart,
        t,
      )!,
      canvasRecordEnd: Color.lerp(canvasRecordEnd, other.canvasRecordEnd, t)!,
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      keypadDock: Color.lerp(keypadDock, other.keypadDock, t)!,
      segmentedTrack: Color.lerp(segmentedTrack, other.segmentedTrack, t)!,
      borderHairline: Color.lerp(borderHairline, other.borderHairline, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      brandGradientStart: Color.lerp(
        brandGradientStart,
        other.brandGradientStart,
        t,
      )!,
      brandGradientEnd: Color.lerp(
        brandGradientEnd,
        other.brandGradientEnd,
        t,
      )!,
      brandText: Color.lerp(brandText, other.brandText, t)!,
      brandSoftBg: Color.lerp(brandSoftBg, other.brandSoftBg, t)!,
      brandIcon: Color.lerp(brandIcon, other.brandIcon, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      ink2: Color.lerp(ink2, other.ink2, t)!,
      ink3: Color.lerp(ink3, other.ink3, t)!,
      inputPlaceholderOnWhite: Color.lerp(
        inputPlaceholderOnWhite,
        other.inputPlaceholderOnWhite,
        t,
      )!,
      inkLabel: Color.lerp(inkLabel, other.inkLabel, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      expenseSoftBg: Color.lerp(expenseSoftBg, other.expenseSoftBg, t)!,
      income: Color.lerp(income, other.income, t)!,
      incomeSoftBg: Color.lerp(incomeSoftBg, other.incomeSoftBg, t)!,
      transfer: Color.lerp(transfer, other.transfer, t)!,
      transferSoftBg: Color.lerp(transferSoftBg, other.transferSoftBg, t)!,
      refund: Color.lerp(refund, other.refund, t)!,
      pending: Color.lerp(pending, other.pending, t)!,
      pendingSoftBg: Color.lerp(pendingSoftBg, other.pendingSoftBg, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      dockFill: Color.lerp(dockFill, other.dockFill, t)!,
      dockBorder: Color.lerp(dockBorder, other.dockBorder, t)!,
      glassCardFill: Color.lerp(glassCardFill, other.glassCardFill, t)!,
      glassCardBorder: Color.lerp(glassCardBorder, other.glassCardBorder, t)!,
      drawerFill: Color.lerp(drawerFill, other.drawerFill, t)!,
      keypadKeyFill: Color.lerp(keypadKeyFill, other.keypadKeyFill, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      shadowAmbient: Color.lerp(shadowAmbient, other.shadowAmbient, t)!,
      shadowDock: Color.lerp(shadowDock, other.shadowDock, t)!,
      shadowDrawer: Color.lerp(shadowDrawer, other.shadowDrawer, t)!,
      shadowFabBlue: Color.lerp(shadowFabBlue, other.shadowFabBlue, t)!,
      shadowHeroBlue: Color.lerp(shadowHeroBlue, other.shadowHeroBlue, t)!,
      homeIndicator: Color.lerp(homeIndicator, other.homeIndicator, t)!,
    );
  }
}
