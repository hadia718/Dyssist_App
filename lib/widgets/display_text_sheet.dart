import 'package:flutter/material.dart';
import '../providers/accessibility_provider.dart';

import '../theme/themed_colors.dart';
enum FontStyle {  dyslexic, nunito  }

/// The child's Display & Text settings. Saved to `children.settings` and
/// applied app-wide while the child dashboard is in use; the parent's own
/// display settings are separate (see ParentDisplaySheet).
class DisplayTextSheet extends StatefulWidget {
  final VoidCallback onBack;

  const DisplayTextSheet({super.key, required this.onBack});

  @override
  State<DisplayTextSheet> createState() => _DisplayTextSheetState();
}

/// Slider position (0..100, 50 = as designed) <-> text scale.
double sliderToTextScale(double v) => v <= 50
    ? AccessibilityPrefs.minTextScale +
    (v / 50) * (1.0 - AccessibilityPrefs.minTextScale)
    : 1.0 + ((v - 50) / 50) * (AccessibilityPrefs.maxTextScale - 1.0);

double textScaleToSlider(double scale) => scale <= 1.0
    ? (scale - AccessibilityPrefs.minTextScale) /
        (1.0 - AccessibilityPrefs.minTextScale) *
        50
    : 50 + (scale - 1.0) / (AccessibilityPrefs.maxTextScale - 1.0) * 50;

