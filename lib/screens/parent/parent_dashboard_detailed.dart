import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../../theme/app_theme.dart';
import '../../services/child_service.dart';
import '../../services/dashboard_data_service.dart';
import '../../services/auth_service.dart';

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
  // scores and colors from outer → inner
  static const _rings = [
    (score: 0.85, color: Color(0xFF9B7BB3), radius: 90.0),
    (score: 0.78, color: Color(0xFFF97316), radius: 70.0),
    (score: 0.72, color: Color(0xFF5B9BD5), radius: 50.0),
    (score: 0.68, color: Color(0xFF10B981), radius: 30.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    for (final ring in _rings) {
      final rect =
      Rect.fromCircle(center: Offset(cx, cy), radius: ring.radius);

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
        2 * math.pi * ring.score,
        false,
        Paint()
          ..color = ring.color
          ..strokeWidth = 12
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ConcentricRingsPainter old) => false;
}

// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class ParentDashboardDetailed extends StatefulWidget {
  const ParentDashboardDetailed({super.key});

  @override
  State<ParentDashboardDetailed> createState() =>
      _ParentDashboardDetailedState();
}

class _ParentDashboardDetailedState extends State<ParentDashboardDetailed> {
  int _tabIndex = 0; // 0=overview 1=assessments 2=activities 3=ai 4=recs
  bool _isLoading = true;
  Map<String, dynamic>? _summary;
  Map<String, dynamic>? _child;

  static const _tabs = [
    'Overview',
    'Assessments',
    'Activity History',
    'AI Insights',
    'Recommendations',
  ];

  // ── static data ──
  static const _sessions = [
    _Session(
      activity: 'Phonological Awareness Training',
      date: 'Feb 22, 2026',
      time: '2:30 PM',
      duration: '25 min',
      score: 85,
      improvement: '+8',
      status: 'excellent',
    ),
    _Session(
      activity: 'Reading Comprehension Exercise',
      date: 'Feb 22, 2026',
      time: '11:00 AM',
      duration: '30 min',
      score: 72,
      improvement: '+3',
      status: 'good',
    ),
    _Session(
      activity: 'Spelling Practice Module',
      date: 'Feb 21, 2026',
      time: '3:15 PM',
      duration: '20 min',
      score: 78,
      improvement: '+5',
      status: 'good',
    ),
  ];

  static const _assessments = [
    _AssessmentItem(
      name: 'Sound Games',
      icon: '🎵',
      date: 'Feb 12, 2026',
      duration: '30 min',
      score: 85,
      color: '#9B7BB3',
      strengths: ['Phoneme identification', 'Sound blending'],
      improvements: ['Initial sound isolation'],
    ),
    _AssessmentItem(
      name: 'Quick Naming',
      icon: '⚡',
      date: 'Feb 8, 2026',
      duration: '20 min',
      score: 78,
      color: '#F97316',
      strengths: ['Color naming', 'Object recognition'],
      improvements: ['Speed improvement'],
    ),
    _AssessmentItem(
      name: 'Writing Quest',
      icon: '📝',
      date: 'Feb 14, 2026',
      duration: '25 min',
      score: 72,
      color: '#5B9BD5',
      strengths: ['Letter formation', 'Grip control'],
      improvements: ['Letter reversals'],
    ),
    _AssessmentItem(
      name: 'Reading Fun',
      icon: '📖',
      date: 'Feb 10, 2026',
      duration: '35 min',
      score: 68,
      color: '#10B981',
      strengths: ['Word recognition', 'Fluency'],
      improvements: ['Comprehension accuracy'],
    ),
  ];

