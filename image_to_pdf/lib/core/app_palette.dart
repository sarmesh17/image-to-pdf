import 'package:flutter/material.dart';

/// A soft patch of colour in the background, behind the glass.
@immutable
class Glow {
  const Glow(this.color, this.center, this.radius);

  /// Includes its strength as alpha.
  final Color color;
  final Alignment center;

  /// As a share of the screen width.
  final double radius;
}

/// Every colour the glass UI uses. Screens read colours from here only.
///
/// The app has two looks and follows the phone's light or dark setting:
/// [light] ("Paper Glass": frosted white cards on warm paper, ink-black
/// main card) and [dark] ("Graphite": glass on near-black, white main card).
/// Both use the same kind of red highlight.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.name,
    required this.brightness,
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.glows,
    required this.glassTop,
    required this.glassBottom,
    required this.edgeLight,
    required this.edgeDark,
    required this.shadow,
    required this.surface,
    required this.text,
    required this.textSoft,
    required this.textFaint,
    required this.accent,
    required this.heroTop,
    required this.heroBottom,
    required this.onHero,
    required this.heroChip,
    required this.onHeroChip,
    required this.heroGlow,
    required this.success,
    required this.paper,
    required this.paperShade,
  });

  final String name;
  final Brightness brightness;

  final Color backgroundTop;
  final Color backgroundBottom;
  final List<Glow> glows;

  /// Glass fill, top-left to bottom-right.
  final Color glassTop;
  final Color glassBottom;

  /// Glass rim: bright where the light hits (top-left), faint opposite.
  final Color edgeLight;
  final Color edgeDark;
  final Color shadow;

  /// Solid panels that float over the screen: dialogs and menus.
  final Color surface;

  final Color text;
  final Color textSoft;

  /// Still readable (4.5:1 on glass), for the least important text.
  final Color textFaint;

  /// Icons and highlights on glass.
  final Color accent;

  /// The one solid card per screen (the main action), and what sits on it.
  final Color heroTop;
  final Color heroBottom;
  final Color onHero;
  final Color heroChip;
  final Color onHeroChip;

  /// The shadow or halo under the main card.
  final Color heroGlow;

  final Color success;

  /// Documents always look like paper, in both looks.
  final Color paper;
  final Color paperShade;

  bool get isDark => brightness == Brightness.dark;

  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppPalette>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  /// Light and calm: frosted white cards on warm paper, ink-black main card.
  static const light = AppPalette(
    name: 'Paper Glass',
    brightness: Brightness.light,
    backgroundTop: Color(0xFFF8F3EC),
    backgroundBottom: Color(0xFFEEE7DC),
    glows: [
      Glow(Color(0x8CFFAE8A), Alignment(1.15, -1.05), 1.05),
      Glow(Color(0x73A9D3BA), Alignment(-1.25, -0.1), 0.95),
      Glow(Color(0x6BF6D48C), Alignment(1.15, 0.95), 0.9),
    ],
    glassTop: Color(0xC7FFFFFF),
    glassBottom: Color(0x85FFFFFF),
    edgeLight: Color(0xFFFFFFFF),
    edgeDark: Color(0x73FFFFFF),
    shadow: Color(0x1F5A3A1A),
    surface: Color(0xFFFFFCF8),
    text: Color(0xFF1F1A16),
    textSoft: Color(0xFF5E554D),
    textFaint: Color(0xFF6F665E),
    accent: Color(0xFFE2532F),
    heroTop: Color(0xFF2A2521),
    heroBottom: Color(0xFF161310),
    onHero: Color(0xFFF8F1E8),
    heroChip: Color(0xFFE2532F),
    onHeroChip: Color(0xFFFFFFFF),
    heroGlow: Color(0x4D161310),
    success: Color(0xFF2E9E6B),
    paper: Color(0xFFFFFFFF),
    paperShade: Color(0xFFEAE4DA),
  );

  /// Black, white and one red dot: minimal, like a pro camera.
  static const dark = AppPalette(
    name: 'Graphite',
    brightness: Brightness.dark,
    backgroundTop: Color(0xFF1A1B1D),
    backgroundBottom: Color(0xFF0B0B0C),
    glows: [
      Glow(Color(0x21FFFFFF), Alignment(1.2, -1.1), 0.95),
      Glow(Color(0x1AFF453A), Alignment(-1.3, 0.1), 0.85),
      Glow(Color(0x12FFFFFF), Alignment(1.15, 0.95), 0.9),
    ],
    glassTop: Color(0x1AFFFFFF),
    glassBottom: Color(0x08FFFFFF),
    edgeLight: Color(0x40FFFFFF),
    edgeDark: Color(0x0DFFFFFF),
    shadow: Color(0x8C000000),
    surface: Color(0xFF1F1F21),
    text: Color(0xFFF2F2F0),
    textSoft: Color(0xFFABABA8),
    textFaint: Color(0xFF8E8E8B),
    accent: Color(0xFFFF453A),
    heroTop: Color(0xFFFFFFFF),
    heroBottom: Color(0xFFE2E2DF),
    onHero: Color(0xFF111112),
    heroChip: Color(0xFFFF453A),
    onHeroChip: Color(0xFFFFFFFF),
    heroGlow: Color(0x26FFFFFF),
    success: Color(0xFF34C77B),
    paper: Color(0xFFFBFBF9),
    paperShade: Color(0xFFDEDEDA),
  );

  @override
  AppPalette copyWith() => this;

  /// Looks are swapped whole, not blended.
  @override
  AppPalette lerp(AppPalette? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
