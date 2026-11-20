// lib/services/writing_api_service.dart
//
// HTTP client for the Dyssist Writing Assessment backend.
// POST /analyze-writing  →  WritingResult

import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

// ─── Service ──────────────────────────────────────────────────────────────────

class WritingApiService {
  /// LOCAL DEV  : set to your PC's local IP, e.g. 'http://192.168.1.10:8000'
  /// PRODUCTION : your Render URL, e.g. 'https://dyssist-ran-api.onrender.com'
  static const String baseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );

  static const Duration _timeout = Duration(seconds: 120);

  /// Ping the server to wake Render from sleep.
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

  /// Upload the photo ([imageBytes]) and return the full writing analysis.
  /// Bytes (not a file path) so it works on mobile AND web/desktop browsers.
  ///
  /// Throws [WritingApiException] on network or server error.
  static Future<WritingResult> analyzeWriting({
    required Uint8List imageBytes,
    String filename = 'writing.jpg',
  }) async {
    final uri = Uri.parse('$baseUrl/analyze-writing');
    final request = http.MultipartRequest('POST', uri);

    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: filename),
    );

    try {
      final streamed = await request.send().timeout(_timeout);
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return WritingResult.fromJson(json);
      }

      String message = 'Server returned ${response.statusCode}';
      if (response.statusCode == 422 || response.statusCode == 503) {
        try {
          final body = jsonDecode(response.body) as Map<String, dynamic>;
          final detail = body['detail'];
          if (detail is String && detail.isNotEmpty) {
            message = detail;
          }
        } catch (_) {
          // Keep the generic server error if the response is not JSON.
        }
      }

      throw WritingApiException(
        message,
        statusCode: response.statusCode,
        body: response.body,
      );
    } on WritingApiException {
      rethrow;
    } catch (e) {
      throw WritingApiException('Network error: $e');
    }
  }
}

// ─── Exception ────────────────────────────────────────────────────────────────

class WritingApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? body;

  const WritingApiException(this.message, {this.statusCode, this.body});

  @override
  String toString() => 'WritingApiException: $message';
}

// ─── Feature metadata ─────────────────────────────────────────────────────────

class WritingFeatureMeta {
  final String label;
  final String icon;
  final String description;
  final String highMeans;
  final String lowMeans;
  final double threshold;

  const WritingFeatureMeta({
    required this.label,
    required this.icon,
    required this.description,
    required this.highMeans,
    required this.lowMeans,
    required this.threshold,
  });

  factory WritingFeatureMeta.fromJson(Map<String, dynamic> j) =>
      WritingFeatureMeta(
        label:       j['label']       as String? ?? '',
        icon:        j['icon']        as String? ?? 'info',
        description: j['description'] as String? ?? '',
        highMeans:   j['high_means']  as String? ?? '',
        lowMeans:    j['low_means']   as String? ?? '',
        threshold:   (j['threshold']  as num?)?.toDouble() ?? 0,
      );
}

// ─── Result models ────────────────────────────────────────────────────────────

class WritingResult {
  final String prediction;           // 'dyslexic' | 'normal'
  final double dyslexiaProbability;  // 0.0–1.0
  final String riskLevel;            // 'High Risk' | 'Moderate Risk' | 'Low Risk'
  final String riskColor;            // hex colour string
  final Map<String, double> features;
  final Map<String, bool> featureFlags;
  final Map<String, WritingFeatureMeta> featureMeta;
  final int flaggedCount;
  final String summary;
  final String imageQuality;         // 'good' | 'too_dark' | 'blurry' | 'too_light'

  // Added with model v2 (all optional so older saved results still parse)
  /// How much each shown factor pushed the score (log-odds; + = toward risk).
  final Map<String, double> contributions;
  /// Text the vision model read from the page, and the sentence it thinks was intended.
  final String? transcriptWritten;
  final String? transcriptIntended;
  final String modelVersion;

  const WritingResult({
    required this.prediction,
    required this.dyslexiaProbability,
    required this.riskLevel,
    required this.riskColor,
    required this.features,
    required this.featureFlags,
    required this.featureMeta,
    required this.flaggedCount,
    required this.summary,
    required this.imageQuality,
    this.contributions = const {},
    this.transcriptWritten,
    this.transcriptIntended,
    this.modelVersion = '',
  });

  factory WritingResult.fromJson(Map<String, dynamic> j) {
    final rawFeatures = j['features'] as Map<String, dynamic>? ?? {};
    final rawFlags    = j['feature_flags'] as Map<String, dynamic>? ?? {};
    final rawMeta     = j['feature_meta'] as Map<String, dynamic>? ?? {};
    final rawContrib  = j['feature_contributions'] as Map<String, dynamic>? ?? {};
    final rawTr       = j['transcript'] as Map<String, dynamic>?;

    return WritingResult(
      prediction:          j['prediction']           as String? ?? 'normal',
      dyslexiaProbability: (j['dyslexia_probability'] as num?)?.toDouble() ?? 0.0,
      riskLevel:           j['risk_level']            as String? ?? 'Low Risk',
      riskColor:           j['risk_color']            as String? ?? '#27AE60',
      // Features that could not be measured are omitted/null -> skip them instead of crashing.
      features: {
        for (final e in rawFeatures.entries)
          if (e.value is num) e.key: (e.value as num).toDouble(),
      },
      featureFlags:        rawFlags.map((k, v) => MapEntry(k, v == true)),
      featureMeta:         rawMeta.map(
        (k, v) => MapEntry(k, WritingFeatureMeta.fromJson(v as Map<String, dynamic>)),
      ),
      flaggedCount:        (j['flagged_count'] as num?)?.toInt() ?? 0,
      summary:             j['summary']         as String? ?? '',
      imageQuality:        j['image_quality']   as String? ?? 'good',
      contributions: {
        for (final e in rawContrib.entries)
          if (e.value is num) e.key: (e.value as num).toDouble(),
      },
      transcriptWritten:   rawTr?['written']  as String?,
      transcriptIntended:  rawTr?['intended'] as String?,
      modelVersion:        j['model_version'] as String? ?? '',
    );
  }

  /// Convert to JSON-serialisable map for Supabase storage.
  Map<String, dynamic> toMap() => {
    'prediction':           prediction,
    'dyslexia_probability': dyslexiaProbability,
    'risk_level':           riskLevel,
    'risk_color':           riskColor,
    'features':             features,
    'feature_flags':        featureFlags,
    'flagged_count':        flaggedCount,
    'summary':              summary,
    'image_quality':        imageQuality,
  };
}
