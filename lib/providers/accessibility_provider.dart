// lib/providers/accessibility_provider.dart
//
// Display and audio preferences, kept separately for the two kinds of user
// that share a device:
//
//  * The CHILD's preferences live in `children.settings` and apply while the
//    child dashboard (and everything opened from it) is on screen.
//  * The ADULT's preferences (parent, teacher, admin) live in
//    `profiles.settings` and apply everywhere else.
//
// Which set is active is decided by [mode]: the child dashboard calls
// [enterChildMode], the parent dashboard / profile picker call
// [enterAdultMode]. Saving one set never touches the other, so a child
// picking High Contrast doesn't change the parent's dashboard.
//
// Text size is applied app-wide from main.dart (a MediaQuery text scaler).
// The colour theme picks the app's ThemeData, so it only changes screens
// that use Theme colours; screens with fixed colours keep them.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_client.dart';

enum AppColorTheme { light, dark, pastel, highContrast }

enum AccessibilityMode { adult, child }

class AccessibilityPrefs {
  /// Multiplier applied to every piece of text (1.0 = as designed).
  final double textScale;
  final AppColorTheme theme;
  final String fontFamily;

  /// 0..1. Only meaningful for the child; adults keep the defaults.
  final double musicVolume;
  final double sfxVolume;

  /// 0..1 where 0.5 is normal speaking speed. Audio Settings saves one of
  /// three steps: 0 (slow), 0.5 (normal), 1 (fast).
  final double readingSpeed;

  /// Read-aloud voice: 'female' or 'male'.
  final String voiceGender;

  const AccessibilityPrefs({
    this.textScale = 1.0,
    this.theme = AppColorTheme.light,
    this.fontFamily = 'Nunito',
    this.musicVolume = 0.5,
    this.sfxVolume = 0.75,
    this.readingSpeed = 0.5,
    this.voiceGender = 'female',
  });

  static const double minTextScale = 0.9;
  // Kept modest so fixed-size layouts stay clean instead of overflowing.
  static const double maxTextScale = 1.15;

  static const childDefaults = AccessibilityPrefs(fontFamily: 'OpenDyslexic');
  static const adultDefaults = AccessibilityPrefs(fontFamily: 'Nunito');

  AccessibilityPrefs copyWith({
    double? textScale,
    AppColorTheme? theme,
    String? fontFamily,
    double? musicVolume,
    double? sfxVolume,
    double? readingSpeed,
    String? voiceGender,
  }) =>
      AccessibilityPrefs(
        textScale: textScale ?? this.textScale,
        theme: theme ?? this.theme,
        fontFamily: fontFamily ?? this.fontFamily,
        musicVolume: musicVolume ?? this.musicVolume,
        sfxVolume: sfxVolume ?? this.sfxVolume,
        readingSpeed: readingSpeed ?? this.readingSpeed,
        voiceGender: voiceGender ?? this.voiceGender,
      );

  /// Reads the keys out of a `settings` jsonb value, falling back to
  /// [defaults] for anything missing or malformed.
  factory AccessibilityPrefs.fromJson(
      Map<String, dynamic>? json, AccessibilityPrefs defaults) {
    if (json == null) return defaults;
    double num01(String key, double fallback) {
      final v = json[key];
      return v is num ? v.toDouble().clamp(0.0, 1.0) : fallback;
    }

    final scale = json['text_scale'];
    final theme = AppColorTheme.values.firstWhere(
      (t) => t.name == json['color_theme'],
      orElse: () => defaults.theme,
    );
    final font = json['font_family'];
    return AccessibilityPrefs(
      textScale: scale is num
          ? scale.toDouble().clamp(minTextScale, maxTextScale)
          : defaults.textScale,
      theme: theme,
      fontFamily: font is String && font.isNotEmpty ? font : defaults.fontFamily,
      musicVolume: num01('music_volume', defaults.musicVolume),
      sfxVolume: num01('sfx_volume', defaults.sfxVolume),
      readingSpeed: num01('reading_speed', defaults.readingSpeed),
      voiceGender: json['voice_gender'] == 'male' ? 'male' : defaults.voiceGender,
    );
  }

  Map<String, dynamic> displayJson() => {
        'text_scale': textScale,
        'color_theme': theme.name,
        'font_family': fontFamily,
      };

  Map<String, dynamic> audioJson() => {
        'music_volume': musicVolume,
        'sfx_volume': sfxVolume,
        'reading_speed': readingSpeed,
        'voice_gender': voiceGender,
      };

  /// The three speeds, as in the Text to Speech tool.
  String get speedStep =>
      readingSpeed < 0.33 ? 'slow' : (readingSpeed > 0.66 ? 'fast' : 'normal');

  /// flutter_tts speech rate — the same three rates as the Text to Speech
  /// tool (TtsRate: 0.2 / 0.5 / 0.9).
  double get ttsRate => switch (speedStep) {
        'slow' => 0.2,
        'fast' => 0.9,
        _ => 0.5,
      };

  /// Playback speed for recorded audio (words, sounds, questions), which
  /// can't change voice but can follow the chosen speed.
  double get playbackRate => switch (speedStep) {
        'slow' => 0.75,
        'fast' => 1.25,
        _ => 1.0,
      };
}

