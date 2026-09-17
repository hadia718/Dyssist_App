import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class OcrUnsupportedException implements Exception {
  final String message;
  const OcrUnsupportedException(this.message);

  @override
  String toString() => message;
}

class OcrService {
  static final OcrService instance = OcrService._();

  OcrService._();

  TextRecognizer? _recognizer;

  TextRecognizer get _getRecognizer {
    _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
    return _recognizer!;
  }

  Future<String> extractTextFromImage(File imageFile) async {
    if (kIsWeb) {
      throw const OcrUnsupportedException(
        "Text scanning isn't supported on this platform yet. Please type the text instead.",
      );
    }

    final inputImage = InputImage.fromFile(imageFile);
    final recognizedText = await _getRecognizer.processImage(inputImage);
    return recognizedText.text.trim();
  }

  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}