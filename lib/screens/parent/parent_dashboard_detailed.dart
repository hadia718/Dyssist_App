import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../../services/dashboard_data_service.dart';
import '../../services/parent_dashboard_service.dart';
import '../../services/parent_progress_report_service.dart';
import '../../services/child_dashboard_service.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';
import '../../theme/app_theme.dart';
import '../../services/child_service.dart';
import '../../services/recommendation_api_service.dart';
import '../../services/skill_tags.dart';
import '../../widgets/recommendation_card.dart';
import '../../widgets/child_insights_panel.dart';
import '../../widgets/why_button.dart';

import '../../theme/themed_colors.dart';
import '../../widgets/shrink_to_fit.dart';
import '../../services/session_report_loader.dart';
import '../../widgets/report_download_button.dart';
import '../../widgets/recent_activity_card.dart';
// ─────────────────────────────────────────
// Data models
// ─────────────────────────────────────────
class _Session {
  final String activity, date, time, duration, improvement, status;
  final int? score;

  /// `activity_sessions.id` of a finished game, for its report download.
  final String? sessionId;

  /// The history row of an assessment, for its report download.
  final Map<String, dynamic>? assessmentRow;

  /// Shown in place of a percentage when there is none (e.g. "Low Risk").
  final String? resultLabel;
  const _Session({
    required this.activity,
    required this.date,
    required this.time,
    required this.duration,
    required this.score,
    required this.improvement,
    required this.status,
    this.sessionId,
    this.assessmentRow,
    this.resultLabel,
  });
}

class _AssessmentItem {
  final String name, icon, date, duration, color;
  final int? score;
  final String? resultLabel;
  final List<String> strengths, improvements;

  /// Ring length only (0-100). Not shown as a score.
  final int? ringScore;

  /// Risk percentage from the server (Writing Quest only).
  final int? riskPct;
  const _AssessmentItem({
    required this.name,
    required this.icon,
    required this.date,
    required this.duration,
    required this.score,
    this.resultLabel,
    required this.color,
    required this.strengths,
    required this.improvements,
    this.ringScore,
    this.riskPct,
  });
}

class _ActivityItem {
  final String name, category, date, time, duration, improvement, color;
  final int score;
  const _ActivityItem({
    required this.name,
    required this.category,
    required this.date,
    required this.time,
    required this.duration,
    required this.score,
    required this.improvement,
    required this.color,
  });
}

// ─────────────────────────────────────────
// Concentric rings painter
// ─────────────────────────────────────────
class _ConcentricRingsPainter extends CustomPainter {
  final List<_AssessmentItem> assessments;

  _ConcentricRingsPainter(this.assessments);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radii = [90.0, 70.0, 50.0, 30.0];

    for (int i = 0; i < assessments.length && i < radii.length; i++) {
      final a = assessments[i];
      final radius = radii[i];
      final ring = a.ringScore ?? a.score;
      if (ring == null) continue;
      final scorePct = ring / 100;
      final color = Color(int.parse(a.color.replaceFirst('#', 'FF'), radix: 16));
      final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);

      // Track
      canvas.drawArc(
        rect,
        0,
        2 * math.pi,
        false,
        Paint()
          ..color = ThemedColors.bg(const Color(0xFFE5E7EB))
          ..strokeWidth = 12
          ..style = PaintingStyle.stroke,
      );

      // Progress
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * scorePct,
        false,
        Paint()
          ..color = color
          ..strokeWidth = 12
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ConcentricRingsPainter old) => true;
}

// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class ParentDashboardDetailed extends StatefulWidget {
  const ParentDashboardDetailed({super.key});

  @override
  State<ParentDashboardDetailed> createState() => _ParentDashboardDetailedState();
}

class _ParentDashboardDetailedState extends State<ParentDashboardDetailed> {
  int _tabIndex = 0;
  bool _isLoading = true;
  Map<String, dynamic>? _child;
  List<_AssessmentItem> _realAssessments = [];

  /// Games only. Shown on the Activity History tab and in Overview's Recent Activity.
  List<_Session> _realSessions = [];

  /// Assessment history rows (Quick Naming, Writing Quest, etc.). Shown on the Assessments tab.
  List<_Session> _assessmentSessions = [];
  DateTime? _lastActiveAt;
  int _currentStreak = 0;
  int _totalSessionCount = 0;
  int _completedSessionCount = 0;

  /// The cached recommendation for this child. Read when the dashboard
  /// opens; never recomputed here — the only thing that recomputes one is a
  /// finished session.
  Recommendation? _recommendation;

