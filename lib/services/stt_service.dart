// lib/services/stt_service.dart
//
// Thin wrapper around the device's speech recogniser for the
// "Speech to Text" assistive tool.
//
// Four things are worth knowing before changing anything:
//
//  * A platform listen session is short-lived on mobile. Android ends it after
//    a second or two of silence, and iOS caps the session length. A child
//    dictating homework pauses to think all the time, so this service restarts
//    the session automatically until the child actually taps stop —
//    [isListening] stays true across those restarts so the UI doesn't flicker.
//    Chrome runs a continuous session by itself and needs no such help, so the
//    renewal is deliberately gentler there (see [_pauseFor], [_restartDelay]).
//
//  * Each session's transcript starts over from empty. Results are therefore
//    reported as *segments*: [onSegment] fires with interim text while the
//    child is speaking, then once more with isFinal true when the recogniser
//    commits. Callers append the final segments and treat interim text as a
//    preview, never as something to store.
//
//  * The platforms do not share an error vocabulary. Android says
//    `error_no_match`, the Web Speech API says `no-speech`, for the very same
//    thing. Both spellings live in the sets below; adding one platform's name
//    without the other's is how "I talk and nothing happens" bugs get made.
//
//  * "Heard nothing" is a normal outcome, not a failure. It is reported
//    through [onNothingHeard] so the screen can ask the child to try again,
//    and listening carries on.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'windows_dictation.dart';

/// Why listening stopped, so the screen can say something useful.
enum SttStopReason {
  /// The child tapped the mic to stop.
  user,

  /// Recognition can't continue (no permission, no recogniser, etc.).
  error,
}

/// What went wrong, in terms the screen can explain to a child.
enum SttIssue {
  /// The microphone was blocked. Fixed in the OS/browser settings.
  permission,

  /// No usable microphone on the device.
  noMicrophone,

  /// The recogniser needs a connection and didn't have one.
  network,

  /// Speech recognition isn't available here at all.
  unavailable,

  /// Something else the recogniser couldn't recover from.
  unknown,
}

class SttService {
  final SpeechToText _speech = SpeechToText();

  static bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  /// On Windows speech_to_text's plugin never delivers results, so speech is
  /// recorded and transcribed by the Dyssist API instead — see
  /// windows_dictation.dart.
  final WindowsDictation? _windows = _isWindows ? WindowsDictation() : null;

  /// The in-flight or completed init. Kept so that a tap arriving while the
  /// warm-up is still running waits for that same call instead of reading a
  /// half-set _available and concluding the device can't listen. Cleared again
  /// on failure so a denied microphone can be retried by tapping again.
  Future<bool>? _initFuture;
  bool _available = false;

  /// What the child asked for, as opposed to whether a platform session
  /// happens to be open at this instant. Restarts are invisible to the UI.
  bool _wantListening = false;

  /// Whether the UI has been told listening began. A session that only opens
  /// on a retry still has to report the start, but the silent renewals after
  /// it must not report it again.
  bool _notifiedStart = false;

  /// Guards against two restarts being scheduled for the same gap.
  bool _restartPending = false;
  Timer? _restartTimer;

  /// Consecutive failures to get a session open. Used to back off instead of
  /// spinning on a recogniser that isn't going to come back.
  int _failedStarts = 0;
  static const _maxFailedStarts = 3;

  String? _localeId;

  /// Locale used for the *current* listening spell, if it differs from the
  /// resolved system locale — e.g. the companion chat's mic can ask for
  /// 'ur-PK' so a child speaking Urdu is understood, without changing the
  /// locale every other screen gets by default.
  String? _sessionLocaleId;
  /// The latest interim transcript of the current session, and whether that
  /// session ever produced a final result. Chrome frequently ends a session
  /// having only ever sent interim text; without these the child's words would
  /// be shown in the preview and then silently dropped when the session turned
  /// over. See [_holdInterim].
  String _pendingInterim = '';
  bool _gotFinalThisSession = false;

