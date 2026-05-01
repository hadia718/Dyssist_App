import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class PhonicsApiService {
  static const String groqUrl = 'https://api.groq.com/openai/v1/audio/transcriptions';
  static const Duration _timeout = Duration(seconds: 90);

  /// Upload audio from [audioPath] and return the raw transcription.
  static Future<String> transcribeAudio(String audioPath) async {
    final apiKey = dotenv.env['GROQ_API_KEY'];
    if (apiKey == null || apiKey.isEmpty) {
      throw Exception('GROQ_API_KEY not found in .env file');
    }

    final uri = Uri.parse(groqUrl);
    final request = http.MultipartRequest('POST', uri);
    
    // Groq headers
    request.headers['Authorization'] = 'Bearer $apiKey';
    
    // Groq fields
    request.fields['model'] = 'whisper-large-v3';
    request.fields['language'] = 'en';
    request.fields['response_format'] = 'json';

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
        return json['text'] as String? ?? '';
      }

      throw Exception('Groq API returned ${response.statusCode}: ${response.body}');
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }
}

