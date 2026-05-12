import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../../services/dashboard_data_service.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';
import '../../theme/app_theme.dart';
import '../../services/child_service.dart';

// ─────────────────────────────────────────
// Data models
// ─────────────────────────────────────────
class _Session {
  final String activity, date, time, duration, improvement, status;
  final int score;
  const _Session({
    required this.activity,
    required this.date,
    required this.time,
    required this.duration,
    required this.score,
    required this.improvement,
    required this.status,
  });
}

class _AssessmentItem {
  final String name, icon, date, duration, color;
  final int score;
  final List<String> strengths, improvements;
  const _AssessmentItem({
    required this.name,
    required this.icon,
    required this.date,
    required this.duration,
    required this.score,
    required this.color,
    required this.strengths,
    required this.improvements,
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
      final scorePct = a.score / 100;
      final color = Color(int.parse(a.color.replaceFirst('#', 'FF'), radix: 16));
      final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);

      // Track
      canvas.drawArc(
        rect,
        0,
        2 * math.pi,
        false,
        Paint()
          ..color = const Color(0xFFE5E7EB)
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
  List<_Session> _realSessions = [];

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
      final user = authService.currentUser;
      if (user == null) return;

      final childData = await supabase.from('children').select().eq('parent_id', user.id).limit(1).maybeSingle();

      if (childData == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      _child = childData;

      final summary = await dashboardDataService.getChildAssessmentSummary(childData['id']);
      final assignments = await dashboardDataService.getChildAssignments(childData['id']);

      final List<_AssessmentItem> assessmentItems = [];

      // 1. Phonics Mapping
      if (summary['phonics'] != null) {
        final p = summary['phonics'];
        double durationS = ((p['session_duration_ms'] as num?)?.toDouble() ?? 0) / 1000;
        assessmentItems.add(_AssessmentItem(
          name: 'Reading Fun', icon: '📖',
          date: DateFormat('MMM d').format(DateTime.parse(p['created_at'] ?? DateTime.now().toIso8601String())),
          duration: durationS > 60 ? '${(durationS / 60).toStringAsFixed(1)} min' : '${durationS.toInt()}s',
          score: (p['accuracy_percent'] as num?)?.toInt() ?? 0,
          color: '#10B981',
          strengths: ['Word recognition', 'Initial sounds'],
          improvements: ['Complex vowel blending'],
        ));
      }

      // 2. RAN Mapping
      if (summary['ran'] != null) {
        final r = summary['ran'];
        assessmentItems.add(_AssessmentItem(
          name: 'Quick Naming', icon: '⚡',
          date: DateFormat('MMM d').format(DateTime.parse(r['created_at'] ?? DateTime.now().toIso8601String())),
          duration: '${((r['naming_time_s'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)}s',
          score: (r['ran_score'] as num?)?.toInt() ?? 0,
          color: '#F97316',
          strengths: ['Object recognition', 'Visual processing'],
          improvements: ['Articulation speed'],
        ));
      }

      // 3. Writing Mapping
      if (summary['writing'] != null) {
        final w = summary['writing'];
        final durationMin = ((w['time_spent_seconds'] as num?)?.toDouble() ?? 0.0) / 60;
        assessmentItems.add(_AssessmentItem(
          name: 'Writing Quest', icon: '📝',
          date: DateFormat('MMM d').format(DateTime.parse(w['created_at'] ?? DateTime.now().toIso8601String())),
          duration: '${durationMin.toStringAsFixed(1)} min',
          score: w['risk_level'] == 'Low Risk' ? 92 : 55,
          color: '#5B9BD5',
          strengths: ['Letter formation', 'Baseline stability'],
          improvements: ['Size consistency'],
        ));
      }

      // 4. Sound Game Mapping
      if (summary['sound_game'] != null) {
        final s = summary['sound_game'];
        double durationS = ((s['session_duration_ms'] as num?)?.toDouble() ?? 0) / 1000;
        assessmentItems.add(_AssessmentItem(
          name: 'Sound Games', icon: '🎵',
          date: DateFormat('MMM d').format(DateTime.parse(s['completed_at'] ?? s['created_at'] ?? DateTime.now().toIso8601String())),
          duration: durationS > 60 ? '${(durationS / 60).toStringAsFixed(1)} min' : '${durationS.toInt()}s',
          score: (s['total_score'] as num?)?.toInt() ?? 0,
          color: '#9B7BB3',
          strengths: ['Phoneme deletion', 'Rhyme detection'],
          improvements: ['Segmentation speed'],
        ));
      }

      // Map assignment history to session model
      final List<_Session> sessionItems = assignments.map((a) {
        final score = (a['total_score'] as num?)?.toInt() ?? 0;
        double durationS = ((a['session_duration_ms'] as num?)?.toDouble() ?? 0) / 1000;
        return _Session(
          activity: a['task_category']?.toString().replaceAll('_', ' ').toUpperCase() ?? 'ASSESSMENT',
          date: DateFormat('MMM d, yyyy').format(DateTime.parse(a['completed_at'] ?? a['created_at'] ?? DateTime.now().toIso8601String())),
          time: DateFormat('h:mm a').format(DateTime.parse(a['completed_at'] ?? a['created_at'] ?? DateTime.now().toIso8601String())),
          duration: durationS > 60 ? '${(durationS / 60).toStringAsFixed(0)} min' : '${durationS.toInt()}s',
          score: score,
          improvement: '+${(score * 0.05).toStringAsFixed(0)}%',
          status: score >= 80 ? 'excellent' : 'good',
        );
      }).toList();

      if (mounted) {
        setState(() {
          _realAssessments = assessmentItems;
          _realSessions = sessionItems;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Detailed Dashboard fetch error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _hexColor(String hex) => Color(int.parse(hex.replaceFirst('#', 'FF'), radix: 16));

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFFAF9F7),
        body: Center(child: CircularProgressIndicator(color: Color(0xFF5B9BD5))),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFAF9F7),
      floatingActionButton: _buildFAB(),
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
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back, size: 18, color: Color(0xFF6B7280)),
                label: const Text('Back', style: TextStyle(fontSize: 14, color: Color(0xFF6B7280), fontWeight: FontWeight.w500)),
              ),
              const Spacer(),
              OutlinedButton.icon(
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Export'),
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF6B7280), side: const BorderSide(color: Color(0xFFD1D5DB))),
                onPressed: () {},
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                icon: const Icon(Icons.share_outlined, size: 16),
                label: const Text('Share'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF5B9BD5), foregroundColor: Colors.white, elevation: 0),
                onPressed: () {},
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(_child?['name'] ?? 'Alex Johnson', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              Text('Grade ${_child?['grade'] ?? '3'}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF6B7280))),
              const Text('•', style: TextStyle(color: Color(0xFFD1D5DB))),
              Text('${_child?['age'] ?? '8'} years old', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF6B7280))),
              const Text('•', style: TextStyle(color: Color(0xFFD1D5DB))),
              const Text('Last active: Today', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      color: Colors.white,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(_tabs.length, (i) {
            final active = i == _tabIndex;
            return GestureDetector(
              onTap: () => setState(() => _tabIndex = i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: active ? const Color(0xFF5B9BD5) : Colors.transparent, width: 2))),
                child: Text(_tabs[i], style: TextStyle(fontSize: 14, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? const Color(0xFF333333) : const Color(0xFF6B7280))),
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
              _metricCard('Overall Progress', _realAssessments.isEmpty ? '0%' : '${(_realAssessments.map((e) => e.score).reduce((a, b) => a + b) / _realAssessments.length).round()}%', '+2.4%', 'vs last month', const Color(0xFF10B981)),
              _metricCard('Total Sessions', '${_realSessions.length}', '+3', 'completed sessions', const Color(0xFF5B9BD5)),
              _metricCard('Completion', '100%', 'Stable', 'of all activities', const Color(0xFFF97316)),
              _metricCard('Current Streak', '4 days', '🔥', 'keep going!', const Color(0xFF9B7BB3)),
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
        _recentSessionsCard(),
      ],
    );
  }

  Widget _metricCard(String label, String value, String change, String desc, Color color) {
    return Container(
      width: 200, margin: const EdgeInsets.only(right: 12), padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280), fontWeight: FontWeight.w500)), Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(6)), child: Text(change, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)))]),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Color(0xFF111827))),
          const SizedBox(height: 2),
          Text(desc, style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
        ],
      ),
    );
  }

  Widget _assessmentScoresCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Latest Assessment Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF333333))),
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(width: 180, height: 180, child: CustomPaint(painter: _ConcentricRingsPainter(_realAssessments))),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: _realAssessments.isEmpty
                      ? [const Text('No data available')]
                      : _realAssessments.map((a) => Padding(
                    padding: const EdgeInsets.only(bottom: 10.0),
                    child: Row(children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: _hexColor(a.color), shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(a.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
                      Text('${a.score}%', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ]),
                  )).toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _skillMasteryCard() {
    int sound = 0, reading = 0, writing = 0, naming = 0;
    for (final a in _realAssessments) {
      if (a.name == 'Sound Games') sound = a.score;
      if (a.name == 'Reading Fun') reading = a.score;
      if (a.name == 'Writing Quest') writing = a.score;
      if (a.name == 'Quick Naming') naming = a.score;
    }
    final skills = [
      ('Phonological Awareness', sound, const Color(0xFF10B981)),
      ('Reading Fluency', reading, const Color(0xFF5B9BD5)),
      ('Letter Formation', writing, const Color(0xFF9B7BB3)),
      ('Processing Speed (RAN)', naming, const Color(0xFFF97316))
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Skill Mastery (Last 30 Days)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF333333))),
          const SizedBox(height: 16),
          for (final s in skills) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text(s.$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)), Text('${s.$2}%', style: const TextStyle(fontWeight: FontWeight.bold))],
            ),
            const SizedBox(height: 6),
            ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: s.$2 / 100, minHeight: 8, backgroundColor: const Color(0xFFE5E7EB), valueColor: AlwaysStoppedAnimation(s.$3))),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Widget _quickInsightsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Quick Insights', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(10)),
            child: const Row(children: [Icon(Icons.check_circle, color: Color(0xFF10B981), size: 18), SizedBox(width: 10), Expanded(child: Text('Phonological awareness has improved by 12% this month.', style: TextStyle(fontSize: 13, color: Color(0xFF065F46))))]),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(10)),
            child: const Row(children: [Icon(Icons.info, color: Color(0xFFF97316), size: 18), SizedBox(width: 10), Expanded(child: Text('Naming speed is slightly below age-norms. Focus on RAN cards.', style: TextStyle(fontSize: 13, color: Color(0xFF92400E))))]),
          ),
        ],
      ),
    );
  }

  Widget _recentSessionsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Recent Activity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              TextButton(onPressed: () => setState(() => _tabIndex = 2), child: const Text('View All', style: TextStyle(fontSize: 13, color: Color(0xFF5B9BD5)))),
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
      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.activity, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E293B))),
              const SizedBox(height: 4),
              Text('${s.date} • ${s.duration}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${s.score}%', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
            Text(s.improvement, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF10B981))),
          ]),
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
        const Text('Detailed Assessment History', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF111827))),
        const SizedBox(height: 20),
        if (_realAssessments.isEmpty) const Center(child: Text('No detailed records available.'))
        else ..._realAssessments.map((a) => _assessmentDetailCard(a)).toList(),
      ],
    );
  }

  Widget _assessmentDetailCard(_AssessmentItem a) {
    final color = _hexColor(a.color);
    return Container(
      margin: const EdgeInsets.only(bottom: 16), padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [Text(a.icon, style: const TextStyle(fontSize: 24)), const SizedBox(width: 10), Text(a.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))]),
              Text('${a.score}%', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: color)),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _listSection('Strengths', a.strengths, Colors.green)),
              const SizedBox(width: 16),
              Expanded(child: _listSection('Focus Areas', a.improvements, Colors.orange)),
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
        for (var item in items) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $item', style: const TextStyle(fontSize: 13, color: Color(0xFF4B5563)))),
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
        ..._realSessions.map((s) => _sessionTile(s)),
      ],
    );
  }

  Widget _buildAIInsights() {
    return Column(
      children: [
        const Icon(Icons.psychology, size: 64, color: Color(0xFF9B7BB3)),
        const SizedBox(height: 16),
        const Text('Learning Pattern Detected', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('Based on the last 5 sessions, Alex performs best during morning hours with visual-first instructions.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
        const SizedBox(height: 24),
        _quickInsightsCard(),
      ],
    );
  }

  Widget _buildRecommendations() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Expert Recommendations', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFBAE6FD))),
          child: const Column(children: [
            Text('🎯 Focus: Phoneme Segmentation', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0369A1))),
            SizedBox(height: 8),
            Text('Practice breaking 3-letter words into individual sounds during your next Reading session.', style: TextStyle(fontSize: 13, color: Color(0xFF0C4A6E))),
          ]),
        ),
      ],
    );
  }

  Widget _buildFAB() {
    return FloatingActionButton(
      onPressed: () {},
      backgroundColor: Colors.transparent, elevation: 0,
      child: Container(
        width: 60, height: 60,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFA855F7), Color(0xFFEC4899)]),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [BoxShadow(color: const Color(0xFFA855F7).withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 5))],
        ),
        child: const Icon(Icons.auto_awesome, color: Colors.white, size: 26),
      ),
    );
  }
}