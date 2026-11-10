// lib/services/activity_run_log.dart
//
// An in-memory record of the playthrough(s) in progress, used to build the
// detailed results report at the end of every activity (see
// ActivityResultReport).
//
// Games save sessions and answers through several services (ActivityService
// and a handful of game-specific storage services), and some answers are
// written without being awaited. Rather than reading everything back from the
// database the moment a game ends — and racing those writes — every save path
// also notes the event here, synchronously. The report then has the full
// picture straight away, even when the network is slow or down.
//
// Nothing here is persisted; the database stays the source of truth.

import 'package:flutter/foundation.dart' show visibleForTesting;

class ActivityAttemptRecord {
  final String? skillTag;
  final String target;
  final String answer;
  final bool correct;
  final int responseTimeMs;
  final bool usedHint;
  final DateTime at;

  const ActivityAttemptRecord({
    required this.skillTag,
    required this.target,
    required this.answer,
    required this.correct,
    required this.responseTimeMs,
    required this.usedHint,
    required this.at,
  });
}

class ActivityRun {
  final String sessionId;
  final DateTime startedAt;
  DateTime? completedAt;
  final List<ActivityAttemptRecord> attempts = [];

  ActivityRun(this.sessionId, this.startedAt);
}

class ActivityRunLog {
  ActivityRunLog._();

  static final Map<String, ActivityRun> _runs = {};

  /// Only recent runs matter; older ones are dropped so this can't grow.
  static const _keep = 20;

  /// Notes that [sessionId] has just started.
  static void start(String? sessionId) {
    if (sessionId == null || sessionId.isEmpty) return;
    _runs.putIfAbsent(sessionId, () => ActivityRun(sessionId, DateTime.now()));
    while (_runs.length > _keep) {
      _runs.remove(_runs.keys.first);
    }
  }

  /// Starts [sessionId] at a given time — for tests and sample reports.
  @visibleForTesting
  static void startAt(String sessionId, DateTime at) {
    _runs[sessionId] = ActivityRun(sessionId, at);
  }

  /// Notes one answered round of [sessionId].
  static void attempt(
    String? sessionId, {
    String? skillTag,
    required String target,
    required String answer,
    required bool correct,
    int responseTimeMs = 0,
    bool usedHint = false,
  }) {
    if (sessionId == null || sessionId.isEmpty) return;
    start(sessionId); // a run we didn't see start still gets its answers
    _runs[sessionId]!.attempts.add(ActivityAttemptRecord(
      skillTag: skillTag,
      target: target,
      answer: answer,
      correct: correct,
      responseTimeMs: responseTimeMs,
      usedHint: usedHint,
      at: DateTime.now(),
    ));
  }

  /// Notes that [sessionId] has finished. The first call wins.
  static void finish(String? sessionId) {
    final run = of(sessionId);
    if (run != null) run.completedAt ??= DateTime.now();
  }

  static ActivityRun? of(String? sessionId) =>
      sessionId == null ? null : _runs[sessionId];
}
