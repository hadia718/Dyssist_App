import 'package:flutter/material.dart';

class FontProvider extends ChangeNotifier {
  String _fontFamily = 'Nunito'; // Default for parent/teacher/admin screens // default

  String get fontFamily => _fontFamily;

  void setFont(String font) {
    _fontFamily = font;
    notifyListeners();
  }
}