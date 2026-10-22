// lib/services/tts_service.dart
//
// Thin wrapper around the device's text-to-speech engine for the
// "Text to Speech" assistive tool.
//
// Two things here are worth knowing before changing anything:
//
//  * Voice gender is a best-effort choice. Android only reports a voice's
//    name (e.g. "en-us-x-sfg#female_1-local"), so the gender has to be read
//    out of that name. When no voice announces a gender — common on newer
//    Google voices and on Windows — the pitch is shifted instead, so the
//    child still hears a clear difference between the two options.
//
//  * Word progress (the callback that drives highlighting) is only emitted
//    natively on Android 8+, iOS and web. The screen keeps its own estimated
//    ticker as a fallback, so highlighting still works where the engine
//    stays silent about progress.

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../providers/accessibility_provider.dart';

enum TtsGender { female, male }

/// Speech rates in flutter_tts units (Android doubles this internally, so
/// 0.5 is the normal speaking rate on every platform).
class TtsRate {
  static const double slow = 0.3;
  static const double normal = 0.5;
  static const double fast = 0.75;
}

class TtsService {
  final FlutterTts _tts = FlutterTts();

  bool _initialised = false;

  /// Voices for each gender, resolved once on the first configure() call.
  /// A null entry means "the engine has no voice we could identify as that
  /// gender" — pitch is used to tell them apart in that case.
  final Map<TtsGender, Map<String, String>?> _voices = {};
  bool _voicesResolved = false;

  /// Fired with character offsets into the *spoken* string as each word
  /// starts. Not emitted on every platform — see the note at the top.
  void Function(int start, int end)? onProgress;

  /// Fired when the engine reaches the end of the utterance on its own.
  VoidCallback? onComplete;

  /// Fired when the engine reports a problem.
  void Function(String message)? onError;

  bool get isInitialised => _initialised;

  Future<void> init() async {
    if (_initialised) return;

    try {
      await _tts.setLanguage('en-US');
    } catch (e) {
      debugPrint('[Tts] setLanguage failed: $e');
    }

    // Never await speak(): the screen drives its own state from the
    // handlers below, and an awaited speak would block until the whole
    // passage finished.
    try {
      await _tts.awaitSpeakCompletion(false);
    } catch (_) {
      // Not supported everywhere; the default is already "don't await".
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await _tts.setSharedInstance(true);
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          ],
        );
      } catch (e) {
        debugPrint('[Tts] iOS audio session setup failed: $e');
      }
    }

    _tts.setProgressHandler((text, start, end, word) {
      onProgress?.call(start, end);
    });
    _tts.setCompletionHandler(() => onComplete?.call());
    _tts.setErrorHandler((msg) => onError?.call(msg.toString()));

    try {
      await _tts.setVolume(1.0);
    } catch (_) {
      // Volume control is optional on some platforms.
    }

    // Start at the reading speed from the child's Audio Settings (normal for
    // adults). A screen that lets the user pick a speed overrides this via
    // configure().
    try {
      await _tts.setSpeechRate(AccessibilityProvider.instance.active.ttsRate);
    } catch (_) {}

    _initialised = true;
  }

  /// Applies the child's voice and speed choices. Safe to call between
  /// utterances; changes take effect on the next speak().
  Future<void> configure({
    required TtsGender gender,
    required double rate,
  }) async {
    await init();
    await _resolveVoices();

    final voice = _voices[gender];
    try {
      if (voice != null) {
        await _tts.setVoice(voice);
        await _tts.setPitch(gender == TtsGender.female ? 1.05 : 0.95);
      } else {
        // No gendered voice to pick from — separate the two by pitch so the
        // choice still does something audible.
        await _tts.setPitch(gender == TtsGender.female ? 1.3 : 0.75);
      }
    } catch (e) {
      debugPrint('[Tts] could not apply voice: $e');
    }

    try {
      await _tts.setSpeechRate(rate);
    } catch (e) {
      debugPrint('[Tts] could not apply rate: $e');
    }
  }

  /// Picks one English voice per gender, once per app run.
  Future<void> _resolveVoices() async {
    if (_voicesResolved) return;
    _voicesResolved = true;

    List<dynamic> raw;
    try {
      raw = (await _tts.getVoices) as List<dynamic>? ?? const [];
    } catch (e) {
      debugPrint('[Tts] getVoices failed: $e');
      return;
    }

    for (final entry in raw) {
      if (entry is! Map) continue;
      final name = entry['name']?.toString() ?? '';
      final locale = entry['locale']?.toString() ?? '';
      if (name.isEmpty) continue;
      if (locale.isNotEmpty && !locale.toLowerCase().startsWith('en')) continue;

      final gender = _genderOf(name, entry['gender']?.toString());
      if (gender == null || _voices[gender] != null) continue;

      // A network voice can stall or fail offline, so prefer local ones:
      // only take a network voice if nothing local turned up first.
      if (entry['network_required']?.toString() == '1') continue;

      _voices[gender] = {'name': name, 'locale': locale};
    }

    debugPrint('[Tts] female voice: ${_voices[TtsGender.female]?['name']}, '
        'male voice: ${_voices[TtsGender.male]?['name']}');
  }

  /// Known voice names per platform, plus the "#female_" markers Android
  /// puts in Google TTS voice names.
  static const _femaleNames = [
    'female', 'zira', 'hazel', 'susan', 'eva', 'catherine', 'linda',
    'heera', 'samantha', 'karen', 'moira', 'tessa', 'fiona', 'victoria',
    'allison', 'ava', 'serena', 'kate', 'nicky', 'siri_female',
  ];
  static const _maleNames = [
    'male', 'david', 'mark', 'george', 'james', 'ryan', 'richard',
    'alex', 'fred', 'daniel', 'aaron', 'tom', 'oliver', 'arthur',
    'ravi', 'siri_male',
  ];

  static TtsGender? _genderOf(String name, String? reported) {
    final declared = reported?.toLowerCase();
    if (declared == 'female') return TtsGender.female;
    if (declared == 'male') return TtsGender.male;

    final lower = name.toLowerCase();
    // "male" is a substring of "female", so females are checked first.
    if (_femaleNames.any(lower.contains)) return TtsGender.female;
    if (_maleNames.any(lower.contains)) return TtsGender.male;
    return null;
  }

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    await init();
    try {
      await _tts.speak(text);
    } catch (e) {
      debugPrint('[Tts] speak failed: $e');
      onError?.call('$e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {
      // Nothing was playing.
    }
  }
}
