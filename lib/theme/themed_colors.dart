// lib/theme/themed_colors.dart
//
// Maps the colours written into app screens (dashboards, menus, settings,
// profiles, tools) onto the active colour theme — Light, Dark, Pastel or
// High Contrast — from the user's accessibility settings.
//
// Screens wrap each colour by what it is used for:
//
//   ThemedColors.bg(c)    backgrounds, cards, tiles, gradients, shadows
//   ThemedColors.fg(c)    text and icon colours
//   ThemedColors.line(c)  borders and dividers
//
// In Light every call returns the colour unchanged, so the designs look
// exactly as written. Brand accents (saturated mid-tone colours such as the
// purple buttons) are kept in every theme; neutrals and pale tints are
// remapped so text always stays readable on its background.
//
// Games, activities and assessments deliberately do not use this — they
// keep their own designed colours whatever the theme.

import 'package:flutter/material.dart';

import '../providers/accessibility_provider.dart';

class ThemedColors {
  ThemedColors._();

  static AppColorTheme get theme => AccessibilityProvider.instance.active.theme;

  static const Color _cream = Color(0xFFFFF9E6);
  static const Color _navy = Color(0xFF1E3A8A);
  static const Color _hcYellow = Color(0xFFFFEB3B);

  static int _a(Color c) => (c.a * 255.0).round() & 0xff;

  /// A saturated, mid-lightness colour: a brand accent, not a neutral.
  static bool _isAccent(HSLColor h) =>
      h.saturation > 0.45 && h.lightness > 0.3 && h.lightness < 0.75;

  static Color _withL(Color c, HSLColor h, double l) =>
      h.withLightness(l.clamp(0.0, 1.0)).toColor().withAlpha(_a(c));

  static Color bg(Color c) {
    final t = theme;
    if (t == AppColorTheme.light) return c;
    final h = HSLColor.fromColor(c);
    switch (t) {
      case AppColorTheme.dark:
        // Already-dark surfaces (and black shadows) stay as they are.
        if (_isAccent(h) || h.lightness < 0.3) return c;
        // Pure white cards sit slightly lighter than the page behind them.
        if (h.lightness > 0.995) return _withL(c, h, 0.15);
        // Pale tints keep a hint of their hue but are muted, so e.g. light
        // blue becomes a soft slate rather than a harsh saturated navy.
        final muted = h.withSaturation(h.saturation.clamp(0.0, 0.22));
        return _withL(c, muted, 0.11 + (1 - h.lightness) * 0.7);
      case AppColorTheme.pastel:
        if (h.lightness > 0.93 && h.saturation < 0.3) {
          return Color.lerp(c, _cream, 0.85)!.withAlpha(_a(c));
        }
        return c;
      case AppColorTheme.highContrast:
        if (_isAccent(h) || h.lightness <= 0.6) return c;
        return Colors.black.withAlpha(_a(c));
      case AppColorTheme.light:
        return c;
    }
  }

  static Color fg(Color c) {
    final t = theme;
    if (t == AppColorTheme.light) return c;
    final h = HSLColor.fromColor(c);
    switch (t) {
      case AppColorTheme.dark:
        // Light text sits on an accent or dark surface already.
        if (h.lightness > 0.8) return c;
        if (_isAccent(h)) return _withL(c, h, h.lightness < 0.65 ? 0.68 : h.lightness);
        return _withL(c, h, 1 - h.lightness * 0.85);
      case AppColorTheme.pastel:
        if (h.lightness < 0.35 && h.saturation < 0.3) {
          return Color.lerp(c, _navy, 0.7)!.withAlpha(_a(c));
        }
        return c;
      case AppColorTheme.highContrast:
        if (h.lightness > 0.8) return c;
        if (_isAccent(h)) return _withL(c, h, h.lightness < 0.7 ? 0.72 : h.lightness);
        if (h.lightness < 0.3) return _hcYellow.withAlpha(_a(c));
        return Colors.white.withAlpha(_a(c));
      case AppColorTheme.light:
        return c;
    }
  }

  static Color line(Color c) {
    final t = theme;
    if (t == AppColorTheme.light || t == AppColorTheme.pastel) return c;
    final h = HSLColor.fromColor(c);
    if (_isAccent(h)) return c;
    if (t == AppColorTheme.highContrast) return Colors.white.withAlpha(_a(c));
    return _withL(c, h, 0.25 + (1 - h.lightness) * 0.5);
  }
}
