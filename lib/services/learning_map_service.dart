import 'package:flutter/foundation.dart';

import 'supabase_client.dart';

class LearningMapService {
  LearningMapService._();

  /// Activity codes that the child has successfully completed at least once.
  /// A completed enrichment activity with no pass/fail flag also counts.
  static Future<Set<String>> completedActivityCodes(String childId) async {
    if (childId.isEmpty) return const <String>{};
    try {
      final rows = await supabase
          .from('activity_sessions')
          .select('passed, completed_at, activities!inner(code)')
          .eq('child_id', childId)
          .not('completed_at', 'is', null);

      final result = <String>{};
      for (final raw in List<Map<String, dynamic>>.from(rows)) {
        final passed = raw['passed'];
        // failed sessions do not mark a map station complete; activities that
        // intentionally do not use pass/fail (e.g. Reading Time) still count.
        if (passed == false) continue;
        final activity = raw['activities'];
        if (activity is! Map) continue;
        final code = activity['code']?.toString();
        if (code != null && code.isNotEmpty) result.add(code);
      }
      return result;
    } catch (e) {
      debugPrint('[LearningMap] load failed: $e');
      return const <String>{};
    }
  }
}
