// lib/providers/companion_controller.dart
//
// Central brain of the companion character. Screens report what's
// happening ("child is on Sound Smash, level 2, just got something
// wrong") and this controller decides how the character should react,
// talks to the AI backend, and keeps the conversation history + TTS
// in sync — all in one place so no screen has to know about any of
// that directly.

import 'package:flutter/foundation.dart';
import '../services/companion_api_service.dart';
import '../services/tts_service.dart';
import '../services/child_service.dart';

enum CompanionAnimationState {
  idle,
  waving,
  thinking,
  celebrating,
  encouraging,
  resting,
  // Mouth-flapping loop shown while a reply is actually being read aloud
  // by TTS. The character widget cycles its own art frames for this —
  // the controller just needs to turn it on/off at the right moments.
  talking,
}

class CompanionMessage {
  final String text;
  final bool fromChild;
  final DateTime time;
  // True for local "something went wrong" messages — shown to the child but
  // never sent back to the AI as part of the conversation memory.
  final bool isError;

  CompanionMessage({
    required this.text,
    required this.fromChild,
    DateTime? time,
    this.isError = false,
  }) : time = time ?? DateTime.now();
}

class CompanionController extends ChangeNotifier {
  final CompanionApiService _api;
  final TtsService _tts;

  CompanionController({
    CompanionApiService? api,
    TtsService? tts,
  })  : _api = api ?? companionApiService,
        _tts = tts ?? TtsService() {
    // Keep Lexi's talking animation locked to the real audio: it starts
    // exactly when the engine starts speaking and stops exactly when it
    // finishes (or errors out), regardless of how long the text was.
    _tts.onStart = () => _setAnimation(CompanionAnimationState.talking);
    _tts.onComplete = () {
      if (_animationState == CompanionAnimationState.talking) {
        _setAnimation(CompanionAnimationState.idle);
      }
    };
    _tts.onError = (_) {
      if (_animationState == CompanionAnimationState.talking) {
        _setAnimation(CompanionAnimationState.idle);
      }
    };

    // Friendly, child-like voice instead of the phone's default (male) one.
    // Fire-and-forget: speak() re-applies it before every reply anyway.
    // ignore: unawaited_futures
    _tts.useCompanionVoice();
  }

  /// Stops any reply that is currently being read aloud and returns the
  /// character to idle. Used when the chat closes, the child leaves, the
  /// "speak replies" switch is turned off, or a new message is sent.
  void stopSpeaking() {
    // ignore: unawaited_futures
    _tts.stop();
    if (_animationState == CompanionAnimationState.talking) {
      _animationState = CompanionAnimationState.idle;
      notifyListeners();
    }
  }

  // ── Identity ──────────────────────────────────────────────
  String? _childId;
  void setChildId(String? childId) => _childId = childId;

  // ── Visibility / chat state ──────────────────────────────
  bool _isChatOpen = false;
  bool get isChatOpen => _isChatOpen;

  bool _speakRepliesAloud = true;
  bool get speakRepliesAloud => _speakRepliesAloud;
  void setSpeakRepliesAloud(bool value) {
    _speakRepliesAloud = value;
    if (!value) stopSpeaking();
    notifyListeners();
  }

  void openChat() {
    _isChatOpen = true;
    if (_animationState == CompanionAnimationState.resting) {
      _animationState = CompanionAnimationState.idle;
    }
    notifyListeners();
  }

  void closeChat() {
    _isChatOpen = false;
    stopSpeaking(); // closing the chat must silence the voice
    notifyListeners();
  }

  // ── Animation state ───────────────────────────────────────
  CompanionAnimationState _animationState = CompanionAnimationState.idle;
  CompanionAnimationState get animationState => _animationState;

  void _setAnimation(CompanionAnimationState state) {
    _animationState = state;
    notifyListeners();
  }

  // ── Conversation ──────────────────────────────────────────
  final List<CompanionMessage> _messages = [
    CompanionMessage(
      text: "Hi! I'm here to help while you play and learn. Tap me any "
          "time you're stuck! 🤖✨",
      fromChild: false,
    ),
  ];
  List<CompanionMessage> get messages => List.unmodifiable(_messages);

  bool _isWaitingForReply = false;
  bool get isWaitingForReply => _isWaitingForReply;

  // ── Context reporting ─────────────────────────────────────
  // What screen/activity the child is currently on. Screens call
  // updateScreenContext() whenever something relevant changes
  // (entering a screen, moving to a new level, etc).
  Map<String, dynamic> _screenContext = {};
  Map<String, dynamic> get screenContext => Map.unmodifiable(_screenContext);

