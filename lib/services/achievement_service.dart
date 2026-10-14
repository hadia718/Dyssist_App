import 'package:flutter/foundation.dart';

import 'supabase_client.dart';

class AchievementDefinition {
  final String code;
  final String name;
  final String emoji;
  final String description;
  final int bonusPoints;

  const AchievementDefinition({
    required this.code,
    required this.name,
    required this.emoji,
    required this.description,
    required this.bonusPoints,
  });
}


class AchievementProgress {
  final AchievementDefinition definition;
  final int current;
  final int target;

  const AchievementProgress({
    required this.definition,
    required this.current,
    required this.target,
  });

  double get fraction => target <= 0 ? 0 : (current / target).clamp(0.0, 1.0);
  String get progressLabel => '${current.clamp(0, target)} / $target';
}

class ChildAchievement {
  final AchievementDefinition definition;
  final DateTime earnedAt;
  final DateTime? claimedAt;

  const ChildAchievement({
    required this.definition,
    required this.earnedAt,
    required this.claimedAt,
  });

  bool get isClaimed => claimedAt != null;
}

/// Real child achievement state backed by `child_achievements`.
///
/// The badge definitions live in code because they are application rules,
/// while only child-specific state (earned/claimed/time) is stored in the DB.
class AchievementService {
  AchievementService._();

  static const List<AchievementDefinition> definitions = [
    AchievementDefinition(
      code: 'first_steps',
      name: 'First Steps',
      emoji: '👣',
      description: 'Completed first activity',
      bonusPoints: 25,
    ),
    AchievementDefinition(
      code: 'reading_star',
      name: 'Reading Star',
      emoji: '⭐',
      description: 'Completed 10 reading sessions',
      bonusPoints: 100,
    ),
    AchievementDefinition(
      code: 'word_wizard',
      name: 'Word Wizard',
      emoji: '🧙',
      description: 'Answered 50 word items correctly',
      bonusPoints: 100,
    ),
    AchievementDefinition(
      code: 'dragon_slayer',
      name: 'Dragon Slayer',
      emoji: '🐲',
      description: 'Passed a Level 3 activity',
      bonusPoints: 150,
    ),
    AchievementDefinition(
      code: 'streak_master',
      name: 'Streak Master',
      emoji: '🔥',
      description: 'Reached a 7-day learning streak',
      bonusPoints: 150,
    ),
    AchievementDefinition(
      code: 'perfect_score',
      name: 'Perfect Score',
      emoji: '💯',
      description: 'Completed an activity with 100% accuracy',
      bonusPoints: 100,
    ),
  ];

  static final Map<String, AchievementDefinition> _byCode = {
    for (final item in definitions) item.code: item,
  };

  static AchievementDefinition? definitionFor(String code) => _byCode[code];

  static int bonusPointsForCodes(Iterable<String> codes) {
    var total = 0;
    for (final code in codes) {
      total += _byCode[code]?.bonusPoints ?? 0;
    }
    return total;
  }