  /// A partial transcript whose session just ended without a final result.
  /// It is HELD for a short grace period instead of being committed at once,
  /// because the platform very often delivers the real final result a moment
  /// *after* the "done" status. Committing the partial immediately and then
  /// committing the late final is what made phrases appear twice.
  String _heldInterim = '';
  Timer? _heldTimer;
  static const _holdGrace = Duration(milliseconds: 1500);

  /// The last phrase handed to the screen, so an identical final that arrives
  /// twice in quick succession can be recognised and dropped.
  String _lastCommittedNorm = '';
  DateTime _lastCommittedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Interim and final transcripts for the current session. Text is only
  /// final when [isFinal] is true; interim text is replaced, not appended.
  void Function(String text, bool isFinal)? onSegment;

  /// Microphone loudness, normalised to 0..1, for the mic animation.
  /// Android only — web and desktop never report a level.
  void Function(double level)? onLevel;

  /// Fired when listening actually starts, and when it fully stops.
  VoidCallback? onListeningStarted;
  void Function(SttStopReason reason)? onListeningStopped;

  /// The recogniser listened but picked nothing up. Listening continues —
  /// this is a cue to ask the child to speak again, not an error.
  VoidCallback? onNothingHeard;

  /// Fired with a child-friendly message when recognition can't continue.
  void Function(String message, SttIssue issue)? onError;

  bool get isAvailable => _available;

  /// True from the moment the child taps record until they tap stop — it does
  /// not dip while a session is being restarted.
  bool get isListening => _wantListening;

  /// Chrome keeps a continuous session open by itself. Handing it a pauseFor
  /// makes speech_to_text tear that session down a few seconds after it opens
  /// if nothing has been recognised yet — which is exactly what happens while
  /// a child draws breath, and the teardown takes the in-flight recognition
  /// with it. Mobile genuinely needs the pause to notice silence.
  Duration? get _pauseFor => kIsWeb ? null : const Duration(seconds: 4);

  /// Restarting a Chrome session that is merely between phrases throws away a
  /// working connection to the recognition service, so renew it more lazily.
  Duration get _restartDelay => kIsWeb
      ? const Duration(milliseconds: 700)
      : const Duration(milliseconds: 250);

  /// Sets up the platform recogniser. Safe to call repeatedly and from more
  /// than one place at once; the real work happens once.
  Future<bool> init() {
    if (_windows != null) {
      _available = true;
      return Future.value(true);
    }
    return _initFuture ??= _doInit();
  }

  Future<bool> _doInit() async {
    try {
      _available = await _speech.initialize(
        onError: _handleError,
        onStatus: _handleStatus,
        // A child's pause shouldn't be mistaken for the end of a thought;
        // give the recogniser room to send its final result.
        finalTimeout: const Duration(milliseconds: 1200),
      );
    } catch (e) {
      debugPrint('[Stt] initialize failed: $e');
      _available = false;
    }

    if (_available) {
      await _resolveLocale();
    } else {
      // A refused microphone can be granted later, so don't remember the
      // failure — the next tap should try again rather than be told no.
      _initFuture = null;
    }
    return _available;
  }

  /// Prefers an English locale, falling back to whatever the device offers.
  Future<void> _resolveLocale() async {
    try {
      final system = await _speech.systemLocale();
      if (system != null && system.localeId.toLowerCase().startsWith('en')) {
        _localeId = system.localeId;
        return;
      }

      final locales = await _speech.locales();
      for (final locale in locales) {
        if (locale.localeId.toLowerCase().startsWith('en')) {
          _localeId = locale.localeId;
          return;
        }
      }
      _localeId = system?.localeId;
    } catch (e) {
      debugPrint('[Stt] locale lookup failed: $e');
    }
  }

  /// True if the microphone has already been granted, without prompting.
  Future<bool> get hasPermission async {
    if (_windows != null) return true;
    try {
      return await _speech.hasPermission;
    } catch (_) {
      return false;
    }
  }

