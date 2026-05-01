// lib/services/ran_api_service.dart
//
// HTTP client for the Dyssist RAN AI integration.
// Calls Groq directly and processes results locally using RanAnalyzer.

import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'ran_analyzer.dart';

class RanApiService {
  static const String groqUrl = 'https://api.groq.com/openai/v1/audio/transcriptions';
  static const Duration _timeout = Duration(seconds: 90);

  /// Ping the server — always returns true now as we use direct API.
  static Future<bool> ping() async {
    return true;
  }

  /// Upload audio from [audioPath] + metadata and return the full analysis result map.
  ///
  /// Throws [RanApiException] on network or API error.
  static Future<RanResult> analyzeRan({
    required String audioPath,
    required List<String> targetColors,
    required int studentAge,
  }) async {
    final apiKey = dotenv.env['GROQ_API_KEY'];
    if (apiKey == null || apiKey.isEmpty) {
      throw RanApiException('GROQ_API_KEY not found in .env file');
    }

    final uri = Uri.parse(groqUrl);
    final request = http.MultipartRequest('POST', uri);
    
    // Groq headers
    request.headers['Authorization'] = 'Bearer $apiKey';
    
    // Groq fields
    request.fields['model'] = 'whisper-large-v3';
    request.fields['language'] = 'en';
    request.fields['response_format'] = 'verbose_json';
    request.fields['timestamp_granularities[]'] = 'word';
    request.fields['prompt'] = 'The speaker says color names one by one: red, blue, green, yellow.';
    
    if (kIsWeb) {
      // On Web, the path is a blob:// URL. We must fetch the bytes.
      final blobResponse = await http.get(Uri.parse(audioPath));
      request.files.add(
        http.MultipartFile.fromBytes('file', blobResponse.bodyBytes, filename: 'audio.webm'),
      );
    } else {
      request.files.add(
        await http.MultipartFile.fromPath('file', audioPath),
      );
    }

    try {
      final streamed = await request.send().timeout(_timeout);
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        
        final rawText = json['text'] as String? ?? '';
        final words = (json['words'] as List?)?.map((e) => e as Map<String, dynamic>).toList() ?? [];

        // Analyze locally
        final analysis = RanAnalyzer.analyze(
          rawText: rawText,
          allWords: words,
          targetColors: targetColors,
          studentAge: studentAge,
        );

        return RanResult.fromJson(analysis);
      }

      throw RanApiException(
        'Groq API returned ${response.statusCode}',
        statusCode: response.statusCode,
        body: response.body,
      );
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
  final List<String> spokenColors;
  final List<String> targetColors;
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
    required this.spokenColors,
    required this.targetColors,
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
      spokenColors:     List<String>.from(j['spoken_colors'] as List),
      targetColors:     List<String>.from(j['target_colors'] as List),
      namingTimeS:      (j['naming_time_s'] as num?)?.toDouble(),
      meanPauseMs:      j['mean_pause_ms']  as int?,
      meanArticMs:      j['mean_artic_ms']  as int?,
      itemResults:      (j['item_results']  as List)
                          .map((e) => RanItemResult.fromJson(e as Map<String, dynamic>))
                          .toList(),
      accuracyCount:    j['accuracy_count']    as int,
      hesitationCount:  j['hesitation_count']  as int,
      errorTypes:       Map<String, int>.from(j['error_types'] as Map),
      studentAge:       j['student_age']        as int,
      normMeanS:        (j['norm_mean_s']        as num).toDouble(),
      normLowerS:       (j['norm_lower_s']       as num?)?.toDouble(),
      normUpperS:       (j['norm_upper_s']       as num?)?.toDouble(),
      zScore:           (j['z_score']            as num?)?.toDouble(),
      normStatus:       j['norm_status']         as String,
      normColor:        j['norm_color']          as String,
      accuracyPts:      j['accuracy_pts']        as int,
      speedPts:         j['speed_pts']           as int,
      hesitPts:         j['hesit_pts']           as int,
      errorPts:         j['error_pts']           as int,
      ranScore:         j['ran_score']           as int,
      riskLevel:        j['risk_level']          as String,
      riskColor:        j['risk_color']          as String,
    );
  }
}
