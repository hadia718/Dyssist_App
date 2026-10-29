import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Single player shared by every voice-note bubble in the chat.
class ChatAudioController extends ChangeNotifier {
  ChatAudioController._() {
    _player.onPlayerStateChanged.listen((s) {
      _state = s;
      notifyListeners();
    });
    _player.onPositionChanged.listen((p) {
      _position = p;
      notifyListeners();
    });
    _player.onDurationChanged.listen((d) {
      _duration = d;
      notifyListeners();
    });
    _player.onPlayerComplete.listen((_) {
      _currentId = null;
      _position = Duration.zero;
      notifyListeners();
    });
  }

  static final ChatAudioController instance = ChatAudioController._();

  final AudioPlayer _player = AudioPlayer();

  String? _currentId;
  PlayerState _state = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _loading = false;

  String? get currentId => _currentId;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get loading => _loading;
  bool get isPlaying => _state == PlayerState.playing;

  /// Play / pause one message. Starting another stops the current one.
  Future<void> toggle(String id, Future<Source> Function() resolve) async {
    if (_currentId == id) {
      if (_loading) return;
      if (_state == PlayerState.playing) {
        await _player.pause();
        return;
      }
      if (_state == PlayerState.paused) {
        await _player.resume();
        return;
      }
    }

    _currentId = id;
    _loading = true;
    _position = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();
    try {
      await _player.stop();
      final source = await resolve();
      await _player.play(source);
    } catch (_) {
      _currentId = null;
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> seek(Duration to) async {
    if (_currentId == null) return;
    await _player.seek(to);
  }

  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
    _currentId = null;
    _position = Duration.zero;
    notifyListeners();
  }
}