  static const _tabs = ['Overview', 'Assessments', 'Activity History', 'AI Insights', 'Recommendations'];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final childData = await ParentDashboardService.resolveChild();
      if (childData == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      _child = childData;
      final childId = childData['id'].toString();

      final results = await Future.wait<dynamic>([
        dashboardDataService.getChildAssessmentSummary(childId),
        dashboardDataService.getChildActivityHistory(childId, assessments: false),
        RecommendationApiService.fetch(childId),
        dashboardDataService.getLastActiveAt(childId),
        dashboardDataService.getSessionCounts(childId),
        ChildDashboardService.fetchStats(childId),
        dashboardDataService.getChildActivityHistory(childId, games: false),
      ]);

      final summary = Map<String, dynamic>.from(results[0]);
      final history = [
        ...List<Map<String, dynamic>>.from(results[1]),
        ...List<Map<String, dynamic>>.from(results[6]),
      ];
      final recommendation = results[2] as Recommendation?;
      final lastActive = results[3] as DateTime?;
      final counts = Map<String, int>.from(results[4]);
      final childStats = results[5] as ChildDashboardStats;

      final assessmentItems = <_AssessmentItem>[];

      final p = summary['phonics'];
      if (p is Map) {
        final pm = Map<String, dynamic>.from(p);
        final score = (pm['accuracy_percent'] as num?)?.round();
        final durationS = ((pm['session_duration_ms'] as num?)?.toDouble() ?? 0) / 1000;
        final correctN = (pm['correct_answers'] as num?)?.round();
        final totalN = (pm['total_questions'] as num?)?.round();
        final missedWords = <String>[];
        final bd = pm['question_breakdown'];
        if (bd is List) {
          for (final q in bd.whereType<Map>()) {
            if (q['correct'] != true) missedWords.add('${q['prompt']}');
          }
        }
        final shown = missedWords.take(6).join(', ');
        final more = missedWords.length > 6 ? ' ...' : '';
        assessmentItems.add(_AssessmentItem(
          name: 'Reading Fun', icon: '📖',
          date: _formatSourceDate(pm['created_at']),
          duration: _formatDurationSeconds(durationS),
          score: score,
          color: '#10B981',
          strengths: [
            if (correctN != null && correctN > 0 && totalN != null)
              'Read $correctN of $totalN correctly',
            if (score != null && score >= 80)
              'Strong overall letter/word recognition accuracy',
          ],
          improvements: [
            if (missedWords.isNotEmpty)
              '${missedWords.length} not correct: $shown$more'
            else if (correctN != null && totalN != null && totalN > correctN)
              '${totalN - correctN} of $totalN not correct',
            if (score != null && score < 60)
              'Continue practising letter and word recognition',
          ],
        ));
      }

      final r = summary['ran'];
      if (r is Map) {
        final rm = Map<String, dynamic>.from(r);
        final score = (rm['ran_score'] as num?)?.round();
        final normStatus = rm['norm_status']?.toString();
        final correct = (rm['accuracy_count'] as num?)?.round();
        final pauses = (rm['hesitation_count'] as num?)?.round() ?? 0;
        final statusLower = normStatus?.toLowerCase() ?? '';
        final speedOk = statusLower.contains('within');
        final speedSlow = statusLower.isNotEmpty && !speedOk && !statusLower.contains('unavailable');
        assessmentItems.add(_AssessmentItem(
          name: 'Quick Naming', icon: '⚡',
          date: _formatSourceDate(rm['created_at']),
          duration: '${((rm['naming_time_s'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)}s',
          score: score,
          resultLabel: normStatus,
          color: '#F97316',
          strengths: [
            if (correct != null && correct > 0) '$correct of 5 items named correctly',
            if (speedOk) 'Naming speed is within the typical range for age',
            if (rm['hesitation_count'] != null && pauses == 0) 'No long pauses between items',
          ],
          improvements: [
            if (correct != null && correct < 5) '${5 - correct} of 5 items misnamed or missed',
            if (speedSlow) 'Naming speed is slower than the typical range for age',
            if (pauses > 0) '$pauses long ${pauses == 1 ? 'pause' : 'pauses'} between items',
          ],
        ));
      }

      final w = summary['writing'];
      if (w is Map) {
        final wm = Map<String, dynamic>.from(w);
        final durationMin = ((wm['time_spent_seconds'] as num?)?.toDouble() ?? 0) / 60;
        final prob = (wm['dyslexia_probability'] as num?)?.toDouble();
        final probPct = prob == null ? null : (prob <= 1 ? prob * 100 : prob);
        final ringPct = probPct == null ? null : (100 - probPct).round();
        final flags = wm['feature_flags'];
        final strengths = <String>[];
        final improvements = <String>[];
        if (flags is Map) {
          for (final entry in flags.entries) {
            final flagged = entry.value == true;
            final label = entry.key.toString().replaceAll('_', ' ');
            (flagged ? improvements : strengths).add(
                SessionReportLoader.writingLabel(entry.key.toString(), label));
          }
        }
        assessmentItems.add(_AssessmentItem(
          name: 'Writing Quest', icon: '📝',
          date: _formatSourceDate(wm['created_at']),
          duration: '${durationMin.toStringAsFixed(1)} min',
          score: null,
          ringScore: ringPct,
          riskPct: probPct?.round(),
          resultLabel: wm['risk_level']?.toString() ?? wm['prediction']?.toString(),
          color: '#5B9BD5',
          strengths: strengths.take(3).toList(),
          improvements: improvements.take(3).toList(),
        ));
      }

      final sg = summary['sound_game'];
      if (sg is Map) {
        final sm = Map<String, dynamic>.from(sg);
        final score = (sm['total_score'] as num?)?.round();
        final breakdown = sm['score_breakdown'];
        final strengths = <String>[];
        final improvements = <String>[];
        if (breakdown is Map) {
          for (final entry in breakdown.entries) {
            final detail = entry.value;
            if (detail is Map) {
              final pct = (detail['pct'] as num?)?.toDouble();
              final label = entry.key.toString().replaceAll('_', ' ');
              final ok = (detail['correct'] as num?)?.toInt();
              final tot = (detail['total'] as num?)?.toInt();
              final shown = ok == null || tot == null
                  ? label
                  : '$label ($ok of $tot)';
              if (pct != null && pct >= 80) strengths.add(shown);
              if (pct != null && pct < 60) improvements.add(shown);
            }
          }
        }
        final durationS = ((sm['session_duration_ms'] as num?)?.toDouble() ?? 0) / 1000;
        assessmentItems.add(_AssessmentItem(
          name: 'Sound Games', icon: '🎵',
          date: _formatSourceDate(sm['completed_at'] ?? sm['created_at']),
          duration: _formatDurationSeconds(durationS),
          score: score,
          resultLabel: sm['risk_level']?.toString(),
          color: '#9B7BB3',
          strengths: strengths,
          improvements: improvements,
        ));
      }

      final sessionItems = <_Session>[];
      final previousScores = <String, int>{};
      // History is newest first. Walk oldest -> newest so improvements compare
      // with the immediately preceding comparable result.
      for (final a in history.reversed) {
        final name = a['task_category']?.toString() ?? 'Learning Activity';
        final rawScore = (a['total_score'] as num?)?.round();
        final previous = rawScore == null ? null : previousScores[name];
        final improvement = rawScore == null || previous == null
            ? '—'
            : '${rawScore - previous >= 0 ? '+' : ''}'
                '${rawScore - previous}'
                '${name == 'Quick Naming' ? ' pts' : '%'}';
        if (rawScore != null) previousScores[name] = rawScore;
        final when = DateTime.tryParse((a['completed_at'] ?? a['created_at'] ?? '').toString())?.toLocal();
        final ms = (a['session_duration_ms'] as num?)?.toDouble() ?? 0;
        sessionItems.add(_Session(
          activity: name,
          date: when == null ? '—' : DateFormat('MMM d, yyyy').format(when),
          time: when == null ? '—' : DateFormat('h:mm a').format(when),
          duration: _formatDurationSeconds(ms / 1000),
          score: rawScore,
          improvement: improvement,
          status: a['status']?.toString() ?? 'complete',
          // Unfinished games get a report too, from the answers so far.
          sessionId: a['kind'] == 'activity' ? a['id']?.toString() : null,
          assessmentRow: a['kind'] == 'assessment' ? a : null,
          resultLabel: (a['risk_level'] ?? a['result_label'])?.toString(),
        ));
      }
      sessionItems.sort((a, b) {
        final da = DateFormat('MMM d, yyyy h:mm a').tryParse('${a.date} ${a.time}') ?? DateTime(1970);
        final db = DateFormat('MMM d, yyyy h:mm a').tryParse('${b.date} ${b.time}') ?? DateTime(1970);
        return db.compareTo(da);
      });

      if (mounted) {
        setState(() {
          _recommendation = recommendation;
          _realAssessments = assessmentItems;
          // Games and assessments come back in one list; split them here.
          _realSessions =
              sessionItems.where((s) => s.assessmentRow == null).toList();
          _assessmentSessions =
              sessionItems.where((s) => s.assessmentRow != null).toList();
          _lastActiveAt = lastActive;
          _currentStreak = childStats.streak;
          _totalSessionCount = counts['total'] ?? 0;
          _completedSessionCount = counts['complete'] ?? 0;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Detailed Dashboard fetch error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatSourceDate(dynamic raw) {
    final d = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    return d == null ? '—' : DateFormat('MMM d').format(d);
  }

  String _formatDurationSeconds(double seconds) {
    if (seconds <= 0) return '—';
    return seconds >= 60 ? '${(seconds / 60).toStringAsFixed(1)} min' : '${seconds.round()}s';
  }

  String get _lastActiveLabel {
    final d = _lastActiveAt;
    if (d == null) return 'No completed activity yet';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMM d').format(d);
  }

  Future<void> _exportReport() async {
    final child = _child;
    if (child == null) return;
    try {
      final saved = await ParentProgressReportService.export(child: child);
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved)));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not export report.')));
    }
  }

  Future<void> _shareReport() async {
    final child = _child;
    if (child == null) return;
    try {
      await ParentProgressReportService.share(child: child);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not share report.')));
    }
  }

  Color _hexColor(String hex) => Color(int.parse(hex.replaceFirst('#', 'FF'), radix: 16));

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: ThemedColors.bg(const Color(0xFFFAF9F7)),
        body: Center(child: CircularProgressIndicator(color: ThemedColors.bg(const Color(0xFF5B9BD5)))),
      );
    }

    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFFAF9F7)),

      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildTabBar(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _fetchData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
                  child: _buildTabContent(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      color: ThemedColors.bg(Colors.white),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.arrow_back, size: 18, color: ThemedColors.fg(const Color(0xFF6B7280))),
                label: Text('Back', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)), fontWeight: FontWeight.w500)),
              ),
              // Buttons drop to a second line when the screen is too narrow.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.download_outlined, size: 16),
                      label: const Text('Export'),
                      style: OutlinedButton.styleFrom(foregroundColor: ThemedColors.fg(const Color(0xFF6B7280)), side: BorderSide(color: ThemedColors.line(const Color(0xFFD1D5DB)))),
                      onPressed: _exportReport,
                    ),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.share_outlined, size: 16),
                      label: const Text('Share'),
                      style: ElevatedButton.styleFrom(backgroundColor: ThemedColors.bg(const Color(0xFF5B9BD5)), foregroundColor: ThemedColors.fg(Colors.white), elevation: 0),
                      onPressed: _shareReport,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
    Text(_child?['name']?.toString() ?? 'Child', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
    Text('Grade ${_child?['grade'] ?? '—'}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF6B7280)))),
    Text('•', style: TextStyle(color: ThemedColors.fg(const Color(0xFFD1D5DB)))),
    Text('${_child?['age'] ?? '—'} years old', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF6B7280)))),
    Text('•', style: TextStyle(color: ThemedColors.fg(const Color(0xFFD1D5DB)))),
    Text('Last active: $_lastActiveLabel', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      color: ThemedColors.bg(Colors.white),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(_tabs.length, (i) {
            final active = i == _tabIndex;
            return GestureDetector(
              onTap: () => setState(() => _tabIndex = i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: active ? ThemedColors.line(const Color(0xFF5B9BD5)) : Colors.transparent, width: 2))),
                child: Text(_tabs[i], style: TextStyle(fontSize: 14, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? ThemedColors.fg(const Color(0xFF333333)) : ThemedColors.fg(const Color(0xFF6B7280)))),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    switch (_tabIndex) {
      case 0: return _buildOverview();
      case 1: return _buildAssessments();
      case 2: return _buildActivities();
      case 3: return _buildAIInsights();
      case 4: return _buildRecommendations();
      default: return const SizedBox();
    }
  }

  // ─────────────────────────────────────────
  // OVERVIEW TAB
  // ─────────────────────────────────────────
  Widget _buildOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 160,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _metricCard('Overall Progress', _averageAssessmentLabel, 'REAL', 'latest scored assessments', ThemedColors.bg(const Color(0xFF10B981))),
              _metricCard('Total Sessions', '$_totalSessionCount', '$_completedSessionCount done', 'learning sessions', ThemedColors.bg(const Color(0xFF5B9BD5))),
              _metricCard('Completion', _completionLabel, 'REAL', 'completed sessions', ThemedColors.bg(const Color(0xFFF97316))),
              _metricCard('Current Streak', '$_currentStreak day${_currentStreak == 1 ? '' : 's'}', '🔥', 'completed learning days', ThemedColors.fg(const Color(0xFF9B7BB3))),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _assessmentScoresCard(),
        const SizedBox(height: 16),
        _skillMasteryCard(),
        const SizedBox(height: 16),
        _quickInsightsCard(),
        const SizedBox(height: 16),
        // The same Recent Activity card as the teacher's Student Details.
        if (_child?['id'] != null)
          RecentActivityCard(
            key: ValueKey('recent-${_child!['id']}'),
            childId: _child!['id'].toString(),
            childName: _child?['name']?.toString(),
          )
        else
          _recentSessionsCard(),
      ],
    );
  }
  /// Quick Naming is a 0-100 composite, not a percentage.
  String _scoreText(String name, int score) {
    return name == 'Quick Naming' ? '$score/100' : '$score%';
  }
  /// Overview list text: the score, or the risk label
  /// (plus the risk percentage for Writing Quest).
  String _summaryText(_AssessmentItem a) {
    if (a.score != null) return _scoreText(a.name, a.score!);
    final label = a.resultLabel ?? 'Result available';
    final pct = a.riskPct;
    if (pct == null) return label;
    return '$label · $pct%';
  }

  String get _averageAssessmentLabel {
    final scores = _realAssessments.map((e) => e.score).whereType<int>().toList();
    if (scores.isEmpty) return '—';
    return '${(scores.reduce((a, b) => a + b) / scores.length).round()}%';
  }

  String get _completionLabel {
    if (_totalSessionCount == 0) return '—';
    return '${((_completedSessionCount / _totalSessionCount) * 100).round()}%';
  }

  Widget _metricCard(String label, String value, String change, String desc, Color color) {
    return Container(
      width: 200, margin: const EdgeInsets.only(right: 12), padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      child: ShrinkToFit(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)), fontWeight: FontWeight.w500))), Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF0FDF4)), borderRadius: BorderRadius.circular(6)), child: Text(change, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)))]),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF111827)))),
            const SizedBox(height: 2),
            Text(desc, style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
          ],
        ),
      ),
    );
  }

  Widget _assessmentScoresCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Latest Assessment Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, constraints) {
            final rings = SizedBox(width: 180, height: 180, child: CustomPaint(painter: _ConcentricRingsPainter(_realAssessments)));
            final list = Column(
              children: _realAssessments.isEmpty
                  ? [const Text('No data available')]
                  : _realAssessments.map((a) => Padding(
                padding: const EdgeInsets.only(bottom: 10.0),
                child: Row(children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: _hexColor(a.color), shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(a.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
                  const SizedBox(width: 8),
                  Flexible(child: Text(_summaryText(a), textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                ]),
              )).toList(),
            );
            // Rings above the list on narrow screens, beside it otherwise.
            if (constraints.maxWidth < 420) {
              return Column(children: [rings, const SizedBox(height: 16), list]);
            }
            return Row(
              children: [
                rings,
                const SizedBox(width: 16),
                Expanded(child: list),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _skillMasteryCard() {
    int sound = 0, reading = 0, writing = 0, naming = 0;
    for (final a in _realAssessments) {
      if (a.name == 'Sound Games' && a.score != null) sound = a.score!;
      if (a.name == 'Reading Fun' && a.score != null) reading = a.score!;
      if (a.name == 'Writing Quest' && a.score != null) writing = a.score!;
      if (a.name == 'Quick Naming' && a.score != null) naming = a.score!;
    }
    final skills = [
      ('Phonological Awareness', sound, ThemedColors.bg(const Color(0xFF10B981))),
      ('Reading Fluency', reading, ThemedColors.bg(const Color(0xFF5B9BD5))),
      ('Letter Formation', writing, ThemedColors.fg(const Color(0xFF9B7BB3))),
      ('Processing Speed (RAN)', naming, ThemedColors.bg(const Color(0xFFF97316)))
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Skill Mastery (Last 30 Days)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          for (final s in skills) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Expanded(child: Text(s.$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))), Text('${s.$2}%', style: const TextStyle(fontWeight: FontWeight.bold))],
            ),
            const SizedBox(height: 6),
            ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: s.$2 / 100, minHeight: 8, backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)), valueColor: AlwaysStoppedAnimation(s.$3))),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Widget _quickInsightsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Quick Insights', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          // Both boxes are drawn from the same stored ranking the
          // recommendation was built on, so the summary can never contradict
          // the detail in the two tabs above it.
          ..._quickInsightRows(),
        ],
      ),
    );
  }

  /// A strongest / weakest pair, straight from the stored ranking.
  ///
  /// Only skills with enough attempts behind them appear. With nothing to
  /// report this says so, rather than filling the space with a claim the
  /// numbers don't support.
  List<Widget> _quickInsightRows() {
    final ranking =
        (_recommendation?.metrics.raw['ranking'] as List?) ?? const [];
    final usable = ranking
        .whereType<Map>()
        .where((r) => r['band'] != SkillBands.bandNoData)
        .map((r) => r.cast<String, dynamic>())
        .toList();

    if (usable.isEmpty) {
      return [
        _insightBox(
          ThemedColors.bg(const Color(0xFFF8FAFC)),
          ThemedColors.fg(const Color(0xFF64748B)),
          Icons.hourglass_empty,
          'Not enough practice yet for a summary. A skill needs a handful of '
          'recent tries before we will say how it is going.',
        ),
      ];
    }

    // rank_skills() returns weakest first, so the ends of the list are the
    // two things worth surfacing.
    final weakest = usable.first;
    final strongest = usable.last;

    return [
      _insightBox(
        ThemedColors.bg(const Color(0xFFF0FDF4)),
        ThemedColors.bg(const Color(0xFF065F46)),
        Icons.check_circle,
        '${_skillLabel(strongest)} is going well \u2014 '
        '${strongest['accuracy']}% of the last '
        '${strongest['attempts_counted']} tries.',
        iconColor: ThemedColors.bg(const Color(0xFF10B981)),
      ),
      const SizedBox(height: 10),
      if (usable.length > 1)
        _insightBox(
          ThemedColors.bg(const Color(0xFFFFF7ED)),
          ThemedColors.bg(const Color(0xFF92400E)),
          Icons.info,
          '${_skillLabel(weakest)} is the weakest right now \u2014 '
          '${weakest['accuracy']}% of the last '
          '${weakest['attempts_counted']} tries.',
          iconColor: ThemedColors.bg(const Color(0xFFF97316)),
        ),
    ];
  }

  String _skillLabel(Map<String, dynamic> row) {
    final display = (row['skill_display'] as String?) ??
        SkillTags.displayName(row['skill_tag'] as String?);
    // Sentence-initial, so upper-case the first letter of the registry's
    // otherwise lowercase parent-facing wording.
    if (display.isEmpty) return display;
    return display[0].toUpperCase() + display.substring(1);
  }

  Widget _insightBox(Color bg, Color fg, IconData icon, String text,
      {Color? iconColor}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor ?? fg, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 13, color: fg, height: 1.4)),
          ),
        ],
      ),
    );
  }

  Widget _recentSessionsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(child: Text('Recent Activity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
              TextButton(onPressed: () => setState(() => _tabIndex = 2), child: Text('View All', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF5B9BD5))))),
            ],
          ),
          if (_realSessions.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('No activities recorded yet')))
          else ..._realSessions.take(3).map((s) => _sessionTile(s)),
        ],
      ),
    );
  }

  Widget _sessionTile(_Session s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF8FAFC)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.activity, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: ThemedColors.fg(const Color(0xFF1E293B)))),
              const SizedBox(height: 4),
              Text('${s.date} • ${s.duration}${s.status == 'in-progress' && s.score != null ? ' • Not finished' : ''}', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF64748B)))),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(s.score != null ? _scoreText(s.activity, s.score!) : (s.resultLabel ?? (s.status == 'in-progress' ? 'Not finished' : '–')), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ThemedColors.fg(const Color(0xFF1E293B)))),
            Text(s.improvement, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: ThemedColors.fg(const Color(0xFF10B981)))),
          ]),
          // View the full report, or download it as a PDF.
          if (s.sessionId != null)
            ReportActions.load(
              loader: () => SessionReportLoader.load(s.sessionId!,
                  childName: _child?['name']?.toString()),
            )
          else if (s.assessmentRow != null)
            ReportActions.load(
              loader: () => SessionReportLoader.loadAssessment(s.assessmentRow!,
                  childName: _child?['name']?.toString()),
            ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // ASSESSMENTS TAB
  // ─────────────────────────────────────────
  Widget _buildAssessments() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Detailed Assessment History', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: ThemedColors.fg(const Color(0xFF111827)))),
        const SizedBox(height: 20),
        if (_realAssessments.isEmpty) const Center(child: Text('No detailed records available.'))
        else ..._realAssessments.map((a) => _assessmentDetailCard(a)).toList(),
        const SizedBox(height: 8),
        Text('Assessment Log', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: ThemedColors.fg(const Color(0xFF111827)))),
        const SizedBox(height: 16),
        if (_assessmentSessions.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('No assessments completed yet')))
        else
          ..._assessmentSessions.map((s) => _sessionTile(s)),
      ],
    );
  }

  Widget _assessmentDetailCard(_AssessmentItem a) {
    final color = _hexColor(a.color);
    return Container(
      margin: const EdgeInsets.only(bottom: 16), padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(20), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Row(children: [Text(a.icon, style: const TextStyle(fontSize: 24)), const SizedBox(width: 10), Expanded(child: Text(a.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)))])),
              const SizedBox(width: 8),
              Flexible(child: Text(a.score == null ? (a.resultLabel ?? 'Result available') : _scoreText(a.name, a.score!), textAlign: TextAlign.end, style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: color))),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _listSection('Strengths', a.strengths, ThemedColors.bg(Colors.green))),
              const SizedBox(width: 16),
              Expanded(child: _listSection('Focus Areas', a.improvements, ThemedColors.bg(Colors.orange))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _listSection(String title, List<String> items, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color, letterSpacing: 1.1)),
        const SizedBox(height: 8),
        for (var item in items) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $item', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF4B5563))))),
      ],
    );
  }

  // ─────────────────────────────────────────
  // OTHER TABS (Simplified placeholders)
  // ─────────────────────────────────────────
  Widget _buildActivities() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Complete Activity Log', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        if (_realSessions.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('No activities recorded yet')))
        else
          ..._realSessions.map((s) => _sessionTile(s)),
      ],
    );
  }

  /// Real, current insight for this specific child.
  ///
  /// Replaces a fixed sentence about "morning hours" that never changed.
  /// Everything here comes from the stored recommendation row, and the
  /// "Why?" button next to it explains that same row from those same
  /// numbers — so the tab and its explanation cannot disagree.
  Widget _buildAIInsights() {
    final rec = _recommendation;
    final childId = _child?['id']?.toString() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('AI Insights',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
            if (childId.isNotEmpty)
              WhyButton(
                recommendationId: rec?.id,
                childId: childId,
                contextLine: rec?.reasonShort,
                metrics: rec?.metrics,
                color: ThemedColors.fg(const Color(0xFF9B7BB3)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _insightHeadline(rec),
          style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.5),
        ),
        const SizedBox(height: 16),
        if (childId.isEmpty)
          Text('No child profile yet.', style: TextStyle(color: ThemedColors.fg(Colors.grey)))
        else if (rec == null)
          const Center(child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ))
        else
          RecommendationCard(
            recommendation: rec,
            audience: RecommendationAudience.parent,
            childId: childId,
            childName: _child?['name']?.toString(),
          ),
        const SizedBox(height: 20),
        // The whole picture: every skill, practice habits, each game,
        // recent sessions, screening results and achievements.
        if (childId.isNotEmpty) ChildInsightsPanel(childId: childId),
      ],
    );
  }

  /// One line naming the area of learning in play, from the skill registry's
  /// domain — never the raw tag, and never a claim the numbers don't support.
  String _insightHeadline(Recommendation? rec) {
    final name = _child?['name']?.toString() ?? 'Your child';
    if (rec == null) return 'Working out where $name is up to...';
    switch (rec.status) {
      case RecommendationStatus.ok:
        final domain = SkillTags.domainOf(rec.skillTag);
        final area = domain == null ? 'practice' : domain.replaceAll('_', ' ');
        return 'Current focus for $name is $area.';
      case RecommendationStatus.allMastered:
        return '$name is above the practice threshold on every skill with '
            'enough recent evidence behind it.';
      case RecommendationStatus.insufficientData:
        return 'Not enough practice history yet to draw a conclusion about '
            '$name. This is normal for a new profile.';
    }
  }

  /// The real list of recommendations for this child, each with its own
  /// "Why?" button.
  ///
  /// Replaces a single fixed card ("Focus: Phoneme Segmentation") that was
  /// the same for every child. The headline card is the engine's pick; the
  /// list under it is the rest of the ranking that the same recompute
  /// produced, so nothing here is a second opinion computed somewhere else.
  Widget _buildRecommendations() {
    final rec = _recommendation;
    final childId = _child?['id']?.toString() ?? '';

    if (childId.isEmpty) {
      return Text('No child profile yet.',
          style: TextStyle(color: ThemedColors.fg(Colors.grey)));
    }
    if (rec == null) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ));
    }

    final ranking = (rec.metrics.raw['ranking'] as List?) ?? const [];
    // Only skills with enough evidence, and only those not already mastered.
    // A skill we can't speak to honestly doesn't belong on a list of things
    // to work on.
    final others = ranking
        .whereType<Map>()
        .where((r) =>
            r['skill_tag'] != rec.skillTag &&
            r['band'] != SkillBands.bandNoData &&
            r['band'] != SkillBands.bandMastered)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Recommendations',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
          'Worked out from saved practice results, and refreshed each time '
          'your child finishes an activity.',
          style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.4),
        ),
        const SizedBox(height: 16),
        RecommendationCard(
          recommendation: rec,
          audience: RecommendationAudience.parent,
          showStartAction: false,
          childId: childId,
          childName: _child?['name']?.toString(),
        ),
        if (rec.learningPath.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text("YOUR CHILD'S LEARNING PATH",
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: ThemedColors.fg(const Color(0xFF64748B)))),
          const SizedBox(height: 4),
          Text(
            'Skills that need work come first. When nothing is weak, the '
            'most important early-reading skills are next.',
            style: TextStyle(fontSize: 12.5, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.4),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < rec.learningPath.length; i++)
            _pathStopTile(i + 1, rec.learningPath[i], rec, childId),
        ] else if (others.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text('ALSO WORTH SOME PRACTICE',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: ThemedColors.fg(const Color(0xFF64748B)))),
          const SizedBox(height: 10),
          for (final o in others.take(4))
            _rankedSkillTile(o.cast<String, dynamic>(), rec, childId),
        ],
      ],
    );
  }

  /// One game on the learning path: what it is, why it is there (the
  /// engine's stored reason, shown as-is), and a "Why?" for that game alone.
  Widget _pathStopTile(
      int position, LearningPathStop stop, Recommendation rec, String childId) {
    final accent = switch (stop.kind) {
      'needs_practice' => ThemedColors.bg(const Color(0xFFF97316)),
      'keep_practising' => ThemedColors.bg(const Color(0xFF5B9BD5)),
      _ => ThemedColors.bg(const Color(0xFF10B981)),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: accent.withOpacity(0.15),
            child: Text('$position',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: accent)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${stop.activityName}, Level ${stop.levelNumber}',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF334155)))),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: accent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(stop.kindLabel,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: accent)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(stop.reason,
                    style: TextStyle(
                        fontSize: 12.5, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.4)),
              ],
            ),
          ),
          WhyButton(
            recommendationId: rec.id,
            childId: childId,
            activityCode: stop.activityCode,
            contextLine: 'Why ${stop.activityName} is on the learning path.',
            compact: true,
            color: accent,
          ),
        ],
      ),
    );
  }

  /// One runner-up skill, with the count its percentage is out of. An
  /// unqualified "64%" invites "out of what?", so the count is never
  /// dropped from the line.
  Widget _rankedSkillTile(
      Map<String, dynamic> row, Recommendation rec, String childId) {
    final accuracy = (row['accuracy'] as num?)?.toInt();
    final attempts = (row['attempts_counted'] as num?)?.toInt() ?? 0;
    final struggling = row['band'] == SkillBands.bandStruggling;
    final accent =
        struggling ? ThemedColors.bg(const Color(0xFFF97316)) : ThemedColors.bg(const Color(0xFF5B9BD5));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
      ),
      child: Row(
        children: [
          Container(width: 4, height: 34,
              decoration: BoxDecoration(
                  color: accent, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (row['skill_display'] as String?) ??
                      SkillTags.displayName(row['skill_tag'] as String?),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF334155))),
                ),
                const SizedBox(height: 2),
                Text(
                  accuracy == null
                      ? '$attempts tries so far'
                      : '$accuracy% of the last $attempts tries',
                  style: TextStyle(
                      fontSize: 12.5, color: ThemedColors.fg(const Color(0xFF6B7280))),
                ),
              ],
            ),
          ),
          WhyButton(
            recommendationId: rec.id,
            childId: childId,
            contextLine:
                'Asking about ${(row['skill_display'] as String?) ?? SkillTags.displayName(row['skill_tag'] as String?)}.',
            metrics: rec.metrics,
            compact: true,
            color: accent,
          ),
        ],
      ),
    );
  }


}
