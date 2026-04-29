import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/font_provider.dart';

enum FontStyle {  dyslexic, nunito  }
enum ColorTheme { light, dark, pastel, highContrast }

class DisplayTextSheet extends StatefulWidget {
  final VoidCallback onBack;

  const DisplayTextSheet({super.key, required this.onBack});

  @override
  State<DisplayTextSheet> createState() => _DisplayTextSheetState();
}

class _DisplayTextSheetState extends State<DisplayTextSheet> {
  double textSize = 50;
  FontStyle selectedFont = FontStyle.dyslexic;
  ColorTheme selectedTheme = ColorTheme.light;

  double get previewFontSize => 16 + (textSize / 100) * 16;

  String get fontFamily {
    switch (selectedFont) {
      case FontStyle.dyslexic:
        return 'OpenDyslexic';
      case FontStyle.nunito:
        return 'Nunito';
      default:
        return 'OpenDyslexic';
    }
  }

  Color get previewBg {
    switch (selectedTheme) {
      case ColorTheme.dark:
        return const Color(0xFF1F2937);
      case ColorTheme.pastel:
        return const Color(0xFFFFF9E6);
      case ColorTheme.highContrast:
        return const Color(0xFF000000);
      default:
        return const Color(0xFFFFFFFF);
    }
  }

  Color get previewText {
    switch (selectedTheme) {
      case ColorTheme.dark:
        return const Color(0xFFFFFFFF);
      case ColorTheme.pastel:
        return const Color(0xFF1E3A8A);
      case ColorTheme.highContrast:
        return const Color(0xFFFFEB3B);
      default:
        return const Color(0xFF000000);
    }
  }

  void handleApply() {
    print('Setting font to: $fontFamily');
    context.read<FontProvider>().setFont(fontFamily);
    print('Font set to: ${context.read<FontProvider>().fontFamily}');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('✨ Display settings applied!'),
        duration: Duration(seconds: 2),
        backgroundColor: Color(0xFF8B5CF6),
      ),
    );
    Future.delayed(const Duration(milliseconds: 500), () {
      Navigator.pop(context);
    });
  }

  Widget _fontButton(FontStyle style, String label, String subtitle) {
    final active = selectedFont == style;
    return GestureDetector(
      onTap: () => setState(() => selectedFont = style),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150), height: 100,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFF3E8FF) : const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? const Color(0xFF8B5CF6) : const Color(0xFFE5E7EB),
            width: active ? 3 : 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333))),
            const SizedBox(height: 4),
            Text(subtitle,
                style: const TextStyle(
                    fontSize: 12, color: Color(0xFF6B7280))),
          ],
        ),
      ),
    );
  }

  Widget _themeButton(
      ColorTheme theme,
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
          color: active ? const Color(0xFFF3E8FF) : const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? const Color(0xFF8B5CF6) : const Color(0xFFE5E7EB),
            width: active ? 3 : 2,
          ),
        ),
        child: Row(
          children: [
            colorBox,
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333))),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF6B7280))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black54,
      body: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: MediaQuery.of(context).size.height * 0.75,
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: const BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: Color(0xFFE5E7EB))),
                  borderRadius:
                  BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Display & Text',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF333333)),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.close,
                            size: 22, color: Color(0xFF6B7280)),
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
                          border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF8B5CF6).withOpacity(0.12),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Text(
                          'The quick brown fox jumps over the lazy dog.',
                          textAlign: TextAlign.center,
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
                      const Text('Text Size',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF333333))),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Text('A',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF6B7280))),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 10,
                                thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 13),
                                activeTrackColor: const Color(0xFF8B5CF6),
                                inactiveTrackColor: const Color(0xFFE5E7EB),
                                thumbColor: Colors.white,
                                overlayColor:
                                const Color(0xFF8B5CF6).withOpacity(0.15),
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
                          const Text('A',
                              style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF6B7280))),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // Font Style
                      const Text('Font Style',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF333333))),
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
                      const Text('Color Theme',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF333333))),
                      const SizedBox(height: 12),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 12,
                        childAspectRatio: 2.0,
                        children: [
                          _themeButton(
                            ColorTheme.light,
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
                            ColorTheme.dark,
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
                            ColorTheme.pastel,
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
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF1E3A8A),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          _themeButton(
                            ColorTheme.highContrast,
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
                        ],
                      ),

                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),

              // Apply Button
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                decoration: const BoxDecoration(
                  border:
                  Border(top: BorderSide(color: Color(0xFFE5E7EB))),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: handleApply,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      backgroundColor: const Color(0xFF8B5CF6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 6,
                      shadowColor:
                      const Color(0xFF8B5CF6).withOpacity(0.35),
                    ),
                    child: const Text(
                      '✨ APPLY CHANGES',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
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