  /// Starts listening, prompting for the microphone if needed.
  ///
  /// [localeId] overrides the resolved system locale for just this
  /// listening spell — e.g. pass 'ur-PK' to recognise Urdu speech. Leave it
  /// null to use the same locale every other screen gets by default.
  Future<void> start({String? localeId}) async {
    if (_wantListening) return;

    if (!await init()) {
      onError?.call(
        _messageFor(SttIssue.unavailable),
        SttIssue.unavailable,
      );
      return;
    }

    _sessionLocaleId = localeId ?? _localeId;
    _wantListening = true;
    _failedStarts = 0;
    _notifiedStart = false;
    _pendingInterim = '';
    _gotFinalThisSession = false;

    final windows = _windows;
    if (windows != null) {
      await _startWindows(windows, localeId ?? _localeId);
      return;
    }

    await _openSession();
  }

  /// Windows records one continuous session until stop. Interim segments are
  /// only a "…" placeholder while a phrase is transcribed, so nothing is kept
  /// as pending text; finished phrases can still arrive after stop.
  Future<void> _startWindows(WindowsDictation windows, String? localeId) async {
    windows
      ..onReady = () {
        if (!_wantListening || _notifiedStart) return;
        _notifiedStart = true;
        onListeningStarted?.call();
      }
      ..onSegment = (text, isFinal) {
        final trimmed = text.trim();
        if (trimmed.isEmpty || (!isFinal && !_wantListening)) return;
        onSegment?.call(trimmed, isFinal);
      }
      ..onLevel = (level) {
        onLevel?.call(level);
      }
      ..onFailed = (message) {
        if (!_wantListening) return;
        final issue =
        message == 'audio' ? SttIssue.noMicrophone : SttIssue.network;
        _pendingInterim = '';
        _finish(SttStopReason.error);
        unawaited(windows.stop());
        onError?.call(_messageFor(issue), issue);
      };
    await windows.start(localeId: localeId);
  }

  /// Opens one platform listen session. Returns false if it couldn't start.
  Future<bool> _openSession() async {
    if (!_wantListening) return false;

    try {
      await _speech.listen(
        onResult: _handleResult,
        onSoundLevelChange: _handleLevel,
        localeId: _sessionLocaleId,
        // Sessions are restarted automatically, so this only bounds how long
        // a single one runs before being renewed.
        listenFor: const Duration(minutes: 5),
        pauseFor: _pauseFor,
        listenOptions: SpeechListenOptions(
          // Long-form dictation rather than a short command.
          listenMode: ListenMode.dictation,
          partialResults: true,
          // Errors are handled here so listening can survive a pause.
          cancelOnError: false,
          autoPunctuation: true,
        ),
      );
      _failedStarts = 0;
      if (!_notifiedStart) {
        _notifiedStart = true;
        onListeningStarted?.call();
      }
      return true;
    } catch (e) {
      debugPrint('[Stt] listen failed: $e');
      _failedStarts++;
      if (_failedStarts >= _maxFailedStarts) {
        _finish(SttStopReason.error);
        onError?.call(
          "The microphone stopped working. Try again in a moment. 🎤",
          SttIssue.unknown,
        );
      } else {
        _scheduleRestart(const Duration(milliseconds: 600));
      }
      return false;
    }
  }

  /// Ends listening at the child's request, keeping any final result the
  /// recogniser is still about to deliver.
  Future<void> stop() async {
    if (!_wantListening) return;
    // Tapping stop mid-phrase must not discard what was already heard, but the
    // recogniser usually still delivers a final result after stop — hold the
    // partial until we know whether it does.
    _holdInterim();
    _finish(SttStopReason.user);

    final windows = _windows;
    if (windows != null) {
      await windows.stop();
      return;
    }

    try {
      await _speech.stop();
    } catch (e) {
      debugPrint('[Stt] stop failed: $e');
    }
  }

  /// Ends listening and throws away the in-flight result.
  Future<void> cancel() async {
    if (!_wantListening) return;
    // cancel(), unlike stop(), is meant to throw the in-flight result away.
    _pendingInterim = '';
    _heldInterim = '';
    _heldTimer?.cancel();
    _heldTimer = null;
    _finish(SttStopReason.user);

    final windows = _windows;
    if (windows != null) {
      await windows.stop();
      return;
    }

    try {
      await _speech.cancel();
    } catch (e) {
      debugPrint('[Stt] cancel failed: $e');
    }
  }

