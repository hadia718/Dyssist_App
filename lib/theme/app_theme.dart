import 'package:flutter/material.dart';

// ============================================================
//  AppColors — sourced from globals.css
// ============================================================
class AppColors {
  AppColors._();

  // Core palette
  static const Color background     = Color(0xFFFAFAFA);
  static const Color foreground     = Color(0xFF1E293B);
  static const Color card           = Color(0xFFFAFAFA);
  static const Color cardForeground = Color(0xFF1E293B);

  static const Color primary            = Color(0xFF6366F1); // indigo
  static const Color primaryForeground  = Color(0xFFFFFFFF);
  static const Color secondary          = Color(0xFF8B5CF6); // purple
  static const Color secondaryForeground= Color(0xFFFFFFFF);

  static const Color muted            = Color(0xFFF1F5F9);
  static const Color mutedForeground  = Color(0xFF64748B);
  static const Color accent           = Color(0xFF10B981); // green
  static const Color accentForeground = Color(0xFFFFFFFF);

  static const Color destructive           = Color(0xFFEF4444);
  static const Color destructiveForeground = Color(0xFFFFFFFF);

  static const Color border          = Color(0xFFE2E8F0);
  static const Color inputBackground = Color(0xFFFFFFFF);
  static const Color switchBackground= Color(0xFFCBD5E1);
  static const Color ring            = Color(0xFF6366F1);

  // Role accent colours (from MasterEntry.tsx)
  static const Color parentGreen     = Color(0xFF10B981);
  static const Color parentGreenBg   = Color(0xFFD1FAE5);
  static const Color teacherOrange   = Color(0xFFF59E0B);
  static const Color teacherOrangeBg = Color(0xFFFEF3C7);
  static const Color adminBlue       = Color(0xFF3B82F6);
  static const Color adminBlueBg     = Color(0xFFDBEAFE);

  // Dyslexia-friendly soft palette
  static const Color dyslexicYellow  = Color(0xFFFEF3C7);
  static const Color dyslexicBlue    = Color(0xFFDBEAFE);
  static const Color dyslexicGreen   = Color(0xFFD1FAE5);
  static const Color dyslexicPurple  = Color(0xFFF3E8FF);
  static const Color dyslexicOrange  = Color(0xFFFED7AA);
  static const Color dyslexicPink    = Color(0xFFFCE7F3);
  static const Color dyslexicTeal    = Color(0xFFCCFBF1);

  // Gamification
  static const Color bronze = Color(0xFFCD7F32);
  static const Color silver = Color(0xFFC0C0C0);
  static const Color gold   = Color(0xFFFCD34D);

  // Chart colours
  static const Color chart1 = Color(0xFF6366F1);
  static const Color chart2 = Color(0xFF10B981);
  static const Color chart3 = Color(0xFFF59E0B);
  static const Color chart4 = Color(0xFF8B5CF6);
  static const Color chart5 = Color(0xFFEC4899);

  // Dark theme
  static const Color darkBackground = Color(0xFF2C2C2C);
  static const Color darkForeground = Color(0xFFF5F5F5);
  static const Color darkCard       = Color(0xFF3A3A3A);
  static const Color darkPrimary    = Color(0xFF5BA3F5);
  static const Color darkSecondary  = Color(0xFF9B8EF5);
  static const Color darkAccent     = Color(0xFF66D98C);
  static const Color darkMuted      = Color(0xFF4A4A4A);
  static const Color darkBorder     = Color(0xFF555555);
}

// ============================================================
//  AppRadius — from --radius: 1rem (16px)
// ============================================================
class AppRadius {
  AppRadius._();

  static const double sm   = 12.0; // radius - 4px
  static const double md   = 14.0; // radius - 2px
  static const double lg   = 16.0; // radius (base)
  static const double xl   = 20.0; // radius + 4px
  static const double full = 999.0;

  static BorderRadius get cardRadius   => BorderRadius.circular(lg);
  static BorderRadius get buttonRadius => BorderRadius.circular(lg);
  static BorderRadius get inputRadius  => BorderRadius.circular(md);
  static BorderRadius get chipRadius   => BorderRadius.circular(full);
}

// ============================================================
//  AppTextStyles — dyslexia-friendly typography
//  Font: set per user via AccessibilityProvider (see AppTheme.getLight)
//  letter-spacing: 0.05em, line-height: 1.8
// ============================================================
class AppTextStyles {
  AppTextStyles._();