class _DisplayTextSheetState extends State<DisplayTextSheet> {
  late double textSize;
  late FontStyle selectedFont;
  late AppColorTheme selectedTheme;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final prefs = AccessibilityProvider.instance.childPrefs;
    textSize = textScaleToSlider(prefs.textScale).clamp(0.0, 100.0);
    selectedFont =
        prefs.fontFamily == 'Nunito' ? FontStyle.nunito : FontStyle.dyslexic;
    selectedTheme = prefs.theme;
  }

  /// The preview is drawn unscaled at this size, so it shows the result of
  /// the slider rather than the slider on top of the current setting.
  double get previewFontSize => 18 * sliderToTextScale(textSize);

  String get fontFamily {
    switch (selectedFont) {
      case FontStyle.dyslexic:
        return 'OpenDyslexic';
      case FontStyle.nunito:
        return 'Nunito';
    }
  }

  Color get previewBg {
    switch (selectedTheme) {
      case AppColorTheme.dark:
        return const Color(0xFF1F2937);
      case AppColorTheme.pastel:
        return const Color(0xFFFFF9E6);
      case AppColorTheme.highContrast:
        return const Color(0xFF000000);
      default:
        return const Color(0xFFFFFFFF);
    }
  }

  Color get previewText {
    switch (selectedTheme) {
      case AppColorTheme.dark:
        return const Color(0xFFFFFFFF);
      case AppColorTheme.pastel:
        return const Color(0xFF1E3A8A);
      case AppColorTheme.highContrast:
        return const Color(0xFFFFEB3B);
      default:
        return const Color(0xFF000000);
    }
  }

  Future<void> handleApply() async {
    if (_saving) return;
    setState(() => _saving = true);
    final saved = await AccessibilityProvider.instance.saveChildDisplay(
    AccessibilityPrefs(
    textScale: sliderToTextScale(textSize),
    theme: selectedTheme,
    fontFamily: fontFamily,
    ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
    content: Text(saved
    ? '✨ Display settings applied!'
    : 'Applied for now, but could not save. Check your connection.'),
    duration: const Duration(seconds: 2),
    backgroundColor: ThemedColors.bg(const Color(0xFF8B5CF6)),
    ),
    );
    Navigator.pop(context);
  }

  Widget _fontButton(FontStyle style, String label, String subtitle) {
    final active = selectedFont == style;
    return GestureDetector(
      onTap: () => setState(() => selectedFont = style),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        constraints: const BoxConstraints(minHeight: 112),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: active ? ThemedColors.bg(const Color(0xFFF3E8FF)) : ThemedColors.bg(const Color(0xFFF9FAFB)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? ThemedColors.line(const Color(0xFF8B5CF6)) : ThemedColors.line(const Color(0xFFE5E7EB)),
            width: active ? 3 : 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF333333)))),
            const SizedBox(height: 4),
            Text(subtitle,
                style: TextStyle(
                    fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
          ],
        ),
      ),
    );
  }

  Widget _themeButton(
      AppColorTheme theme,
      String label,
      String subtitle,
      Widget colorBox,
      ) {
    final active = selectedTheme == theme;
    return GestureDetector(
      onTap: () => setState(() => selectedTheme = theme),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: active ? ThemedColors.bg(const Color(0xFFF3E8FF)) : ThemedColors.bg(const Color(0xFFF9FAFB)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? ThemedColors.line(const Color(0xFF8B5CF6)) : ThemedColors.line(const Color(0xFFE5E7EB)),
            width: active ? 3 : 2,
          ),
        ),
        child: Row(
          children: [
            colorBox,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Text(label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: ThemedColors.fg(const Color(0xFF333333)))),
                Text(subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                fontSize: 11,
                color: ThemedColors.fg(const Color(0xFF6B7280)))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Two per row; each row grows to fit its text instead of a fixed
  /// aspect ratio, so larger text can't overflow the cards.
  Widget _themeGrid(Widget a, Widget b, Widget c, Widget d) {
    Widget row(Widget x, Widget y) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: x),
              const SizedBox(width: 8),
              Expanded(child: y),
            ],
          ),
        );
    return Column(children: [row(a, b), const SizedBox(height: 12), row(c, d)]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(Colors.black54),
      body: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: MediaQuery.of(context).size.height * 0.82,
          width: double.infinity,
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
                  borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Display & Text',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: ThemedColors.fg(const Color(0xFF333333))),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.close,
                            size: 22, color: ThemedColors.fg(const Color(0xFF6B7280))),
                      ),
                    ),
                  ],
                ),
              ),

              // Scrollable body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Live Preview
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: previewBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: ThemedColors.bg(const Color(0xFF8B5CF6)).withOpacity(0.12),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Text(
                          'The quick brown fox jumps over the lazy dog.',
                          textAlign: TextAlign.center,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: previewFontSize,
                            color: previewText,
                            fontFamily: fontFamily,
                            height: 1.6,
                          ),
                        ),
                      ),

                      const SizedBox(height: 28),

                      // Text Size
                      Text('Text Size',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text('A',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFF6B7280)))),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 10,
                                thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 13),
                                activeTrackColor: ThemedColors.bg(const Color(0xFF8B5CF6)),
                                inactiveTrackColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                                thumbColor: ThemedColors.bg(Colors.white),
                                overlayColor:
                                ThemedColors.bg(const Color(0xFF8B5CF6)).withOpacity(0.15),
                              ),
                              child: Slider(
                                min: 0,
                                max: 100,
                                value: textSize,
                                onChanged: (v) =>
                                    setState(() => textSize = v),
                              ),
                            ),
                          ),
                          Text('A',
                              style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  color: ThemedColors.fg(const Color(0xFF6B7280)))),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // Font Style
                      Text('Font Style',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _fontButton(FontStyle.dyslexic, 'Dyslexic\nFriendly', 'Easy to read'),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _fontButton(FontStyle.nunito, 'Nunito', 'Rounded'),
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // Color Theme
                      Text('Color Theme',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                      const SizedBox(height: 12),
                      _themeGrid(
                          _themeButton(
                            AppColorTheme.light,
                            'Light',
                            'Default',
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: const Color(0xFFE5E7EB)),
                              ),
                            ),
                          ),
                          _themeButton(
                            AppColorTheme.dark,
                            'Dark',
                            'Night mode',
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1F2937),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          _themeButton(
                            AppColorTheme.pastel,
                            'Pastel',
                            'Recommended',
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF9E6),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: Container(
                                  margin: const EdgeInsets.all(6),
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1E3A8A),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          _themeButton(
                            AppColorTheme.highContrast,
                            'High Contrast',
                            'Enhanced',
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                width: 24,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFEB3B),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                      ),

                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),

              // Apply Button
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                decoration: BoxDecoration(
                  border:
                  Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saving ? null : handleApply,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      backgroundColor: ThemedColors.bg(const Color(0xFF8B5CF6)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 6,
                      shadowColor:
                      ThemedColors.bg(const Color(0xFF8B5CF6)).withOpacity(0.35),
                    ),
                    child: Text(
                      '✨ APPLY CHANGES',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(Colors.white)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}