  static const _activities = [
    _ActivityItem(
      name: 'Phonological Awareness Training',
      category: 'Phonics',
      date: 'Feb 22, 2026',
      time: '2:30 PM',
      duration: '25 min',
      score: 85,
      improvement: '+8%',
      color: '#9B7BB3',
    ),
    _ActivityItem(
      name: 'Reading Comprehension Exercise',
      category: 'Reading',
      date: 'Feb 22, 2026',
      time: '11:00 AM',
      duration: '30 min',
      score: 72,
      improvement: '+3%',
      color: '#5B9BD5',
    ),
    _ActivityItem(
      name: 'Spelling Practice Module',
      category: 'Spelling',
      date: 'Feb 21, 2026',
      time: '3:15 PM',
      duration: '20 min',
      score: 78,
      improvement: '+5%',
      color: '#F97316',
    ),
    _ActivityItem(
      name: 'Writing Practice Session',
      category: 'Writing',
      date: 'Feb 20, 2026',
      time: '2:00 PM',
      duration: '35 min',
      score: 68,
      improvement: '+2%',
      color: '#10B981',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final user = authService.currentUser;
      if (user == null) return;

      _child = await childService.getChildByParentId(user.id);
      if (_child != null) {
        _summary = await dashboardDataService.getChildAssessmentSummary(_child!['id']);
      }
    } catch (e) {
      debugPrint('Error loading parent detailed data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _hexColor(String hex) {
    return Color(int.parse(hex.replaceFirst('#', 'FF'), radix: 16));
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF9F7),
      floatingActionButton: _buildFAB(),
      body: SafeArea(
        child: _isLoading 
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildHeader(),
                _buildTabBar(),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadData,
                    child: SingleChildScrollView(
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
                icon: const Icon(Icons.arrow_back,
                    size: 18, color: Color(0xFF6B7280)),
                label: const Text('Back',
                    style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF6B7280),
                        fontWeight: FontWeight.w500)),
                style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6)),
              ),
              const Spacer(),
              OutlinedButton.icon(
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Export',
                    style: TextStyle(fontSize: 13)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF6B7280),
                  side: const BorderSide(color: Color(0xFFD1D5DB)),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () {},
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                icon: const Icon(Icons.share_outlined, size: 16),
                label: const Text('Share', style: TextStyle(fontSize: 13)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF5B9BD5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
                onPressed: () {},
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(_child?['name'] ?? 'Alex Johnson',
              style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333))),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              Text(_child?['grade'] != null ? 'Grade ${_child!['grade']}' : 'No Grade',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF6B7280))),
              const Text('•',
                  style: TextStyle(
                      fontSize: 13, color: Color(0xFFD1D5DB))),
              Text(_child?['age'] != null ? '${_child!['age']} years old' : 'No Age',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF6B7280))),
              const Text('•',
                  style: TextStyle(
                      fontSize: 13, color: Color(0xFFD1D5DB))),
              const Text('Last active: Today',
                  style: TextStyle(
                      fontSize: 13, color: Color(0xFF6B7280))),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // TAB BAR
  // ─────────────────────────────────────────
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
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: active
                          ? const Color(0xFF5B9BD5)
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  _tabs[i],
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight:
                    active ? FontWeight.w700 : FontWeight.w500,
                    color: active
                        ? const Color(0xFF333333)
                        : const Color(0xFF6B7280),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // TAB CONTENT ROUTER
  // ─────────────────────────────────────────
  Widget _buildTabContent() {
    switch (_tabIndex) {
      case 0:
        return _buildOverview();
      case 1:
        return _buildAssessments();
      case 2:
        return _buildActivities();
      case 3:
        return _buildAIInsights();
      case 4:
        return _buildRecommendations();
      default:
        return const SizedBox();
    }
  }

  // ─────────────────────────────────────────
  // OVERVIEW TAB
  // ─────────────────────────────────────────
  Widget _buildOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Metric cards horizontal scroll
        SizedBox(
          height: 160,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _metricCard('Overall Progress', '78%', '+5.2%',
                  'vs last month', const Color(0xFF10B981)),
              _metricCard('Weekly Engagement', '6.8h', '+1.2h',
                  'time invested', const Color(0xFF5B9BD5)),
              _metricCard('Completion Rate', '92%', '+3%',
                  'activities completed', const Color(0xFFF97316)),
              _metricCard('Current Streak', '5 days', 'Active',
                  'best: 7 days', const Color(0xFF9B7BB3)),
            ],
          ),
        ),
        const SizedBox(height: 20),
        // Assessment scores card
        _assessmentScoresCard(),
        const SizedBox(height: 16),
        // Skill mastery
        _skillMasteryCard(),
        const SizedBox(height: 16),
        // Quick insights
        _quickInsightsCard(),
        const SizedBox(height: 16),
        // Recent sessions
        _recentSessionsCard(),
      ],
    );
  }

  Widget _metricCard(String label, String value, String change,
      String desc, Color color) {
    return Container(
      width: 200,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFCE7F3),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                        fontWeight: FontWeight.w500)),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.trending_up,
                        size: 11, color: Color(0xFF10B981)),
                    const SizedBox(width: 2),
                    Text(change,
                        style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF10B981))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(value,
              style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF111827))),
          const SizedBox(height: 2),
          Text(desc,
              style: const TextStyle(
                  fontSize: 11, color: Color(0xFF9CA3AF))),
        ],
      ),
    );
  }

  Widget _assessmentScoresCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Latest Assessment Scores',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF333333))),
          const SizedBox(height: 2),
          const Text('Recent assessment performance',
              style: TextStyle(
                  fontSize: 12, color: Color(0xFF6B7280))),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Concentric rings
              SizedBox(
                width: 180,
                height: 180,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(180, 180),
                      painter: _ConcentricRingsPainter(),
                    ),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                          color: Color(0xFFFEF3C7),
                          shape: BoxShape.circle),
                      child: const Center(
                          child: Text('⭐',
                              style: TextStyle(fontSize: 16))),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Legend
              Expanded(
                child: Column(
                  children: [
                    for (final a in _assessments)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          border: Border.all(
                              color: const Color(0xFFF3F4F6)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: _hexColor(a.color),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(a.name,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF333333))),
                            ),
                            Text('${a.score}%',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF333333))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _tabIndex = 1),
              child: const Text('View Full Report →',
                  style: TextStyle(
                      fontSize: 13,
                      color: Color(0xFF5B9BD5),
                      fontWeight: FontWeight.w500)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _skillMasteryCard() {
    final skills = [
      ('Phonological Awareness', 75, const Color(0xFF10B981)),
      ('Reading Comprehension', 68, const Color(0xFF5B9BD5)),
      ('Letter Formation', 82, const Color(0xFF9B7BB3)),
      ('Spelling', 62, const Color(0xFFF97316)),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Skill Mastery (Last 30 Days)',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF333333))),
          const SizedBox(height: 2),
          const Text('Current proficiency levels',
              style: TextStyle(
                  fontSize: 12, color: Color(0xFF6B7280))),
          const SizedBox(height: 16),
          for (final s in skills) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.$1,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF333333))),
                Text('${s.$2}%',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333))),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: s.$2 / 100,
                minHeight: 10,
                backgroundColor: const Color(0xFFE5E7EB),
                valueColor: AlwaysStoppedAnimation<Color>(s.$3),
              ),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Widget _quickInsightsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Quick Insights',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF111827))),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Icon(Icons.check_circle,
                    color: Color(0xFF10B981), size: 18),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Strong Progress',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF065F46))),
                      SizedBox(height: 4),
                      Text(
                          'Phonological awareness has improved significantly (+15% this month)',
                          style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF047857),
                              height: 1.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Icon(Icons.warning_amber_rounded,
                    color: Color(0xFFD97706), size: 18),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Needs Attention',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF92400E))),
                      SizedBox(height: 4),
                      Text(
                          'Spelling practice could benefit from additional focus',
                          style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFFB45309),
                              height: 1.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _recentSessionsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Recent Sessions',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF111827))),
                  Text('Latest learning activities',
                      style: TextStyle(
                          fontSize: 12, color: Color(0xFF6B7280))),
                ],
              ),
              TextButton.icon(
                onPressed: () => setState(() => _tabIndex = 2),
                icon: const Icon(Icons.arrow_outward,
                    size: 15, color: Color(0xFF5B9BD5)),
                label: const Text('View All',
                    style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF5B9BD5),
                        fontWeight: FontWeight.w500)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final s in _sessions) _sessionTile(s),
        ],
      ),
    );
  }

  Widget _sessionTile(_Session s) {
    final isExcellent = s.status == 'excellent';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEDE9FE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.activity,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF111827))),
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.calendar_today_outlined,
                size: 13, color: Color(0xFF6B7280)),
            const SizedBox(width: 4),
            Text(s.date,
                style: const TextStyle(
                    fontSize: 12, color: Color(0xFF6B7280))),
            const SizedBox(width: 12),
            const Icon(Icons.access_time,
                size: 13, color: Color(0xFF6B7280)),
            const SizedBox(width: 4),
            Text('${s.time} • ${s.duration}',
                style: const TextStyle(
                    fontSize: 12, color: Color(0xFF6B7280))),
          ]),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [
                Text('${s.score}%',
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF111827))),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(s.improvement,
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF10B981))),
                ),
              ]),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isExcellent
                      ? const Color(0xFFD1FAE5)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isExcellent ? 'Excellent' : 'Good',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isExcellent
                          ? const Color(0xFF065F46)
                          : const Color(0xFF92400E)),
                ),
              ),
            ],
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
        const Text('Assessment History',
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Color(0xFF111827))),
        const SizedBox(height: 4),
        const Text('Detailed records of all assessments and evaluations',
            style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
        const SizedBox(height: 20),
        for (final a in _assessments) ...[
          _assessmentCard(a),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _assessmentCard(_AssessmentItem a) {
    final color = _hexColor(a.color);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(a.icon,
                          style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 8),
                      Text(a.name,
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF111827))),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD1FAE5),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text('Completed',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF065F46))),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      const Icon(Icons.calendar_today_outlined,
                          size: 13, color: Color(0xFF6B7280)),
                      const SizedBox(width: 4),
                      Text(a.date,
                          style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF6B7280))),
                      const SizedBox(width: 12),
                      const Icon(Icons.access_time,
                          size: 13, color: Color(0xFF6B7280)),
                      const SizedBox(width: 4),
                      Text(a.duration,
                          style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF6B7280))),
                    ]),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${a.score}',
                      style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF111827))),
                  const Text('%',
                      style: TextStyle(
                          fontSize: 14, color: Color(0xFF6B7280))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: a.score / 100,
              minHeight: 8,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('STRENGTHS',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF6B7280))),
                    const SizedBox(height: 8),
                    for (final s in a.strengths)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(children: [
                          const Icon(Icons.check_circle,
                              size: 14,
                              color: Color(0xFF10B981)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(s,
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF111827))),
                          ),
                        ]),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('AREAS FOR IMPROVEMENT',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF6B7280))),
                    const SizedBox(height: 8),
                    for (final imp in a.improvements)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(children: [
                          const Icon(Icons.track_changes,
                              size: 14,
                              color: Color(0xFFF59E0B)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(imp,
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF111827))),
                          ),
                        ]),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // ACTIVITIES TAB
  // ─────────────────────────────────────────
  Widget _buildActivities() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Activity History',
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Color(0xFF111827))),
        const SizedBox(height: 4),
        const Text(
            'Complete log of all learning sessions and practice activities',
            style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
        const SizedBox(height: 20),
        for (final a in _activities) ...[
          _activityCard(a),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _activityCard(_ActivityItem a) {
    final color = _hexColor(a.color);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEFCE8),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.menu_book_outlined, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(a.name,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF111827))),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(a.category,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: color)),
                  ),
                ]),
                const SizedBox(height: 6),
                Text('${a.date} at ${a.time} • ${a.duration}',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF6B7280))),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${a.score}%',
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111827))),
              Row(children: [
                const Icon(Icons.trending_up,
                    size: 13, color: Color(0xFF10B981)),
                const SizedBox(width: 2),
                Text(a.improvement,
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF10B981))),
              ]),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // AI INSIGHTS TAB
  // ─────────────────────────────────────────
  Widget _buildAIInsights() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('AI-Powered Insights',
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Color(0xFF111827))),
        const SizedBox(height: 4),
        const Text(
            'Personalized analysis and recommendations based on learning patterns',
            style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
        const SizedBox(height: 20),
        // Learning pattern card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8F3),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2))
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.psychology,
                      color: Color(0xFF5B9BD5), size: 22),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Learning Pattern Analysis',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF111827))),
                    Text('AI-detected behavioral insights',
                        style: TextStyle(
                            fontSize: 12, color: Color(0xFF6B7280))),
                  ],
                ),
              ]),
              const SizedBox(height: 16),
              for (final insight in [
                (
                '🕐 Optimal Learning Time',
                'Alex performs 23% better during morning sessions (9-11 AM).'
                ),
                (
                '📊 Session Duration',
                'Engagement drops after 25 minutes. Short sessions yield best results.'
                ),
                (
                '🎯 Preferred Style',
                'Visual activities generate 35% higher engagement than text-only exercises.'
                ),
              ])
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(insight.$1,
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF111827))),
                      const SizedBox(height: 6),
                      Text(insight.$2,
                          style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF6B7280),
                              height: 1.5)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Progress prediction card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8F3),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2))
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.trending_up,
                      color: Color(0xFF10B981), size: 22),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Progress Prediction',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF111827))),
                    Text('Projected outcomes based on current trajectory',
                        style: TextStyle(
                            fontSize: 12, color: Color(0xFF6B7280))),
                  ],
                ),
              ]),
              const SizedBox(height: 16),
              for (final p in [
                ('Reading Fluency', 78, 85, 4),
                ('Spelling Accuracy', 72, 80, 5),
                ('Phonological Awareness', 85, 92, 3),
              ]) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(p.$1,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF111827))),
                    Row(children: [
                      Text('${p.$2}%',
                          style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF6B7280))),
                      const Icon(Icons.arrow_outward,
                          size: 14, color: Color(0xFF10B981)),
                      Text('${p.$3}%',
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF10B981))),
                    ]),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: p.$2 / 100,
                    minHeight: 8,
                    backgroundColor: const Color(0xFFE5E7EB),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF10B981)),
                  ),
                ),
                const SizedBox(height: 4),
                Text('Expected in ${p.$4} weeks',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF6B7280))),
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // RECOMMENDATIONS TAB
  // ─────────────────────────────────────────
  Widget _buildRecommendations() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Expert Recommendations',
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Color(0xFF111827))),
        const SizedBox(height: 4),
        const Text(
            "Curated guidance and resources to support your child's learning journey",
            style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
        const SizedBox(height: 20),
        // Recommended activities
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1F2),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2))
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Recommended Activities',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF111827))),
              const SizedBox(height: 12),
              for (final act in [
                (
                'Advanced Phonics Challenge',
                "Interactive phonics exercises designed for Alex's current skill level",
                '20-25 min',
                '95%',
                const Color(0xFF9B7BB3)
                ),
                (
                'Reading Comprehension Stories',
                'Age-appropriate stories with comprehension questions',
                '30 min',
                '92%',
                const Color(0xFF5B9BD5)
                ),
                (
                'Spelling Pattern Recognition',
                'Focus on common spelling patterns and word families',
                '15-20 min',
                '88%',
                const Color(0xFFF97316)
                ),
              ])
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: const Color(0xFFE5E7EB)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                            color: act.$5,
                            shape: BoxShape.circle),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                child: Text(act.$1,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF111827))),
                              ),
                              Container(
                                padding:
                                const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius:
                                  BorderRadius.circular(20),
                                ),
                                child: Text('${act.$4} Match',
                                    style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color:
                                        Color(0xFF10B981))),
                              ),
                            ]),
                            const SizedBox(height: 4),
                            Text(act.$2,
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6B7280))),
                            const SizedBox(height: 4),
                            Row(children: [
                              const Icon(Icons.access_time,
                                  size: 12,
                                  color: Color(0xFF9CA3AF)),
                              const SizedBox(width: 4),
                              Text(act.$3,
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF9CA3AF))),
                            ]),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {},
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                          const Color(0xFF5B9BD5),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                              BorderRadius.circular(8)),
                          elevation: 0,
                          textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500),
                        ),
                        child: const Text('Start'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Tips for parents
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tips for Parents',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF111827))),
              const SizedBox(height: 8),
              for (final (i, tip) in [
                ('📚', 'Create a Reading Routine',
                'Set aside 15 minutes daily for reading together.'),
                ('✋', 'Use Multi-Sensory Learning',
                'Incorporate tactile activities like tracing letters.'),
                ('🎉', 'Celebrate Small Wins',
                'Acknowledge every achievement to build confidence.'),
                ('🎮', 'Make Learning Fun',
                'Use games and interactive activities.'),
              ].indexed) ...[
                if (i > 0)
                  const Divider(height: 1, color: Color(0xFFE5E7EB)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tip.$1,
                          style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            Text(tip.$2,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF111827))),
                            const SizedBox(height: 4),
                            Text(tip.$3,
                                style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF6B7280),
                                    height: 1.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // FAB
  // ─────────────────────────────────────────
  Widget _buildFAB() {
    return FloatingActionButton(
      onPressed: () {},
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFA855F7), Color(0xFFEC4899)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
                color: const Color(0xFFA855F7).withOpacity(0.4),
                blurRadius: 12,
                offset: const Offset(0, 4))
          ],
        ),
        child: const Icon(Icons.auto_awesome,
            color: Colors.white, size: 26),
      ),
    );
  }
}