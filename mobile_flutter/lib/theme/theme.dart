import 'package:flutter/material.dart';

import '../content/models.dart';
import 'palette.dart';
import 'tokens.g.dart';

/// مقاسات Tailwind التي يستخدمها الويب، بنفس القيم (rounded-xl / 2xl / 3xl …).
abstract final class Radii {
  static const lg = 8.0;
  static const xl = 12.0;
  static const x2l = 16.0;
  static const x3l = 24.0;
  static const full = 999.0;
}

const kSans = 'IBMPlexSansArabic';
const kNaskh = 'Amiri';
const kQuran = 'AmiriQuran';

/// كالويب (--font-quran): ما لا يحويه خط المصحف — مثل تنوين الفتح المفتوح U+065E — يُؤخذ من أميري.
const kQuranFallback = [kNaskh];

/// الرموز متاحة لكل الشاشات: context.t.primary …
class SanadColors extends ThemeExtension<SanadColors> {
  const SanadColors(this.tokens);
  final SanadTokens tokens;

  @override
  SanadColors copyWith({SanadTokens? tokens}) => SanadColors(tokens ?? this.tokens);

  @override
  SanadColors lerp(SanadColors? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension SanadThemeX on BuildContext {
  SanadTokens get t => Theme.of(this).extension<SanadColors>()!.tokens;
}

/// ألوان البرنامج — نفس TINT في frontend/src/content/programs.ts.
({Color bg, Color ring, Color ink}) tintColors(SanadTokens t, Tint tint) => switch (tint) {
  Tint.teal => (bg: t.bgDeep, ring: t.primary, ink: t.primary),
  Tint.sky => (bg: t.sky, ring: t.skyStrong, ink: t.skyStrong),
  Tint.sage => (bg: t.sage, ring: t.success, ink: t.success),
  Tint.sand => (bg: t.sand, ring: t.lamp, ink: t.lamp),
};

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Pal.dark : Pal.light;
  final t = _withPalette(brightness == Brightness.dark ? SanadTokens.dark : SanadTokens.light, p);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: t.primary,
    onPrimary: t.primaryContrast,
    secondary: t.skyStrong,
    onSecondary: t.primaryContrast,
    error: t.danger,
    onError: Colors.white,
    surface: t.surface,
    onSurface: t.text,
    surfaceContainerHighest: t.surface2,
    outline: t.border,
    outlineVariant: t.border,
  );
  final base = ThemeData(useMaterial3: true, brightness: brightness, colorScheme: scheme, fontFamily: kSans);
  // تصميم v2: الورق الدافئ خلفيةً، والطين للأزرار، وشريط الأبواب بحبّة خوخية خلف الباب الحالي
  return base.copyWith(
    scaffoldBackgroundColor: p.paper,
    extensions: [SanadColors(t), p],
    dividerColor: t.border,
    textTheme: base.textTheme
        .apply(bodyColor: p.ink, displayColor: p.ink, fontFamily: kSans)
        .copyWith(bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.7, color: p.ink)),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.clay,
        foregroundColor: p.onClay,
        minimumSize: const Size(44, 48),
        textStyle: const TextStyle(fontFamily: kSans, fontWeight: FontWeight.w600, fontSize: 15),
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        backgroundColor: Colors.transparent,
        side: BorderSide(color: p.line),
        minimumSize: const Size(44, 48),
        textStyle: const TextStyle(fontFamily: kSans, fontWeight: FontWeight.w600, fontSize: 15),
        shape: const StadiumBorder(),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.card,
      indicatorColor: p.peach,
      surfaceTintColor: Colors.transparent,
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: kSans,
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
          color: s.contains(WidgetState.selected) ? p.peachInk : p.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.peachInk : p.muted)),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.paper, surfaceTintColor: Colors.transparent, showDragHandle: true, dragHandleColor: p.track),
    appBarTheme: AppBarTheme(backgroundColor: p.paper, foregroundColor: p.ink, elevation: 0, surfaceTintColor: Colors.transparent),
  );
}

