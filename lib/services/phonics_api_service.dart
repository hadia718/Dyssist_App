import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

class PhonicsApiService {
  // Use the same base URL approach as RAN
  static const String baseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );

  static const Duration _timeout = Duration(seconds: 90);

  /// Wakes the transcription server up ahead of time.
  ///
  /// The backend is hosted on a plan that spins down when idle, so the very
  /// first transcription of a session otherwise pays the whole cold-start
  /// cost — which is why the first word of a game takes far longer to come
  /// back than the rest. Games call this (fire-and-forget) as soon as their
  /// screen opens, so the server is already awake by the time the child
  /// finishes reading the first word. Failures are ignored on purpose: this
  /// is only an optimisation, never a blocker.
  static Future<void> warmUp() async {
    try {
      await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      // Ignored — the real request will surface any genuine problem.
    }
  }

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
      // The timeout has to cover reading the body as well as sending, not
      // just send(). A server that is still cold-starting can accept the
      // connection and then stall before writing a response — with a timeout
      // on send() alone, Response.fromStream then waits forever, the game is
      // stuck on its "analyzing" spinner, and the mic stays disabled because
      // that spinner blocks it. That is the hang seen on the first recording
      // after opening a game.
      final response = await () async {
        final streamed = await request.send();
        return http.Response.fromStream(streamed);
      }()
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        // Backend returns {"text": "the spoken word"}.
        return json['text'] as String? ?? '';
      }

      throw Exception('Server returned ${response.statusCode}: ${response.body}');
    } on TimeoutException {
      throw Exception(
          'The speech server did not answer within ${_timeout.inSeconds}s. '
              'It may still be starting up — try that word again.');
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }
}
