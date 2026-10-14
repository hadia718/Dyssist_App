import 'package:flutter/material.dart';

import 'supabase_client.dart';

/// Persistent child-specific display/audio preferences.
/// Stored inside children.settings JSONB so we do not need another table.
class ChildPreferences {
  final double backgroundMusic; // 0..100
  final double soundEffects; // 0..100
  final double readingSpeed; // 0..100
  final String fontFamily;
  final double textScale; // Material text scale multiplier
  final String colorTheme; // light | dark | pastel | highContrast

  const ChildPreferences({
    this.backgroundMusic = 50,
    this.soundEffects = 75,
    this.readingSpeed = 50,
    this.fontFamily = 'OpenDyslexic',
    this.textScale = 1.0,
    this.colorTheme = 'light',
  });

  factory ChildPreferences.fromJson(Map<String, dynamic>? json) {
    final data = json ?? const <String, dynamic>{};
    final audio = Map<String, dynamic>.from(
      (data['audio'] as Map?) ?? const <String, dynamic>{},
    );
    final display = Map<String, dynamic>.from(
      (data['display'] as Map?) ?? const <String, dynamic>{},
    );

    double number(dynamic value, double fallback) {
      if (value is num) return value.toDouble();
      return double.tryParse(value?.toString() ?? '') ?? fallback;
    }

    return ChildPreferences(
      backgroundMusic: number(audio['background_music'], 50).clamp(0, 100).toDouble(),
      soundEffects: number(audio['sound_effects'], 75).clamp(0, 100).toDouble(),
      readingSpeed: number(audio['reading_speed'], 50).clamp(0, 100).toDouble(),
      fontFamily: (display['font_family']?.toString().trim().isNotEmpty ?? false)
          ? display['font_family'].toString()
          : 'OpenDyslexic',
      textScale: number(display['text_scale'], 1.0).clamp(0.85, 1.35).toDouble(),
      colorTheme: display['color_theme']?.toString() ?? 'light',
    );
  }

  Map<String, dynamic> toJson() => {
        'audio': {
          'background_music': backgroundMusic,
          'sound_effects': soundEffects,
          'reading_speed': readingSpeed,
        },
        'display': {
          'font_family': fontFamily,
          'text_scale': textScale,
          'color_theme': colorTheme,
        },
      };

  double get effectsVolume => soundEffects / 100.0;
  double get musicVolume => backgroundMusic / 100.0;

  /// Maps the child-friendly 0..100 slider onto flutter_tts speech rates.
  double get ttsRate {
    if (readingSpeed < 33) return 0.30;
    if (readingSpeed < 66) return 0.50;
    return 0.75;
  }

  ChildPreferences copyWith({
    double? backgroundMusic,
    double? soundEffects,
    double? readingSpeed,
    String? fontFamily,
    double? textScale,
    String? colorTheme,
  }) {
    return ChildPreferences(
      backgroundMusic: backgroundMusic ?? this.backgroundMusic,
      soundEffects: soundEffects ?? this.soundEffects,
      readingSpeed: readingSpeed ?? this.readingSpeed,
      fontFamily: fontFamily ?? this.fontFamily,
      textScale: textScale ?? this.textScale,
      colorTheme: colorTheme ?? this.colorTheme,
    );
  }
}

class ChildPreferencesService {
  ChildPreferencesService._();

  static final Map<String, ChildPreferences> _cache = {};

  static Future<ChildPreferences> load(String childId,
      {bool forceRefresh = false}) async {
    if (!forceRefresh && _cache.containsKey(childId)) {
      return _cache[childId]!;
    }
    if (childId.isEmpty) return const ChildPreferences();

    try {
      final row = await supabase
          .from('children')
          .select('settings')
          .eq('id', childId)
          .maybeSingle();
      final raw = row?['settings'];
      final prefs = ChildPreferences.fromJson(
        raw is Map ? Map<String, dynamic>.from(raw) : null,
      );
      _cache[childId] = prefs;
      return prefs;
    } catch (e) {
      debugPrint('[ChildPreferences] load failed: $e');
      return _cache[childId] ?? const ChildPreferences();
    }
  }

  static Future<void> _save(String childId, ChildPreferences prefs) async {
    if (childId.isEmpty) return;
    await supabase
        .from('children')
        .update({'settings': prefs.toJson()}).eq('id', childId);
    _cache[childId] = prefs;
  }

  static Future<ChildPreferences> saveAudio({
    required String childId,
    required double backgroundMusic,
    required double soundEffects,
    required double readingSpeed,
  }) async {
    final current = await load(childId);
    final updated = current.copyWith(
      backgroundMusic: backgroundMusic.clamp(0, 100).toDouble(),
      soundEffects: soundEffects.clamp(0, 100).toDouble(),
      readingSpeed: readingSpeed.clamp(0, 100).toDouble(),
    );
    await _save(childId, updated);
    return updated;
  }

  static Future<ChildPreferences> saveDisplay({
    required String childId,
    required String fontFamily,
    required double textScale,
    required String colorTheme,
  }) async {
    final current = await load(childId);
    final updated = current.copyWith(
      fontFamily: fontFamily,
      textScale: textScale.clamp(0.85, 1.35).toDouble(),
      colorTheme: colorTheme,
    );
    await _save(childId, updated);
    return updated;
  }

  static void clearCache([String? childId]) {
    if (childId == null) {
      _cache.clear();
    } else {
      _cache.remove(childId);
    }
  }
}