  /// Clears listening state and tells the UI, without touching the platform.
  void _finish(SttStopReason reason) {
    final wasListening = _wantListening;
    _wantListening = false;
    _notifiedStart = false;
    _restartPending = false;
    _restartTimer?.cancel();
    _restartTimer = null;
    onLevel?.call(0);
    if (wasListening) onListeningStopped?.call(reason);
  }

  void _scheduleRestart(Duration delay) {
    if (!_wantListening || _restartPending) return;
    _restartPending = true;
    _restartTimer?.cancel();
    _restartTimer = Timer(delay, () async {
      _restartPending = false;
      if (!_wantListening) return;
      await _openSession();
    });
  }

  void _handleResult(SpeechRecognitionResult result) {
    final text = result.recognizedWords.trim();
    if (text.isEmpty) return;

    if (result.finalResult) {
      // If a partial from the session that just ended is being held, this
      // final is (almost always) its finished version: it replaces the held
      // text rather than being added after it.
      _settleHeldAgainst(text);
      _pendingInterim = '';
      _gotFinalThisSession = true;
      _emitFinal(text);
    } else {
      _pendingInterim = text;
      // New words are in flight that no final has covered yet.
      _gotFinalThisSession = false;
      onSegment?.call(text, false);
    }
  }

  /// Hands a committed phrase to the screen, unless it is an exact repeat of
  /// the phrase committed a moment ago (some recognisers send the same final
  /// result twice).
  void _emitFinal(String text) {
    final norm = _normalise(text);
    final now = DateTime.now();
    if (norm.isNotEmpty &&
        norm == _lastCommittedNorm &&
        now.difference(_lastCommittedAt) < const Duration(seconds: 2)) {
      return;
    }
    _lastCommittedNorm = norm;
    _lastCommittedAt = now;
    onSegment?.call(text, true);
  }

  /// Holds the last partial transcript of a session that ended without a final
  /// result. If no final arrives within [_holdGrace] the held text is
  /// committed, so words are still never lost — but if the final does arrive
  /// it takes the held text's place and nothing is said twice.
  void _holdInterim() {
    final pending = _pendingInterim;
    _pendingInterim = '';
    if (pending.isEmpty || _gotFinalThisSession) return;

    // An earlier held phrase that never got a final goes out first, so order
    // is kept.
    _commitHeld();
    _heldInterim = pending;
    _heldTimer = Timer(_holdGrace, _commitHeld);
  }

  void _commitHeld() {
    _heldTimer?.cancel();
    _heldTimer = null;
    final held = _heldInterim;
    _heldInterim = '';
    if (held.isNotEmpty) _emitFinal(held);
  }

  /// Called when a final result arrives. If a partial is being held and the
  /// final is a finished version of the same utterance, the held text is
  /// dropped. If it is a different utterance, the held text is committed first
  /// so the words stay in the order they were spoken.
  void _settleHeldAgainst(String finalText) {
    if (_heldInterim.isEmpty) return;
    if (_sameUtterance(_heldInterim, finalText)) {
      _heldInterim = '';
      _heldTimer?.cancel();
      _heldTimer = null;
    } else {
      _commitHeld();
    }
  }

