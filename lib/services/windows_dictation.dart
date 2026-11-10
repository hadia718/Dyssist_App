// lib/services/windows_dictation.dart
//
// Speech recognition for the Windows desktop app.
//
// speech_to_text's Windows plugin (speech_to_text_windows, still a beta)
// hears the microphone but its results never reach Flutter, and Windows' own
// offline recogniser is too inaccurate for children's speech. So on Windows
// the microphone is recorded with the `record` package and each spoken phrase
// is sent to the Dyssist API's /transcribe endpoint (Whisper), the same
// service the phonics games already use.
//
// Recording is cut into phrases at pauses: once speech has been heard and the
// mic then stays quiet for [_pauseToCut], that piece is closed, a new one is
// started straight away, and the finished piece is transcribed in the
// background. Results are delivered in the order they were spoken.
//
// Only used on Windows — see SttService.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../config/app_config.dart';

class WindowsDictation {
  AudioRecorder? _recorder;
  StreamSubscription<Amplitude>? _amplitude;
  bool _active = false;

  /// The piece being recorded now, and what has been heard in it.
  String? _piecePath;
  DateTime _pieceStarted = DateTime.now();
  DateTime? _lastSpeech;
  bool _heardSpeech = false;
  int _pieceNumber = 0;

  /// Keeps transcriptions in spoken order even when a later, shorter piece
  /// comes back from the server first.
  Future<void> _delivery = Future.value();

  /// Shown in place of the words while a phrase is being transcribed.
  static const pendingText = '…';

  /// Louder than this (dBFS) counts as speech.
  static const double _speechDb = -38;

  /// Quiet this long after speech ends the phrase.
  static const _pauseToCut = Duration(milliseconds: 1100);

  /// A phrase is cut at this length even without a pause, to keep uploads
  /// small and text appearing regularly.
  static const _maxPiece = Duration(seconds: 25);

  /// Whisper's well-known inventions for near-silent audio.
  static const _hallucinations = {
    'thank you.', 'thank you', 'thanks for watching!', 'thanks for watching.',
    'you', '.', 'bye.', 'bye',
  };

  /// [isFinal] false carries [pendingText] while a phrase is being
  /// transcribed; true carries the transcribed phrase.
  void Function(String text, bool isFinal)? onSegment;
  void Function(double level)? onLevel;
  VoidCallback? onReady;

  /// Recording couldn't start ('audio') or a phrase couldn't be transcribed
  /// ('network').
  void Function(String message)? onFailed;

  bool get isRunning => _active;

  Future<void> start({String? localeId}) async {
    if (_active) return;
    _active = true;

    // Wake the API (it sleeps on Render) while the child starts talking.
    unawaited(http
        .get(Uri.parse('${AppConfig.apiBaseUrl}/health'))
        .timeout(const Duration(seconds: 60))
        .then((_) {}, onError: (_) {}));

    final recorder = AudioRecorder();
    _recorder = recorder;
    try {
      if (!await recorder.hasPermission()) {
        throw Exception('microphone permission denied');
      }
      await _startPiece();
    } catch (e) {
      debugPrint('[WinDictation] could not start recording: $e');
      await _shutdown();
      onFailed?.call('audio');
      return;
    }

    _amplitude = recorder
        .onAmplitudeChanged(const Duration(milliseconds: 150))
        .listen(_handleAmplitude);
    onReady?.call();
  }

  Future<void> _startPiece() async {
    final dir = await getTemporaryDirectory();
    _pieceNumber++;
    final path = '${dir.path}${Platform.pathSeparator}'
        'dyssist_dictation_${DateTime.now().millisecondsSinceEpoch}_$_pieceNumber.wav';
    await _recorder!.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
    _piecePath = path;
    _pieceStarted = DateTime.now();
    _lastSpeech = null;
    _heardSpeech = false;
  }

  bool _cutting = false;

  void _handleAmplitude(Amplitude amp) {
    if (!_active || _cutting) return;
    final db = amp.current.isFinite ? amp.current : -160.0;
    onLevel?.call(((db + 50) / 50).clamp(0.0, 1.0));

    final now = DateTime.now();
    if (db > _speechDb) {
      if (!_heardSpeech) onSegment?.call(pendingText, false);
      _heardSpeech = true;
      _lastSpeech = now;
    }

    final pausedAfterSpeech = _heardSpeech &&
        _lastSpeech != null &&
        now.difference(_lastSpeech!) >= _pauseToCut;
    final tooLong = now.difference(_pieceStarted) >= _maxPiece;
    if (pausedAfterSpeech || tooLong) unawaited(_cutPiece());
  }

  /// Closes the current piece, starts the next one, and transcribes the
  /// closed piece if anything was said in it.
  Future<void> _cutPiece() async {
    if (_cutting || !_active) return;
    _cutting = true;
    final hadSpeech = _heardSpeech;
    try {
      final path = await _recorder!.stop() ?? _piecePath;
      if (_active) await _startPiece();
      if (path != null) _queue(path, hadSpeech);
    } catch (e) {
      debugPrint('[WinDictation] could not cut recording: $e');
    } finally {
      _cutting = false;
    }
  }

  void _queue(String path, bool hadSpeech) {
    final text = hadSpeech ? _transcribe(path) : _discard(path);
    _delivery = _delivery.then((_) async {
      final result = await text;
      if (result != null && result.isNotEmpty) onSegment?.call(result, true);
    });
  }

  Future<String?> _discard(String path) async {
    _deleteQuietly(path);
    return null;
  }

  Future<String?> _transcribe(String path) async {
    try {
      final request = http.MultipartRequest(
          'POST', Uri.parse('${AppConfig.apiBaseUrl}/transcribe'))
        ..files.add(await http.MultipartFile.fromPath('audio', path,
            filename: 'speech.wav'));
      final response = await () async {
        final streamed = await request.send();
        return http.Response.fromStream(streamed);
      }()
          .timeout(const Duration(seconds: 90));
      if (response.statusCode != 200) {
        throw Exception('server ${response.statusCode}: ${response.body}');
      }
      final text =
          ((jsonDecode(response.body) as Map<String, dynamic>)['text'] as String? ??
                  '')
              .trim();
      if (_hallucinations.contains(text.toLowerCase())) return null;
      return text;
    } catch (e) {
      debugPrint('[WinDictation] transcription failed: $e');
      onFailed?.call('network');
      return null;
    } finally {
      _deleteQuietly(path);
    }
  }

  /// Stops listening. The phrase in progress is still transcribed and
  /// delivered (after any earlier ones).
  Future<void> stop() async {
    if (!_active) return;
    _active = false;
    final hadSpeech = _heardSpeech;
    String? path;
    try {
      path = await _recorder?.stop() ?? _piecePath;
    } catch (e) {
      debugPrint('[WinDictation] stop failed: $e');
    }
    await _shutdown();
    if (path != null) _queue(path, hadSpeech);
  }

  Future<void> _shutdown() async {
    _active = false;
    await _amplitude?.cancel();
    _amplitude = null;
    final recorder = _recorder;
    _recorder = null;
    try {
      await recorder?.dispose();
    } catch (_) {}
    onLevel?.call(0);
  }

  void _deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }
}
