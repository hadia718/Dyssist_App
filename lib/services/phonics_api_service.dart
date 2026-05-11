import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

class PhonicsApiService {
  // Use the same base URL approach as RAN
  static const String baseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );

  static const Duration _timeout = Duration(seconds: 90);

  /// Upload audio from [audioPath] and return the raw transcription.
  static Future<String> transcribeAudio(String audioPath) async {
    // Note: Update this endpoint to match your Python backend's transcription endpoint
    final uri = Uri.parse('$baseUrl/transcribe');
    final request = http.MultipartRequest('POST', uri);

    if (kIsWeb) {
      // On Web, the path is a blob:// URL. We must fetch the bytes.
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
        // Assuming your backend returns {"text": "the spoken word"}
        // Adjust the key below if your backend uses a different one (e.g. "transcription")
        return json['text'] as String? ?? '';
      }

      throw Exception('Server returned ${response.statusCode}: ${response.body}');
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }
}
