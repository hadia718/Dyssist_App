import 'package:flutter/material.dart';

class FontProvider extends ChangeNotifier {
  String _fontFamily = 'Nunito';
  double _textScale = 1.0;
  String _colorTheme = 'light';

  String get fontFamily => _fontFamily;
  double get textScale => _textScale;
  String get colorTheme => _colorTheme;

  ThemeMode get themeMode => _colorTheme == 'dark' ? ThemeMode.dark : ThemeMode.light;

  void setFont(String font) {
    if (_fontFamily == font) return;
    _fontFamily = font;
    notifyListeners();
  }

  void applyDisplayPreferences({
    required String fontFamily,
    required double textScale,
    required String colorTheme,
  }) {
    _fontFamily = fontFamily;
    _textScale = textScale.clamp(0.85, 1.35).toDouble();
    _colorTheme = colorTheme;
    notifyListeners();
  }
}