/// الرموز المولَّدة مع ألوان v2 الأساسية (الورق والحبر والطين)، فتأخذ الشاشات القديمة ألوان التصميم الجديد.
/// باقي الرموز (المشاهد، السكينة، الحالات) كما وُلِّدت.
SanadTokens _withPalette(SanadTokens t, Pal p) => SanadTokens(
  bg: p.paper,
  bgDeep: p.sand,
  surface: p.card,
  surface2: p.sand.withValues(alpha: 0.6),
  text: p.ink,
  muted: p.muted,
  border: p.line,
  primary: p.clay,
  primaryHover: p.peachInk,
  primaryContrast: p.onClay,
  sky: t.sky,
  skyStrong: t.skyStrong,
  sage: t.sage,
  sand: t.sand,
  lamp: t.lamp,
  lampGlow: t.lampGlow,
  success: t.success,
  successBg: t.successBg,
  warning: t.warning,
  warningBg: t.warningBg,
  danger: t.danger,
  dangerBg: t.dangerBg,
  private: t.private,
  privateBg: t.privateBg,
  focus: t.focus,
  sakinaBgTop: t.sakinaBgTop,
  sakinaBg: t.sakinaBg,
  sakinaBgDeep: t.sakinaBgDeep,
  sakinaText: t.sakinaText,
  sakinaInk: t.sakinaInk,
  sakinaDhikr: t.sakinaDhikr,
  sakinaAccent: t.sakinaAccent,
  sakinaSoft: t.sakinaSoft,
  sakinaMuted: t.sakinaMuted,
  sakinaFaint: t.sakinaFaint,
  sakinaGlow: t.sakinaGlow,
  sakinaWarn: t.sakinaWarn,
  cardDawn1: t.cardDawn1,
  cardDawn2: t.cardDawn2,
  cardDawn3: t.cardDawn3,
  cardDawnInk: t.cardDawnInk,
  cardDawnSoft: t.cardDawnSoft,
  cardDawnAccent: t.cardDawnAccent,
  cardSky1: t.cardSky1,
  cardSky2: t.cardSky2,
  cardSky3: t.cardSky3,
  cardSkyInk: t.cardSkyInk,
  cardSkySoft: t.cardSkySoft,
  cardSkyAccent: t.cardSkyAccent,
  cardNight1: t.cardNight1,
  cardNight2: t.cardNight2,
  cardNight3: t.cardNight3,
  cardNightInk: t.cardNightInk,
  cardNightSoft: t.cardNightSoft,
  cardNightAccent: t.cardNightAccent,
  cardHalo: t.cardHalo,
  googleSurface: t.googleSurface,
  googleBorder: t.googleBorder,
  googleText: t.googleText,
  googleYellow: t.googleYellow,
  googleRed: t.googleRed,
  googleGreen: t.googleGreen,
  googleBlue: t.googleBlue,
  sceneText: t.sceneText,
  sceneSoft: t.sceneSoft,
  sceneMuted: t.sceneMuted,
  sceneVerse: t.sceneVerse,
  sceneOnGold: t.sceneOnGold,
  sceneGold: t.sceneGold,
  sceneMoon: t.sceneMoon,
  sceneLanternA: t.sceneLanternA,
  sceneLanternB: t.sceneLanternB,
  sceneLanternBase1: t.sceneLanternBase1,
  sceneLanternBase2: t.sceneLanternBase2,
  sceneDawnA: t.sceneDawnA,
  sceneDawnB: t.sceneDawnB,
  sceneDawnC: t.sceneDawnC,
  sceneDawnBase1: t.sceneDawnBase1,
  sceneDawnBase2: t.sceneDawnBase2,
  sceneDawnBase3: t.sceneDawnBase3,
  sceneDuskA: t.sceneDuskA,
  sceneDuskB: t.sceneDuskB,
  sceneDuskBase1: t.sceneDuskBase1,
  sceneDuskBase2: t.sceneDuskBase2,
  sceneNightA: t.sceneNightA,
  sceneNightB: t.sceneNightB,
  sceneNightBase1: t.sceneNightBase1,
  sceneNightBase2: t.sceneNightBase2,
  sceneMihrabA: t.sceneMihrabA,
  sceneMihrabB: t.sceneMihrabB,
  sceneMihrabC: t.sceneMihrabC,
  sceneMihrabBase1: t.sceneMihrabBase1,
  sceneMihrabBase2: t.sceneMihrabBase2,
  sceneManuscriptA: t.sceneManuscriptA,
  sceneManuscriptB: t.sceneManuscriptB,
  sceneManuscriptBase1: t.sceneManuscriptBase1,
  sceneManuscriptBase2: t.sceneManuscriptBase2,
  dawn: t.dawn,
);