  /// Evaluates achievement rules against real learning history and inserts
  /// only newly-earned rows. Existing earned/claimed state is never reset.
  static Future<void> evaluateAndSync(String childId) async {
    if (childId.isEmpty) return;

    try {
      final existingRows = await supabase
          .from('child_achievements')
          .select('achievement_code')
          .eq('child_id', childId);

      final existing = {
        for (final row in List<Map<String, dynamic>>.from(existingRows))
          row['achievement_code']?.toString() ?? '',
      }..remove('');

      if (existing.length == definitions.length) return;

      final sessionRows = await supabase
          .from('activity_sessions')
          .select(
            'level_number, completed_at, total_rounds, correct_count, '
            'accuracy_percent, passed, activities(code)',
          )
          .eq('child_id', childId)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false);

      final sessions = List<Map<String, dynamic>>.from(sessionRows);
      final earnedNow = <String>{};

      if (sessions.isNotEmpty) {
        earnedNow.add('first_steps');
      }

      final readingSessions = sessions.where((row) {
        final activity = row['activities'];
        if (activity is! Map) return false;
        return activity['code']?.toString() == 'reading_time';
      }).length;
      if (readingSessions >= 10) earnedNow.add('reading_star');

      final passedLevel3 = sessions.any((row) {
        final level = (row['level_number'] as num?)?.toInt() ?? 0;
        final passed = row['passed'] == true;
        return level >= 3 && passed;
      });
      if (passedLevel3) earnedNow.add('dragon_slayer');

      final perfect = sessions.any((row) {
        final accuracy = (row['accuracy_percent'] as num?)?.toDouble();
        if (accuracy != null && accuracy >= 99.999) return true;
        final total = (row['total_rounds'] as num?)?.toInt() ?? 0;
        final correct = (row['correct_count'] as num?)?.toInt() ?? 0;
        return total > 0 && correct == total;
      });
      if (perfect) earnedNow.add('perfect_score');

      final activeDays = <DateTime>{};
      for (final row in sessions) {
        final raw = row['completed_at']?.toString();
        final dt = raw == null ? null : DateTime.tryParse(raw)?.toLocal();
        if (dt != null) {
          activeDays.add(DateTime(dt.year, dt.month, dt.day));
        }
      }
      if (_currentStreak(activeDays) >= 7) earnedNow.add('streak_master');

      if (!existing.contains('word_wizard')) {
        final correctRows = await supabase
            .from('activity_attempts')
            .select('id, activity_sessions!inner(child_id)')
            .eq('activity_sessions.child_id', childId)
            .eq('was_correct', true)
            .not('target_text', 'is', null)
            .limit(50);
        if (List<dynamic>.from(correctRows).length >= 50) {
          earnedNow.add('word_wizard');
        }
      }

      final newCodes = earnedNow.difference(existing);
      if (newCodes.isEmpty) return;

      await supabase.from('child_achievements').insert([
        for (final code in newCodes)
          {
            'child_id': childId,
            'achievement_code': code,
          },
      ]);
    } catch (e) {
      // Achievements should never prevent the child dashboard from loading.
      debugPrint('[AchievementService] evaluateAndSync failed: $e');
    }
  }

  static Future<List<AchievementProgress>> fetchProgress(String childId) async {
    if (childId.isEmpty) return const [];
    try {
      final sessionRows = await supabase
          .from('activity_sessions')
          .select(
            'level_number, completed_at, total_rounds, correct_count, '
            'accuracy_percent, passed, activities(code)',
          )
          .eq('child_id', childId)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false);

      final sessions = List<Map<String, dynamic>>.from(sessionRows);
      final readingSessions = sessions.where((row) {
        final activity = row['activities'];
        return activity is Map && activity['code']?.toString() == 'reading_time';
      }).length;

      final passedLevel3 = sessions.where((row) {
        final level = (row['level_number'] as num?)?.toInt() ?? 0;
        return level >= 3 && row['passed'] == true;
      }).length;

      final perfectSessions = sessions.where((row) {
        final accuracy = (row['accuracy_percent'] as num?)?.toDouble();
        if (accuracy != null && accuracy >= 99.999) return true;
        final total = (row['total_rounds'] as num?)?.toInt() ?? 0;
        final correct = (row['correct_count'] as num?)?.toInt() ?? 0;
        return total > 0 && correct == total;
      }).length;

      final activeDays = <DateTime>{};
      for (final row in sessions) {
        final raw = row['completed_at']?.toString();
        final dt = raw == null ? null : DateTime.tryParse(raw)?.toLocal();
        if (dt != null) activeDays.add(DateTime(dt.year, dt.month, dt.day));
      }

      var correctWordItems = 0;
      try {
        final correctRows = await supabase
            .from('activity_attempts')
            .select('id, activity_sessions!inner(child_id)')
            .eq('activity_sessions.child_id', childId)
            .eq('was_correct', true)
            .not('target_text', 'is', null)
            .limit(50);
        correctWordItems = List<dynamic>.from(correctRows).length;
      } catch (_) {
        correctWordItems = 0;
      }

      int currentFor(String code) {
        switch (code) {
          case 'first_steps': return sessions.isEmpty ? 0 : 1;
          case 'reading_star': return readingSessions;
          case 'word_wizard': return correctWordItems;
          case 'dragon_slayer': return passedLevel3 > 0 ? 1 : 0;
          case 'streak_master': return _currentStreak(activeDays);
          case 'perfect_score': return perfectSessions > 0 ? 1 : 0;
          default: return 0;
        }
      }

      int targetFor(String code) {
        switch (code) {
          case 'reading_star': return 10;
          case 'word_wizard': return 50;
          case 'streak_master': return 7;
          default: return 1;
        }
      }

      return [
        for (final definition in definitions)
          AchievementProgress(
            definition: definition,
            current: currentFor(definition.code),
            target: targetFor(definition.code),
          ),
      ];
    } catch (e) {
      debugPrint('[AchievementService] fetchProgress failed: $e');
      return [
        for (final definition in definitions)
          AchievementProgress(
            definition: definition,
            current: 0,
            target: definition.code == 'reading_star'
                ? 10
                : definition.code == 'word_wizard'
                    ? 50
                    : definition.code == 'streak_master'
                        ? 7
                        : 1,
          ),
      ];
    }
  }

  static Future<List<ChildAchievement>> fetchEarned(String childId) async {
    if (childId.isEmpty) return const [];
    try {
      final rows = await supabase
          .from('child_achievements')
          .select('achievement_code, earned_at, claimed_at')
          .eq('child_id', childId)
          .order('earned_at', ascending: false);

      final result = <ChildAchievement>[];
      for (final row in List<Map<String, dynamic>>.from(rows)) {
        final code = row['achievement_code']?.toString();
        if (code == null) continue;
        final definition = _byCode[code];
        if (definition == null) continue;
        final earnedAt = DateTime.tryParse(row['earned_at']?.toString() ?? '')?.toLocal();
        if (earnedAt == null) continue;
        final claimedRaw = row['claimed_at']?.toString();
        result.add(ChildAchievement(
          definition: definition,
          earnedAt: earnedAt,
          claimedAt: claimedRaw == null
              ? null
              : DateTime.tryParse(claimedRaw)?.toLocal(),
        ));
      }
      return result;
    } catch (e) {
      debugPrint('[AchievementService] fetchEarned failed: $e');
      return const [];
    }
  }

  static Future<void> claim(String childId, String achievementCode) async {
    if (childId.isEmpty || achievementCode.isEmpty) return;
    try {
      await supabase
          .from('child_achievements')
          .update({'claimed_at': DateTime.now().toUtc().toIso8601String()})
          .eq('child_id', childId)
          .eq('achievement_code', achievementCode);
    } catch (e) {
      debugPrint('[AchievementService] claim failed: $e');
      rethrow;
    }
  }

  static int _currentStreak(Set<DateTime> activeDays) {
    if (activeDays.isEmpty) return 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    DateTime cursor;
    if (activeDays.contains(today)) {
      cursor = today;
    } else if (activeDays.contains(yesterday)) {
      cursor = yesterday;
    } else {
      return 0;
    }

    var streak = 0;
    while (activeDays.contains(cursor)) {
      streak += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }
}
