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
/// 0.5 is the normal speaking rate on every platform). Slow and fast are
/// spread wide (about 0.4x and 1.8x normal) so the three choices are
/// clearly different to hear.
class TtsRate {
  static const double slow = 0.2;
  static const double normal = 0.5;
  static const double fast = 0.9;
}

class TtsService {
  final FlutterTts _tts = FlutterTts();

  /// True (the default) when speech follows the child's Audio Settings voice
  /// and speed. The toolbox tools pass false: they keep their own choices.
  final bool useChildSettings;

  TtsService({this.useChildSettings = true});

  TtsGender get _savedGender =>
      AccessibilityProvider.instance.active.voiceGender == 'male' ? TtsGender.male : TtsGender.female;

  double get _savedRate =>
      useChildSettings ? AccessibilityProvider.instance.active.ttsRate : TtsRate.normal;

  /// Defaults loaded from the active child's saved audio preferences.
  static double preferredRate = TtsRate.normal;
  static double preferredVolume = 1.0;

  static void applyChildPreferences({
    required double rate,
    required double volume,
  }) {
    preferredRate = rate.clamp(0.2, 1.0).toDouble();
    preferredVolume = volume.clamp(0.0, 1.0).toDouble();
  }

  bool _initialised = false;

  /// Rate chosen through configure() (the Text to Speech speed buttons).
  /// When set, speak() uses it instead of [preferredRate], so the chosen
  /// speed isn't reset right before speaking.
  double? _configuredRate;

  /// Which language the engine is currently set to speak in. Starts as
  /// English because init() sets that as the default.
  String _currentLanguage = 'en-US';

