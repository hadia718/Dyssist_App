// lib/services/writing_helper_api_service.dart
//
// HTTP client for the Dyssist Writing Helper backend.
// POST /writing-helper  →  WritingHelperResult
//
// Stateless by design: nothing is saved to Supabase or anywhere else.
// Each call sends either typed text or a handwriting photo, gets back
// corrections + kid-friendly explanations, and that's the end of it.

import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

// ─── Service ──────────────────────────────────────────────────────────────────

class WritingHelperApiService {
  static const String baseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );

  static const Duration _timeout = Duration(seconds: 90);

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

  /// Check writing for spelling/grammar and get corrections + explanations.
  ///
  /// Provide exactly one of [text] or [imageBytes]. When sending an image,
  /// [imageFilename] should carry the original extension (e.g. 'photo.jpg')
  /// so the backend can validate the file type.
  ///
  /// Using raw bytes here (instead of a dart:io File) keeps this working
  /// identically on Flutter Web, where there is no real filesystem to read
  /// a File from.
  ///
  /// [mode] must be 'strict' (spelling/grammar only) or 'flow' (also
  /// improves sentence flow).
  ///
  /// Throws [WritingHelperApiException] on network or server error.
  static Future<WritingHelperResult> check({
    String? text,
    Uint8List? imageBytes,
    String? imageFilename,
    required String mode,
  }) async {
    assert(
    (text != null && text.trim().isNotEmpty) ^ (imageBytes != null),
    'Provide exactly one of text or imageBytes',
    );
    assert(mode == 'strict' || mode == 'flow', "mode must be 'strict' or 'flow'");

    final uri = Uri.parse('$baseUrl/writing-helper');
    final request = http.MultipartRequest('POST', uri);
    request.fields['mode'] = mode;

    if (imageBytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          imageBytes,
          filename: imageFilename ?? 'writing.jpg',
        ),
      );
    } else {
      request.fields['text'] = text!;
    }

    try {
      final streamed = await request.send().timeout(_timeout);
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return WritingHelperResult.fromJson(json);
      }

      String detail = response.body;
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        detail = decoded['detail']?.toString() ?? response.body;
      } catch (_) {
        // Body wasn't JSON — keep the raw text as the detail.
      }

      throw WritingHelperApiException(
        'Server returned ${response.statusCode}: $detail',
        statusCode: response.statusCode,
        body: response.body,
      );
    } on WritingHelperApiException {
      rethrow;
    } catch (e) {
      throw WritingHelperApiException('Network error: $e');
    }
  }
}

// ─── Exception ────────────────────────────────────────────────────────────────

class WritingHelperApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? body;

  const WritingHelperApiException(this.message, {this.statusCode, this.body});

  /// A short, child-safe message suitable for showing directly in the UI.
  String get friendlyMessage {
    if (statusCode == 422) return "Hmm, something's missing there. Try again!";
    if (statusCode == 500) {
      return "I couldn't read that one. Try again in a moment!";
    }
    if (statusCode != null) {
      // We got a response, just not a success one (e.g. 404 — the server
      // doesn't recognize this endpoint, usually a deploy that hasn't
      // landed yet). Distinct from a real connectivity failure below.
      return "The helper isn't available right now (error $statusCode). Try again later!";
    }
    // No statusCode means the request never got a response at all —
    // this is the true "offline / can't reach the server" case.
    return "I couldn't connect right now. Check your internet and try again!";
  }

  @override
  String toString() => 'WritingHelperApiException: $message';
}

// ─── Result models ────────────────────────────────────────────────────────────

class WritingHelperChange {
  final String original;
  final String corrected;
  final String type; // 'spelling' | 'grammar' | 'flow'
  final String explanation;

  const WritingHelperChange({
    required this.original,
    required this.corrected,
    required this.type,
    required this.explanation,
  });

  factory WritingHelperChange.fromJson(Map<String, dynamic> j) => WritingHelperChange(
    original: j['original'] as String? ?? '',
    corrected: j['corrected'] as String? ?? '',
    type: j['type'] as String? ?? 'spelling',
    explanation: j['explanation'] as String? ?? '',
  );
}

class WritingHelperResult {
  final String rawText;
  final String correctedText;
  final List<WritingHelperChange> changes;
  final String mode;
  final String? correctedImageBase64;

  const WritingHelperResult({
    required this.rawText,
    required this.correctedText,
    required this.changes,
    required this.mode,
    this.correctedImageBase64,
  });

  bool get hasChanges => changes.isNotEmpty;

  /// Decoded bytes of the AI-redrawn "corrected handwriting" image, when
  /// the input was a photo or drawing and generation succeeded. Null for
  /// typed-text input, or if image regeneration failed (the correction
  /// itself still succeeds independently of this).
  Uint8List? get correctedImageBytes =>
      correctedImageBase64 != null ? base64Decode(correctedImageBase64!) : null;

  factory WritingHelperResult.fromJson(Map<String, dynamic> j) => WritingHelperResult(
    rawText: j['raw_text'] as String? ?? '',
    correctedText: j['corrected_text'] as String? ?? '',
    changes: (j['changes'] as List<dynamic>? ?? [])
        .map((e) => WritingHelperChange.fromJson(e as Map<String, dynamic>))
        .toList(),
    mode: j['mode'] as String? ?? 'strict',
    correctedImageBase64: j['corrected_image_base64'] as String?,
  );
}