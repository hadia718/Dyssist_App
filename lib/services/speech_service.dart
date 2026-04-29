import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:vosk_flutter/vosk_flutter.dart';
import 'dart:io';

class AppSpeechService {
  // ── Web (Native STT) ──────────────────────────────────────────────────────
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _speechAvailable = false;
  String _lastWebWords = '';

  // ── Android (Vosk Offline) ────────────────────────────────────────────────
  final VoskFlutterPlugin _vosk = VoskFlutterPlugin.instance();
  SpeechService? _voskSpeechService; // Vosk's internal service
  bool _voskReady = false;
  String _lastVoskWords = '';

  // Shared state
  bool _isListening = false;

  Future<void> init() async {
    if (kIsWeb) {
      _speechAvailable = await _speech.initialize();
    } else if (Platform.isAndroid || Platform.isIOS) {
      await _initVosk();
    }
  }

  Future<void> _initVosk() async {
    try {
      // Vosk 0.3.0 uses ModelLoader to extract a zip from assets
      final modelPath = await ModelLoader().loadFromAssets('assets/models/model.zip');
      final model = await _vosk.createModel(modelPath);
      
      final recognizer = await _vosk.createRecognizer(
        model: model,
        sampleRate: 16000,
      );
      
      _voskSpeechService = await _vosk.initSpeechService(recognizer);
      
      // Listen to results
      _voskSpeechService!.onResult().listen((result) {
        final data = json.decode(result);
        _lastVoskWords = data['text'] as String? ?? '';
      });
      
      _voskSpeechService!.onPartial().listen((partial) {
        final data = json.decode(partial);
        _lastVoskWords = data['partial'] as String? ?? '';
      });

      _voskReady = true;
    } catch (e) {
      print('Vosk init error: $e');
    }
  }

  Future<bool> startListening() async {
    if (_isListening) return false;

    if (kIsWeb) {
      if (!_speechAvailable) return false;
      _isListening = true;
      _lastWebWords = '';
      _speech.listen(
        onResult: (result) {
          _lastWebWords = result.recognizedWords;
        },
      );
      return true;
    } else {
      if (!_voskReady) return false;
      _isListening = true;
      _lastVoskWords = '';
      await _voskSpeechService!.start();
      return true;
    }
  }

  Future<String?> stopListeningAndGetResult() async {
    if (!_isListening) return null;
    _isListening = false;

    if (kIsWeb) {
      await _speech.stop();
      // Wait a tiny bit for the final result
      await Future.delayed(const Duration(milliseconds: 300));
      return _lastWebWords;
    } else {
      await _voskSpeechService!.stop();
      return _lastVoskWords;
    }
  }

  void dispose() {
    // Note: Vosk's SpeechService doesn't have a direct dispose, 
    // but the plugin manages the lifecycle.
  }
}