  /// Matches Arabic-script text (Urdu, and Arabic itself): the main Arabic
  /// block, Arabic Supplement/Extended-A, and the Arabic presentation-form
  /// blocks that Urdu ligatures often land in.
  static final RegExp _arabicScript = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  );

  /// True if [text] contains enough Arabic-script characters to be spoken
  /// as Urdu rather than English.
  static bool _looksLikeUrdu(String text) => _arabicScript.hasMatch(text);

  /// Voices for each gender, resolved once on the first configure() call.
  /// A null entry means "the engine has no voice we could identify as that
  /// gender" — pitch is used to tell them apart in that case.
  final Map<TtsGender, Map<String, String>?> _voices = {};
  bool _voicesResolved = false;

  /// Fired with character offsets into the *spoken* string as each word
  /// starts. Not emitted on every platform — see the note at the top.
  void Function(int start, int end)? onProgress;

  /// Fired the moment the engine actually starts speaking an utterance —
  /// used by the companion character to start its talking animation in
  /// sync with the real audio, not with when the text merely arrived.
  VoidCallback? onStart;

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

    try {
      final langs = await _tts.getLanguages;
      debugPrint('[Tts] engine languages: $langs');
    } catch (e) {
      debugPrint('[Tts] getLanguages failed: $e');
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
    _tts.setStartHandler(() => onStart?.call());
    _tts.setCompletionHandler(() => onComplete?.call());
    _tts.setErrorHandler((msg) => onError?.call(msg.toString()));

    try {
      await _tts.setVolume(preferredVolume);
    } catch (_) {
      // Volume control is optional on some platforms.
    }

    // Start at the reading speed from the child's Audio Settings (normal for
    // adults). A screen that lets the user pick a speed overrides this via
    // configure().
    try {
      await _tts.setSpeechRate(_savedRate);
    } catch (_) {}

    _initialised = true;

    // And the voice saved there too.
    if (useChildSettings) await _applyVoice(_savedGender);
  }

  /// Applies the child's voice and speed choices. Safe to call between
  /// utterances; changes take effect on the next speak().
  Future<void> configure({
    required TtsGender gender,
    required double rate,
  }) async {
    await init();
    await _applyVoice(gender);

    _configuredRate = rate;
    try {
      await _tts.setVolume(preferredVolume);
      await _tts.setSpeechRate(rate);
    } catch (e) {
      debugPrint('[Tts] could not apply rate: $e');
    }
  }

  Future<void> _applyVoice(TtsGender gender) async {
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

  // ── Companion ("Lexi") voice ─────────────────────────────
  // Phones don't ship a real child voice, so Lexi uses a FEMALE voice, which
  // sounds friendlier to children than a male one.
  //
  // Tune these numbers to taste (pitch: 1.0 = normal, max 2.0):
  static const double _companionPitch = 1.2;          // when a female voice was found
  static const double _companionPitchNoFemale = 1.65; // no female voice on this phone:
  // raise a male voice until it sounds female
  static const double _companionRate = 0.45;          // 0.5 = normal; a bit slower is clearer

  // OPTIONAL: to force one exact voice, run the app, look in the debug console
  // for the "[Tts] voices:" lines, and paste a female voice's name here,
  // e.g. 'en-us-x-tpf-local'. Leave as null to pick automatically.
  static const String? _companionVoiceNameOverride = null;

  bool _companionVoiceOn = false;
  bool _companionVoicesResolved = false;
  final Map<String, Map<String, String>?> _companionVoices = {}; // 'en' / 'ur'

  /// Switches THIS instance to Lexi's friendly voice. Safe to call once at start-up.
  Future<void> useCompanionVoice() async {
    await init();
    _companionVoiceOn = true;
    await _resolveCompanionVoices();
    await _applyCompanionVoice();
  }

  /// Looks through the phone's voices once and remembers the best female
  /// English voice and the best female Urdu voice (if any exist).
  Future<void> _resolveCompanionVoices() async {
    if (_companionVoicesResolved) return;
    _companionVoicesResolved = true;

    List<dynamic> raw;
    try {
      raw = (await _tts.getVoices) as List<dynamic>? ?? const [];
    } catch (e) {
      debugPrint('[Tts] getVoices failed: $e');
      return;
    }

    for (final lang in const ['en', 'ur']) {
      _companionVoices[lang] = _pickFemaleVoice(raw, lang);
    }

    // Handy when a phone picks the wrong voice: copy a name from here into
    // _companionVoiceNameOverride above.
    for (final lang in const ['en', 'ur']) {
      final names = raw
          .whereType<Map>()
          .where((v) =>
          (v['locale']?.toString().toLowerCase() ?? '').startsWith(lang))
          .map((v) => v['name'])
          .toList();
      debugPrint('[Tts] voices ($lang): $names');
      debugPrint('[Tts] companion $lang voice chosen: '
          '${_companionVoices[lang]?['name'] ?? "none (using pitch instead)"}');
    }
  }

  /// Google's own voice names don't say "female", but these codes are the
  /// female ones (e.g. en-us-x-tpf-local). Samsung uses "smtf00" for female.
  static final RegExp _knownFemaleCodes =
  RegExp(r'-x-(sfg|tpf|tpc|iob|iof|iog)\b|smtf\d', caseSensitive: false);

  Map<String, String>? _pickFemaleVoice(List<dynamic> raw, String langPrefix) {
    Map<String, String>? best;
    var bestScore = -1;

    for (final entry in raw) {
      if (entry is! Map) continue;
      final name = entry['name']?.toString() ?? '';
      final locale = entry['locale']?.toString() ?? '';
      if (name.isEmpty) continue;
      if (!locale.toLowerCase().startsWith(langPrefix)) continue;

      // An exact name chosen by the developer always wins.
      if (_companionVoiceNameOverride != null &&
          name == _companionVoiceNameOverride) {
        return {'name': name, 'locale': locale};
      }

      final isFemale =
          _genderOf(name, entry['gender']?.toString()) == TtsGender.female ||
              _knownFemaleCodes.hasMatch(name);
      if (!isFemale) continue;

      var score = 0;
      // Offline voices don't stall without internet, so prefer them.
      if (entry['network_required']?.toString() != '1') score += 10;
      final l = locale.toLowerCase();
      if (l == 'en-us' || l == 'ur-pk') score += 3;

      if (score > bestScore) {
        bestScore = score;
        best = {'name': name, 'locale': locale};
      }
    }
    return best;
  }

  /// Re-applies Lexi's voice. Called before every utterance because the
  /// native engine is shared (the Text to Speech tool can change the
  /// pitch/voice) and because switching language resets the voice on Android.
  Future<void> _applyCompanionVoice() async {
    if (!_companionVoiceOn) return;
    // A child who picked the male voice hears it from Lexi too.
    if (useChildSettings && _savedGender == TtsGender.male) {
      await _applyVoice(TtsGender.male);
      return;
    }
    await _resolveCompanionVoices();

    final lang = _currentLanguage.toLowerCase().startsWith('ur') ? 'ur' : 'en';
    final voice = _companionVoices[lang];
    try {
      if (voice != null) {
        await _tts.setVoice(voice);
        await _tts.setPitch(_companionPitch);
      } else {
        // No female voice available: raise the pitch so it still sounds
        // friendlier and lighter than a man's voice.
        await _tts.setPitch(_companionPitchNoFemale);
      }
      await _tts.setSpeechRate(_companionRate);
    } catch (e) {
      debugPrint('[Tts] could not apply companion voice: $e');
    }
  }

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    await init();
    final languageOk = await _setLanguageFor(text);
    if (!languageOk) {
      // The phone has no voice for this language. Handing Urdu script to an
      // English-only engine produces SILENCE (no error), so say so in the log
      // and release the talking animation instead of leaving Lexi "talking".
      debugPrint('[Tts] cannot speak: no voice installed for this text');
      onError?.call('no voice for language');
      return;
    }
    if (_companionVoiceOn) {
      await _applyCompanionVoice();
    } else if (useChildSettings && _configuredRate == null) {
      // Re-applied each time: a language switch resets the voice on Android,
      // and the child may have changed it since the last sentence.
      await _applyVoice(_savedGender);
    }
    try {
      await _tts.setVolume(preferredVolume);
      await _tts.setSpeechRate(_configuredRate ?? _savedRate);
      await _tts.speak(text);
    } catch (e) {
      debugPrint('[Tts] speak failed: $e');
      onError?.call('$e');
    }
  }

  /// Locale codes to try, best first. Google's Urdu voice is ur-PK; ur-IN is
  /// often NOT installed, which is why only trying ur-IN used to fail.
  static const _urduLocales = ['ur-PK', 'ur-IN', 'ur'];
  static const _englishLocales = ['en-US', 'en-GB', 'en'];

  /// Switches the engine to the language of [text]. Returns false only when
  /// the text needs a language the phone can't speak.
  Future<bool> _setLanguageFor(String text) async {
    final wantsUrdu = _looksLikeUrdu(text);
    final currentIsUrdu = _currentLanguage.toLowerCase().startsWith('ur');
    if (wantsUrdu == currentIsUrdu) return true; // already right

    for (final locale in (wantsUrdu ? _urduLocales : _englishLocales)) {
      try {
        final result = await _tts.isLanguageAvailable(locale);
        final available = result is bool
            ? result
            : result is int
            ? result >= 0
            : false;
        if (!available) continue;
        await _tts.setLanguage(locale);
        _currentLanguage = locale;
        return true;
      } catch (e) {
        debugPrint('[Tts] setLanguage($locale) failed: $e');
      }
    }
    debugPrint('[Tts] no ${wantsUrdu ? "Urdu" : "English"} voice available');
    return !wantsUrdu; // English: let the engine try anyway
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {
      // Nothing was playing.
    }
  }
}