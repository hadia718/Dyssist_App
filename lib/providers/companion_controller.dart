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

enum CompanionAnimationState {
  idle,
  waving,
  thinking,
  celebrating,
  encouraging,
  resting,
}

class CompanionMessage {
  final String text;
  final bool fromChild;
  final DateTime time;

  CompanionMessage({
    required this.text,
    required this.fromChild,
    DateTime? time,
  }) : time = time ?? DateTime.now();
}

class CompanionController extends ChangeNotifier {
  final CompanionApiService _api;
  final TtsService _tts;

  CompanionController({
    CompanionApiService? api,
    TtsService? tts,
  })  : _api = api ?? companionApiService,
        _tts = tts ?? TtsService();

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

  // ── Sending a real message ────────────────────────────────
  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    await _send(text, isVisibleToChild: true);
  }

  Future<void> _send(String text, {required bool isVisibleToChild}) async {
    if (_childId == null) {
      debugPrint('[CompanionController] No childId set — cannot send.');
      return;
    }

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
      );

      _messages.add(CompanionMessage(text: reply, fromChild: false));
      _setAnimation(CompanionAnimationState.idle);

      if (_speakRepliesAloud) {
        // Fire-and-forget: speak() doesn't block on the full utterance,
        // and TtsService.speak() already handles its own init/errors.
        // ignore: unawaited_futures
        _tts.speak(reply);
      }
    } on CompanionApiException catch (e) {
      _messages.add(CompanionMessage(text: e.message, fromChild: false));
      _setAnimation(CompanionAnimationState.idle);
    } finally {
      _isWaitingForReply = false;
      notifyListeners();
    }
  }
}