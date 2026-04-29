// lib/services/ran_storage_service.dart
//
// Saves a completed RAN result to the `ran_results` Supabase table.
// Also provides a method to fetch past results for a child.

import 'dart:convert';
import 'ran_api_service.dart';
import 'supabase_client.dart';
import 'auth_service.dart';

class RanStorageService {
  /// Save [result] for [childId] to Supabase.
  ///
  /// Flat columns store the key metrics for easy querying/charting.
  /// The full JSON is also stored in `raw_result` so nothing is lost.
  static Future<void> saveResult({
    required String childId,
    required RanResult result,
  }) async {
    final user = authService.currentUser;
    if (user == null) throw Exception('Not logged in');

    await supabase.from('ran_results').insert({
      // Relations
      'child_id':  childId,
      'parent_id': user.id,

      // Core scores (flat — for charting / filtering)
      'ran_score':        result.ranScore,
      'risk_level':       result.riskLevel,
      'risk_color':       result.riskColor,
      'accuracy_count':   result.accuracyCount,
      'naming_time_s':    result.namingTimeS,

      // Timing
      'mean_pause_ms':    result.meanPauseMs,
      'mean_artic_ms':    result.meanArticMs,
      'hesitation_count': result.hesitationCount,

      // Score breakdown
      'accuracy_pts': result.accuracyPts,
      'speed_pts':    result.speedPts,
      'hesit_pts':    result.hesitPts,
      'error_pts':    result.errorPts,

      // Age norm
      'student_age':  result.studentAge,
      'norm_mean_s':  result.normMeanS,
      'norm_lower_s': result.normLowerS,
      'norm_upper_s': result.normUpperS,
      'z_score':      result.zScore,
      'norm_status':  result.normStatus,
      'norm_color':   result.normColor,

      // Full payload — preserves item_results, error_types, spoken_colors, etc.
      'raw_result': {
        'raw_transcription': result.rawTranscription,
        'spoken_colors':     result.spokenColors,
        'target_colors':     result.targetColors,
        'error_types':       result.errorTypes,
        'item_results': result.itemResults.map((item) => {
          'position':        item.position,
          'expected':        item.expected,
          'spoken':          item.spoken,
          'raw_word':        item.rawWord,
          'correct':         item.correct,
          'error_type':      item.errorType,
          'articulation_ms': item.articulationMs,
          'pause_before_ms': item.pauseBeforeMs,
          'hesitation':      item.hesitation,
        }).toList(),
      },
    });
  }

  /// Fetch all past RAN results for [childId], newest first.
  static Future<List<Map<String, dynamic>>> fetchResults({
    required String childId,
  }) async {
    final data = await supabase
        .from('ran_results')
        .select()
        .eq('child_id', childId)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }
}