// lib/services/ran_api_service.dart

import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

class RanApiService {
  static const String baseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );

  static const Duration _timeout = Duration(seconds: 90);

  static Future<bool> ping() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// [category] = 'colors' | 'animals' | 'shapes'
  /// [targetItems] = the list of items shown to the student (e.g. ['red','blue',...])
  static Future<RanResult> analyzeRan({
    required String audioPath,
    required String category,           // ← NEW
    required List<String> targetItems,  // ← renamed from targetColors
    required int studentAge,
  }) async {
    final uri = Uri.parse('$baseUrl/analyze-ran');
    final request = http.MultipartRequest('POST', uri);

    request.fields['category']     = category;       // ← NEW
    request.fields['target_items'] = jsonEncode(targetItems); // ← renamed
    request.fields['student_age']  = studentAge.toString();

    if (kIsWeb) {
      final blobResponse = await http.get(Uri.parse(audioPath));
      request.files.add(
        http.MultipartFile.fromBytes('audio', blobResponse.bodyBytes, filename: 'audio.webm'),
      );
    } else {
      request.files.add(
        await http.MultipartFile.fromPath('audio', audioPath),
      );
    }

    try {
      final streamed = await request.send().timeout(_timeout);
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return RanResult.fromJson(json);
      }

      throw RanApiException(
        'Server returned ${response.statusCode}',
        statusCode: response.statusCode,
        body: response.body,
      );
    } on RanApiException {
      rethrow;
    } catch (e) {
      throw RanApiException('Network error: $e');
    }
  }
}

// ─── Models ───────────────────────────────────────────────────────────────────

class RanApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? body;

  RanApiException(this.message, {this.statusCode, this.body});

  @override
  String toString() => 'RanApiException: $message';
}

class RanItemResult {
  final int    position;
  final String expected;
  final String spoken;
  final String rawWord;
  final bool   correct;
  final String errorType;
  final int?   articulationMs;
  final int?   pauseBeforeMs;
  final bool   hesitation;

  const RanItemResult({
    required this.position,
    required this.expected,
    required this.spoken,
    required this.rawWord,
    required this.correct,
    required this.errorType,
    required this.articulationMs,
    required this.pauseBeforeMs,
    required this.hesitation,
  });

  factory RanItemResult.fromJson(Map<String, dynamic> j) => RanItemResult(
    position:       j['position']        as int,
    expected:       j['expected']        as String,
    spoken:         j['spoken']          as String,
    rawWord:        j['raw_word']        as String? ?? '',
    correct:        j['correct']         as bool,
    errorType:      j['error_type']      as String,
    articulationMs: j['articulation_ms'] as int?,
    pauseBeforeMs:  j['pause_before_ms'] as int?,
    hesitation:     j['hesitation']      as bool? ?? false,
  );
}

class RanResult {
  final String       rawTranscription;
  final String       category;          // ← NEW
  final List<String> spokenItems;       // ← renamed from spokenColors
  final List<String> targetItems;       // ← renamed from targetColors
  final double?      namingTimeS;
  final int?         meanPauseMs;
  final int?         meanArticMs;
  final List<RanItemResult> itemResults;
  final int          accuracyCount;
  final int          hesitationCount;
  final Map<String, int> errorTypes;
  final int          studentAge;
  final double       normMeanS;
  final double?      normLowerS;
  final double?      normUpperS;
  final double?      zScore;
  final String       normStatus;
  final String       normColor;
  final int          accuracyPts;
  final int          speedPts;
  final int          hesitPts;
  final int          errorPts;
  final int          ranScore;
  final String       riskLevel;
  final String       riskColor;

  const RanResult({
    required this.rawTranscription,
    required this.category,
    required this.spokenItems,
    required this.targetItems,
    required this.namingTimeS,
    required this.meanPauseMs,
    required this.meanArticMs,
    required this.itemResults,
    required this.accuracyCount,
    required this.hesitationCount,
    required this.errorTypes,
    required this.studentAge,
    required this.normMeanS,
    required this.normLowerS,
    required this.normUpperS,
    required this.zScore,
    required this.normStatus,
    required this.normColor,
    required this.accuracyPts,
    required this.speedPts,
    required this.hesitPts,
    required this.errorPts,
    required this.ranScore,
    required this.riskLevel,
    required this.riskColor,
  });

  factory RanResult.fromJson(Map<String, dynamic> j) {
    return RanResult(
      rawTranscription: j['raw_transcription'] as String? ?? '',
      category:         j['category']          as String? ?? 'colors',
      // Backend sends either spoken_items (new) or spoken_colors (old fallback)
      spokenItems:      List<String>.from(
          j['spoken_items'] ?? j['spoken_colors'] ?? []),
      targetItems:      List<String>.from(
          j['target_items'] ?? j['target_colors'] ?? []),
      namingTimeS:      (j['naming_time_s'] as num?)?.toDouble(),
      meanPauseMs:      (j['mean_pause_ms'] as num?)?.toInt(),
      meanArticMs:      (j['mean_artic_ms'] as num?)?.toInt(),
      itemResults:      (j['item_results']  as List)
          .map((e) => RanItemResult.fromJson(e as Map<String, dynamic>))
          .toList(),
      accuracyCount:    j['accuracy_count']    as int,
      hesitationCount:  j['hesitation_count']  as int,
      errorTypes:       Map<String, int>.from(j['error_types'] as Map),
      studentAge:       (j['student_age'] as num).toInt(),
      normMeanS:        (j['norm_mean_s']        as num).toDouble(),
      normLowerS:       (j['norm_lower_s']       as num?)?.toDouble(),
      normUpperS:       (j['norm_upper_s']       as num?)?.toDouble(),
      zScore:           (j['z_score']            as num?)?.toDouble(),
      normStatus:       j['norm_status']         as String,
      normColor:        j['norm_color']          as String,
      accuracyPts:      (j['accuracy_pts'] as num).toInt(),
      speedPts:         (j['speed_pts'] as num).toInt(),
      hesitPts:         (j['hesit_pts'] as num).toInt(),
      errorPts:         (j['error_pts'] as num).toInt(),
      ranScore:         (j['ran_score'] as num).toInt(),
      riskLevel:        j['risk_level']          as String,
      riskColor:        j['risk_color']          as String,
    );
  }
}