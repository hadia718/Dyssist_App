import 'package:flutter/material.dart';

class FontProvider extends ChangeNotifier {
  String _fontFamily = 'OpenDyslexic'; // default

  String get fontFamily => _fontFamily;

  void setFont(String font) {
    _fontFamily = font;
    notifyListeners();
  }
}