  void updateScreenContext(Map<String, dynamic> context) {
    // Replace, don't merge: each caller already sends a full, self-contained
    // snapshot of "where the child is right now" (see the call sites in
    // every game/assessment screen). Merging used to let stale keys from a
    // previous screen (e.g. leftover 'word'/'wordNumber' from Sound to
    // Spell) survive into a new screen's context, so the companion could
    // end up describing a different game than the one on screen.
    _screenContext = Map<String, dynamic>.from(context);
    // Context changing usually means a new screen — reset the wrong-answer
    // streak so an old streak doesn't trigger a nudge on a fresh screen.
    _wrongStreak = 0;
  }

  /// Clears context when leaving a child-facing area entirely
  /// (e.g. going back to the parent dashboard).
  void clearScreenContext() {
    _screenContext = {};
    _wrongStreak = 0;
    // The overlay is hidden on the screen we're leaving to, so make sure
    // nothing keeps talking (and the chat doesn't pop back open later).
    if (_isChatOpen) {
      closeChat();
    } else {
      stopSpeaking();
    }
  }

  // ── Proactive nudging ─────────────────────────────────────
  int _wrongStreak = 0;
  static const int _nudgeThreshold = 2;

  void reportCorrectAnswer() {
    _wrongStreak = 0;
    _setAnimation(CompanionAnimationState.celebrating);
    Future.delayed(const Duration(seconds: 2), () {
      if (_animationState == CompanionAnimationState.celebrating) {
        _setAnimation(CompanionAnimationState.idle);
      }
    });
  }

  /// Call this whenever the child gets an answer wrong. After
  /// [_nudgeThreshold] wrong answers in a row on the same context,
  /// the companion offers a hint on its own without being asked.
  void reportWrongAnswer() {
    _wrongStreak++;
    _setAnimation(CompanionAnimationState.encouraging);

    if (_wrongStreak >= _nudgeThreshold) {
      _wrongStreak = 0;
      _sendProactiveNudge();
    }
  }

  Future<void> _sendProactiveNudge() async {
    if (_childId == null) return;
    openChat();
    await _send(
      "(The child has gotten a couple of answers wrong in a row on this "
          "activity. Offer a short, gentle hint or word of encouragement "
          "without being asked.)",
      isVisibleToChild: false,
    );
  }

  // ── Short-term memory ─────────────────────────────────────
  // How many recent messages the bot gets to see, and how old they may be.
  static const int _memoryMessages = 8;
  static const Duration _memoryMaxAge = Duration(minutes: 30);

  /// The last few real conversation turns (child + companion), oldest first.
  /// Skips the built-in welcome message and local error messages.
  List<Map<String, String>> _buildHistory() {
    final cutoff = DateTime.now().subtract(_memoryMaxAge);
    final turns = _messages
        .skip(1) // the hard-coded "Hi! I'm here to help..." greeting
        .where((m) => !m.isError && m.time.isAfter(cutoff))
        .toList();
    final recent = turns.length > _memoryMessages
        ? turns.sublist(turns.length - _memoryMessages)
        : turns;
    return recent
        .map((m) => {
      'role': m.fromChild ? 'child' : 'companion',
      'text': m.text,
    })
        .toList();
  }

  // ── Sending a real message ────────────────────────────────
  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    await _send(text, isVisibleToChild: true);
  }

  Future<void> _send(String text, {required bool isVisibleToChild}) async {
    if (_childId == null) {
      final restored = await childService.ensureCurrentChild();
      final id = restored?['id']?.toString();
      if (id != null && id.isNotEmpty) _childId = id;
    }
    if (_childId == null) {
      debugPrint('[CompanionController] No childId set — cannot send.');
      return;
    }

    // Build the short-term memory BEFORE adding the new message, so the
    // new message isn't sent twice (the server adds it itself). Lives only
    // in this list, which disappears when the app is closed.
    final history = _buildHistory();

    // Don't let the previous reply keep talking over the new question.
    stopSpeaking();

    if (isVisibleToChild) {
      _messages.add(CompanionMessage(text: text, fromChild: true));
    }
    _isWaitingForReply = true;
    _setAnimation(CompanionAnimationState.thinking);

    try {
      final reply = await _api.sendMessage(
        childId: _childId!,
        message: text,
        context: _screenContext,
        history: history,
      );

      _messages.add(CompanionMessage(text: reply, fromChild: false));

      // Only read it aloud if the chat is still open — if the child closed
      // it while we were waiting, the reply is kept in the history silently.
      if (_speakRepliesAloud && _isChatOpen) {
        // Don't force idle here — the onStart handler wired in the
        // constructor will switch to `talking` the instant the engine
        // actually begins speaking, and onComplete brings her back to
        // idle when she's done. Fire-and-forget: speak() doesn't block,
        // and TtsService already handles its own init/errors.
        // ignore: unawaited_futures
        _tts.speak(reply);
      } else {
        _setAnimation(CompanionAnimationState.idle);
      }
    } on CompanionApiException catch (e) {
      _messages.add(CompanionMessage(
          text: e.message, fromChild: false, isError: true));
      _setAnimation(CompanionAnimationState.idle);
    } finally {
      _isWaitingForReply = false;
      notifyListeners();
    }
  }
}