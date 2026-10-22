import 'package:flutter/material.dart';
import '../providers/accessibility_provider.dart';
import 'display_text_sheet.dart' show sliderToTextScale, textScaleToSlider;

import '../theme/themed_colors.dart';
/// The adult's own display settings (text size, colour theme, font). Saved
/// to `profiles.settings`; the child's settings are kept separately in
/// `children.settings` and never change these.

class ParentDisplaySheet extends StatefulWidget {
  const ParentDisplaySheet({super.key});

  @override
  State<ParentDisplaySheet> createState() => _ParentDisplaySheetState();
}

class _ParentDisplaySheetState extends State<ParentDisplaySheet> {
  late String _selectedFont;
  late double _textSize;
  late AppColorTheme _theme;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final prefs = AccessibilityProvider.instance.adultPrefs;
    _selectedFont = prefs.fontFamily;
    _textSize = textScaleToSlider(prefs.textScale).clamp(0.0, 100.0);
    _theme = prefs.theme;
  }

  Future<void> _apply() async {
    if (_saving) return;
    setState(() => _saving = true);
    final saved = await AccessibilityProvider.instance.saveAdultDisplay(
      AccessibilityPrefs(
        textScale: sliderToTextScale(_textSize),
        theme: _theme,
        fontFamily: _selectedFont,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved
            ? 'Display settings applied.'
            : 'Applied for now, but could not save. Check your connection.'),
        duration: const Duration(seconds: 2),
        backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
      ),
    );
    Navigator.pop(context);
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: ThemedColors.fg(const Color(0xFF2D3748)),
          ),
        ),
      );

  Widget _themeOption(AppColorTheme theme, String label, Color swatch) {
    final isActive = _theme == theme;
    return GestureDetector(
      onTap: () => setState(() => _theme = theme),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? ThemedColors.bg(const Color(0xFFEEF2FF)) : ThemedColors.bg(const Color(0xFFF9FAFB)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? ThemedColors.line(const Color(0xFF6366F1)) : ThemedColors.line(const Color(0xFFE5E7EB)),
            width: isActive ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: swatch,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isActive
                      ? ThemedColors.fg(const Color(0xFF6366F1))
                      : ThemedColors.fg(const Color(0xFF2D3748)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fontOption(String font, String label, String description) {
    final isActive = _selectedFont == font;
    return GestureDetector(
      onTap: () => setState(() => _selectedFont = font),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isActive ? ThemedColors.bg(const Color(0xFFEEF2FF)) : ThemedColors.bg(const Color(0xFFF9FAFB)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? ThemedColors.line(const Color(0xFF6366F1)) : ThemedColors.line(const Color(0xFFE5E7EB)),
            width: isActive ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isActive
                    ? ThemedColors.bg(const Color(0xFF6366F1))
                    : ThemedColors.bg(const Color(0xFFE5E7EB)),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Text(
                'Aa',
                style: TextStyle(
                  fontFamily: font,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isActive ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF6B7280)),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: font,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isActive
                          ? ThemedColors.fg(const Color(0xFF6366F1))
                          : ThemedColors.fg(const Color(0xFF2D3748)),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      color: ThemedColors.fg(const Color(0xFF718096)),
                    ),
                  ),
                ],
              ),
            ),
            if (isActive)
              Icon(Icons.check_circle,
                  color: ThemedColors.fg(const Color(0xFF6366F1)), size: 22),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 20),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Title
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Display Settings',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: ThemedColors.fg(const Color(0xFF2D3748)),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'These settings apply to your dashboard only.',
              style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF718096))),
            ),
          ),
          const SizedBox(height: 20),

          // Text size
          _sectionLabel('Text Size'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text('A',
                    style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF718096)))),
                Expanded(
                  child: Slider(
                    min: 0,
                    max: 100,
                    value: _textSize,
                    activeColor: ThemedColors.bg(const Color(0xFF6366F1)),
                    onChanged: (v) => setState(() => _textSize = v),
                  ),
                ),
                Text('A',
                    style: TextStyle(fontSize: 22, color: ThemedColors.fg(const Color(0xFF718096)))),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Colour theme
          _sectionLabel('Color Theme'),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 3.4,
              children: [
                _themeOption(AppColorTheme.light, 'Light', Colors.white),
                _themeOption(
                    AppColorTheme.dark, 'Dark', const Color(0xFF1F2937)),
                _themeOption(
                    AppColorTheme.pastel, 'Pastel', const Color(0xFFFFF9E6)),
                _themeOption(AppColorTheme.highContrast, 'High Contrast',
                    Colors.black),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Font options
          _sectionLabel('Font'),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                _fontOption(
                  'OpenDyslexic',
                  'OpenDyslexic',
                  'Designed to improve readability for dyslexia',
                ),
                const SizedBox(height: 10),
                _fontOption(
                  'Nunito',
                  'Nunito',
                  'Clean rounded font, easy on the eyes',
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Apply button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _apply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'Apply',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}