  static String _normalise(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r"[^\p{L}\p{N}\s']", unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Two transcripts count as the same utterance when they start with the same
  /// words — the recogniser often corrects or extends a partial when it
  /// finalises it ("my name is" -> "my name is Habia").
  static bool _sameUtterance(String a, String b) {
    final x = _normalise(a).split(' ');
    final y = _normalise(b).split(' ');
    if (x.isEmpty || y.isEmpty || x.first.isEmpty || y.first.isEmpty) {
      return false;
    }
    final needed = math.min(2, math.min(x.length, y.length));
    var common = 0;
    while (common < x.length && common < y.length && x[common] == y[common]) {
      common++;
    }
    return common >= needed;
  }

  /// Android reports roughly -2..10, iOS a wider negative decibel range.
  /// Both are squashed into 0..1 so the animation behaves the same way.
  void _handleLevel(double level) {
    final normalised = level < 0 ? (level + 2) / 12 : level / 10;
    onLevel?.call(normalised.clamp(0.0, 1.0));
  }

  void _handleStatus(String status) {
    // A session ending is normal — the child is just pausing. Renew it unless
    // they've asked to stop.
    if (status == SpeechToText.notListeningStatus ||
        status == SpeechToText.doneStatus) {
      // Rescue anything this session heard but never finalised, before the
      // next session resets the transcript to empty. It is held briefly, not
      // committed, because the final result often lands just after this
      // status event.
      _holdInterim();
      _gotFinalThisSession = false;
      if (_wantListening) _scheduleRestart(_restartDelay);
    }
  }

  /// Codes meaning "the child paused", not "something broke". Both platform
  /// spellings are listed — see the note at the top of the file.
  static const _heardNothing = {
    'error_no_match', // Android
    'error_speech_timeout', // Android
    'no-speech', // Web
  };

  /// Codes meaning the session was interrupted but can simply be reopened.
  static const _retryable = {
    'error_retry', // Android
    'error_busy', // Android
    'error_client', // Android
    'error_recognizer_busy', // Android
    'error_timeout', // Android
    'error_network_timeout', // Android
    'aborted', // Web — a session Chrome or we tore down
  };

  /// The mic hasn't been released by the previous session yet; wait longer.
  static const _slowRetry = {'error_busy', 'error_recognizer_busy'};

  /// Maps a platform error code to something the child can be told.
  static SttIssue _issueFor(String code) {
    switch (code) {
      case 'not-allowed': // Web
      case 'service-not-allowed': // Web
      case 'error_permission': // Android
        return SttIssue.permission;
      case 'audio-capture': // Web
      case 'error_audio': // Android
        return SttIssue.noMicrophone;
      case 'network': // Web
      case 'error_network': // Android
        return SttIssue.network;
      case 'language-not-supported': // Web
      case 'error_language_not_supported': // Android
        return SttIssue.unavailable;
    }
    if (code.contains('permission')) return SttIssue.permission;
    return SttIssue.unknown;
  }

  static String _messageFor(SttIssue issue) {
    switch (issue) {
      case SttIssue.permission:
        return "Dyssist needs permission to use the microphone. 🎤";
      case SttIssue.noMicrophone:
        return "No microphone found. Plug one in and try again. 🎤";
      case SttIssue.network:
        return "Speaking needs the internet. Check your connection. 🌐";
      case SttIssue.unavailable:
        return "Speech to Text isn't available on this device yet. 🎤";
      case SttIssue.unknown:
        return "The microphone had a problem. Let's try again! 🎤";
    }
  }

  void _handleError(SpeechRecognitionError error) {
    final code = error.errorMsg;
    debugPrint('[Stt] error: $code (permanent: ${error.permanent})');

    // The child simply didn't say anything the recogniser could use. Tell the
    // screen so it can prompt them, and keep the session going.
    if (_heardNothing.contains(code)) {
      onNothingHeard?.call();
      if (_wantListening) _scheduleRestart(_restartDelay);
      return;
    }

    if (_retryable.contains(code)) {
      if (_wantListening) {
        _scheduleRestart(Duration(
          milliseconds: _slowRetry.contains(code) ? 800 : 300,
        ));
      }
      return;
    }

    final issue = _issueFor(code);
    _finish(SttStopReason.error);
    onError?.call(_messageFor(issue), issue);
  }

  /// Releases the recogniser. Call from the screen's dispose.
  void dispose() {
    _wantListening = false;
    _restartTimer?.cancel();
    _restartTimer = null;
    _heldTimer?.cancel();
    _heldTimer = null;
    onSegment = null;
    onLevel = null;
    onListeningStarted = null;
    onListeningStopped = null;
    onNothingHeard = null;
    onError = null;
    final windows = _windows;
    if (windows != null) {
      windows.stop();
      return;
    }
    try {
      _speech.cancel();
    } catch (_) {
      // Nothing was listening.
    }
  }
}