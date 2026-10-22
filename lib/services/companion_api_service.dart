// lib/services/companion_api_service.dart
//
// Talks to the `companion-chat` Supabase Edge Function. Kept as a thin
// wrapper — same pattern as the other *_api_service.dart files in this
// project — so CompanionController doesn't need to know anything about
// Supabase directly.

import 'package:flutter/foundation.dart';
import 'supabase_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CompanionApiException implements Exception {
  final String message;
  CompanionApiException(this.message);
  @override
  String toString() => message;
}

class CompanionApiService {
  /// Sends the child's message plus current on-screen context to the
  /// Edge Function and returns the companion's reply text.
  ///
  /// Throws [CompanionApiException] on any failure — the caller decides
  /// what to show the child (we never want a raw stack trace on screen).
  Future<String> sendMessage({
    required String childId,
    required String message,
    Map<String, dynamic>? context,
    // Recent chat turns kept in memory by CompanionController, so the bot
    // can follow along ("where?" -> where is the game we just discussed).
    // Each item: {'role': 'child' | 'companion', 'text': '...'}
    List<Map<String, String>>? history,
  }) async {
    try {
      final response = await supabase.functions.invoke(
        'companion-chat',
        body: {
          'childId': childId,
          'message': message,
          'context': context,
          if (history != null) 'history': history,
        },
      );

      final data = response.data;
      if (data is Map && data['reply'] is String) {
        return data['reply'] as String;
      }

      if (data is Map && data['error'] != null) {
        throw CompanionApiException(data['error'].toString());
      }

      throw CompanionApiException('Unexpected response from companion.');
    } catch (e) {
      debugPrint('[CompanionApiService] sendMessage failed: $e');
      if (e is CompanionApiException) rethrow;
      throw CompanionApiException(
        "I couldn't hear that properly — can you try again?",
      );
    }
  }
}

final companionApiService = CompanionApiService();