  // No fontFamily on purpose: these inherit the font the user picked
  // (see AppTheme.getLight).

  // Headings
  static const TextStyle h1 = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 1.6,
    letterSpacing: 0.05 * 32,
    color: AppColors.foreground,
  );

  static const TextStyle h2 = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.6,
    letterSpacing: 0.05 * 24,
    color: AppColors.foreground,
  );

  static const TextStyle h3 = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.6,
    letterSpacing: 0.05 * 20,
    color: AppColors.foreground,
  );

  static const TextStyle h4 = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.6,
    letterSpacing: 0.05 * 18,
    color: AppColors.foreground,
  );

  // Body
  static const TextStyle body = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.8,
    letterSpacing: 0.05 * 18,
    color: AppColors.foreground,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.8,
    letterSpacing: 0.05 * 15,
    color: AppColors.mutedForeground,
  );

  // Label / Button
  static const TextStyle label = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.6,
    letterSpacing: 0.05 * 18,
    color: AppColors.foreground,
  );

  static const TextStyle button = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.6,
    letterSpacing: 0.05 * 18,
    color: AppColors.primaryForeground,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.6,
    letterSpacing: 0.05 * 13,
    color: AppColors.mutedForeground,
  );

  // Dyslexia-friendly style (Comic Neue or fallback)
  static const TextStyle dyslexicFriendly = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 2.0,
    letterSpacing: 0.08 * 18,
    wordSpacing: 0.16 * 18,
    color: AppColors.foreground,
  );
}

// ============================================================
//  AppTheme — MaterialTheme config
// ============================================================
class AppTheme {
  AppTheme._();