class AccessibilityProvider extends ChangeNotifier {
  AccessibilityProvider._() {
    _authSub = supabase.auth.onAuthStateChange.listen((data) {
      switch (data.event) {
        case AuthChangeEvent.initialSession:
        case AuthChangeEvent.signedIn:
          final id = data.session?.user.id;
          if (id != null && id != _adultId) loadAdult(id);
          break;
        case AuthChangeEvent.signedOut:
          _adultId = null;
          _childId = null;
          _adult = AccessibilityPrefs.adultDefaults;
          _child = AccessibilityPrefs.childDefaults;
          _mode = AccessibilityMode.adult;
          notifyListeners();
          break;
        default:
          break;
      }
    });
  }

  /// Shared instance, so services without a BuildContext (TTS, audio
  /// players) can read the child's audio preferences.
  static final AccessibilityProvider instance = AccessibilityProvider._();

  late final StreamSubscription<AuthState> _authSub;

  AccessibilityMode _mode = AccessibilityMode.adult;
  AccessibilityPrefs _adult = AccessibilityPrefs.adultDefaults;
  AccessibilityPrefs _child = AccessibilityPrefs.childDefaults;
  String? _adultId;
  String? _childId;

  AccessibilityMode get mode => _mode;
  AccessibilityPrefs get adultPrefs => _adult;
  AccessibilityPrefs get childPrefs => _child;

  /// Whichever set applies to what is on screen right now.
  AccessibilityPrefs get active =>
      _mode == AccessibilityMode.child ? _child : _adult;

  // ── Mode switching ──────────────────────────────────────────

  /// Called when the child dashboard opens. Loads that child's saved
  /// preferences if they aren't already in memory.
  Future<void> enterChildMode(String childId) async {
    final changedMode = _mode != AccessibilityMode.child;
    _mode = AccessibilityMode.child;
    if (childId.isNotEmpty && childId != _childId) {
      _childId = childId;
      _child = AccessibilityPrefs.childDefaults;
      notifyListeners();
      await _loadChild(childId);
    } else if (changedMode) {
      notifyListeners();
    }
  }

  /// Called when an adult screen (parent dashboard, profile picker) opens.
  void enterAdultMode() {
    if (_mode == AccessibilityMode.adult) return;
    _mode = AccessibilityMode.adult;
    notifyListeners();
  }

  // ── Loading ─────────────────────────────────────────────────

  Future<void> loadAdult(String userId) async {
    _adultId = userId;
    try {
      final row = await supabase
          .from('profiles')
          .select('settings')
          .eq('id', userId)
          .maybeSingle();
      if (_adultId != userId) return; // account switched mid-request
      _adult = AccessibilityPrefs.fromJson(
          _asMap(row?['settings']), AccessibilityPrefs.adultDefaults);
      notifyListeners();
    } catch (e) {
      debugPrint('[Accessibility] could not load profile settings: $e');
    }
  }

  Future<void> _loadChild(String childId) async {
    try {
      final row = await supabase
          .from('children')
          .select('settings')
          .eq('id', childId)
          .maybeSingle();
      if (_childId != childId) return;
      _child = AccessibilityPrefs.fromJson(
          _asMap(row?['settings']), AccessibilityPrefs.childDefaults);
      notifyListeners();
    } catch (e) {
      debugPrint('[Accessibility] could not load child settings: $e');
    }
  }

  // ── Saving ──────────────────────────────────────────────────

  /// Applies [prefs] to the child immediately and writes the display keys
  /// to `children.settings`. Returns false if the save failed (the change
  /// still applies for this session).
  Future<bool> saveChildDisplay(AccessibilityPrefs prefs) {
    _child = _child.copyWith(
      textScale: prefs.textScale,
      theme: prefs.theme,
      fontFamily: prefs.fontFamily,
    );
    notifyListeners();
    return _merge('children', _childId, _child.displayJson());
  }

  Future<bool> saveChildAudio(AccessibilityPrefs prefs) {
    _child = _child.copyWith(
      musicVolume: prefs.musicVolume,
      sfxVolume: prefs.sfxVolume,
      readingSpeed: prefs.readingSpeed,
      voiceGender: prefs.voiceGender,
    );
    notifyListeners();
    return _merge('children', _childId, _child.audioJson());
  }

  Future<bool> saveAdultDisplay(AccessibilityPrefs prefs) {
    _adult = _adult.copyWith(
      textScale: prefs.textScale,
      theme: prefs.theme,
      fontFamily: prefs.fontFamily,
    );
    notifyListeners();
    return _merge(
        'profiles', _adultId ?? supabase.auth.currentUser?.id, _adult.displayJson());
  }

  /// Merges [values] into the row's existing `settings` so keys written by
  /// other features are kept.
  Future<bool> _merge(
      String table, String? id, Map<String, dynamic> values) async {
    if (id == null || id.isEmpty) return false;
    try {
      final row = await supabase
          .from(table)
          .select('settings')
          .eq('id', id)
          .maybeSingle();
      final merged = {...?_asMap(row?['settings']), ...values};
      await supabase.from(table).update({'settings': merged}).eq('id', id);
      return true;
    } catch (e) {
      debugPrint('[Accessibility] could not save $table.settings: $e');
      return false;
    }
  }

  static Map<String, dynamic>? _asMap(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : null;

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }
}