  static ThemeData getLight({String fontFamily = 'OpenDyslexic'}) => ThemeData(
    useMaterial3: true,
    fontFamily: fontFamily,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme.light(
      primary:          AppColors.primary,
      onPrimary:        AppColors.primaryForeground,
      secondary:        AppColors.secondary,
      onSecondary:      AppColors.secondaryForeground,
      surface:          AppColors.card,
      onSurface:        AppColors.foreground,
      error:            AppColors.destructive,
      onError:          AppColors.destructiveForeground,
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.cardRadius,
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.primaryForeground,
        textStyle: AppTextStyles.button.copyWith(fontFamily: fontFamily),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        textStyle: AppTextStyles.button.copyWith(color: AppColors.primary, fontFamily: fontFamily),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
        side: const BorderSide(color: AppColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        textStyle: AppTextStyles.button.copyWith(color: AppColors.primary, fontFamily: fontFamily),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.inputBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: AppRadius.inputRadius,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.inputRadius,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.inputRadius,
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: AppRadius.inputRadius,
        borderSide: const BorderSide(color: AppColors.destructive),
      ),
      labelStyle: AppTextStyles.label.copyWith(fontFamily: fontFamily),
      hintStyle: AppTextStyles.bodySmall.copyWith(fontFamily: fontFamily),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.foreground,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: AppTextStyles.h3.copyWith(fontFamily: fontFamily),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: AppColors.card,
      selectedItemColor: AppColors.primary,
      unselectedItemColor: AppColors.mutedForeground,
      elevation: 0,
      type: BottomNavigationBarType.fixed,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primary,
      linearTrackColor: AppColors.muted,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) =>
      states.contains(WidgetState.selected)
          ? AppColors.primary
          : AppColors.switchBackground),
      trackColor: WidgetStateProperty.resolveWith((states) =>
      states.contains(WidgetState.selected)
          ? AppColors.primary.withAlpha(80)
          : AppColors.switchBackground),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) =>
      states.contains(WidgetState.selected)
          ? AppColors.primary
          : Colors.transparent),
      side: const BorderSide(color: AppColors.border, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.foreground,
      contentTextStyle: AppTextStyles.body.copyWith(color: Colors.white, fontFamily: fontFamily),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.cardRadius),
      behavior: SnackBarBehavior.floating,
    ),

  );

  static ThemeData getDark({String fontFamily = 'OpenDyslexic'}) =>
      _withTextColor(getLight(fontFamily: fontFamily).copyWith(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.darkBackground,
        colorScheme: const ColorScheme.dark(
          primary:    AppColors.darkPrimary,
          onPrimary:  AppColors.darkBackground,
          secondary:  AppColors.darkSecondary,
          surface:    AppColors.darkCard,
          onSurface:  AppColors.darkForeground,
          error:      Color(0xFFF56B5C),
        ),
      ), AppColors.darkForeground, const Color(0xFF9CA3AF));

  /// copyWith(colorScheme:) keeps the light theme's dark text styles, so
  /// text with no colour of its own would vanish on dark backgrounds. This
  /// recolours the default text, icons, app bar and dialogs to match.
  static ThemeData _withTextColor(ThemeData t, Color text, Color muted) => t.copyWith(
    textTheme: t.textTheme.apply(bodyColor: text, displayColor: text),
    primaryTextTheme: t.primaryTextTheme.apply(bodyColor: text, displayColor: text),
    iconTheme: t.iconTheme.copyWith(color: text),
    appBarTheme: t.appBarTheme.copyWith(
      backgroundColor: t.scaffoldBackgroundColor,
      foregroundColor: text,
      titleTextStyle: t.appBarTheme.titleTextStyle?.copyWith(color: text),
    ),
    cardTheme: t.cardTheme.copyWith(color: t.colorScheme.surface),
    dialogTheme: t.dialogTheme.copyWith(backgroundColor: t.colorScheme.surface),
    bottomSheetTheme: t.bottomSheetTheme.copyWith(backgroundColor: t.colorScheme.surface),
    inputDecorationTheme: t.inputDecorationTheme.copyWith(
      fillColor: t.colorScheme.surface,
      labelStyle: t.inputDecorationTheme.labelStyle?.copyWith(color: muted),
      hintStyle: t.inputDecorationTheme.hintStyle?.copyWith(color: muted),
    ),
    bottomNavigationBarTheme: t.bottomNavigationBarTheme.copyWith(
      backgroundColor: t.colorScheme.surface,
      unselectedItemColor: muted,
    ),
  );

  /// Pastel: cream background with navy text, easier on the eyes than white.
  static ThemeData getPastel({String fontFamily = 'OpenDyslexic'}) => _withTextColor(getLight(fontFamily: fontFamily).copyWith(
    scaffoldBackgroundColor: const Color(0xFFFFF9E6),
    colorScheme: const ColorScheme.light(
      primary:    AppColors.primary,
      onPrimary:  AppColors.primaryForeground,
      secondary:  AppColors.secondary,
      surface:    Color(0xFFFFFDF5),
      onSurface:  Color(0xFF1E3A8A),
      error:      AppColors.destructive,
    ),
  ), const Color(0xFF1E3A8A), const Color(0xFF475569));

  /// High contrast: black background with yellow text and accents.
  static ThemeData getHighContrast({String fontFamily = 'OpenDyslexic'}) => _withTextColor(getLight(fontFamily: fontFamily).copyWith(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Colors.black,
    colorScheme: const ColorScheme.dark(
      primary:    Color(0xFFFFEB3B),
      onPrimary:  Colors.black,
      secondary:  Colors.white,
      onSecondary: Colors.black,
      surface:    Colors.black,
      onSurface:  Color(0xFFFFEB3B),
      error:      Color(0xFFFF5252),
    ),
  ), const Color(0xFFFFEB3B), Colors.white);
}

// ============================================================
//  AppBackButton / AppNav — one consistent back affordance
// ============================================================

/// The single back button used on every screen: same icon, size and
/// 52px tap target everywhere. Colours follow the active theme.
class AppBackButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Color? color;
  final String tooltip;

  const AppBackButton({
    super.key,
    this.onPressed,
    this.color,
    this.tooltip = 'Back',
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = color ?? scheme.primary;
    return Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: scheme.surface,
          elevation: 2,
          shape: CircleBorder(
            side: BorderSide(color: fg.withValues(alpha: 0.35), width: 2),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed ?? () => Navigator.maybePop(context),
            child: SizedBox(
              width: 52,
              height: 52,
              child: Icon(Icons.arrow_back_rounded, size: 30, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

class AppNav {
  AppNav._();

  /// Simple two-button confirmation. Returns true only if the user
  /// chose the confirm button.
  static Future<bool> confirm(
      BuildContext context, {
        required String title,
        required String message,
        String confirmLabel = 'Yes',
        String cancelLabel = 'Stay',
      }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title, textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}
