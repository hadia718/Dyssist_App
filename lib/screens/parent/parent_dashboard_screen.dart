import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import '../../theme/app_theme.dart';
import '../../app_router.dart';
import '../shared/ai_assistant_popup.dart';
import '../shared/notification_screen.dart';
import '../shared/profile_screen.dart';
import '../shared/settings_screen.dart';
import '../../widgets/assignments_detail_view.dart';
<<<<<<< Updated upstream
import '../../services/child_service.dart';
import '../../services/dashboard_data_service.dart';
import '../../services/auth_service.dart';
=======
import '../../services/dashboard_data_service.dart';
import '../../services/supabase_client.dart';
import '../../services/auth_service.dart';
import 'package:intl/intl.dart';
>>>>>>> Stashed changes
// ─────────────────────────────────────────
// Data models
// ─────────────────────────────────────────
class _SkillPoint {
  final String day;
  final double performance;
  final double practice;
  const _SkillPoint(this.day, this.performance, this.practice);
}

class _ActivityTime {
  final String name;
  final double time;
  final double total;
  final Color color;
  const _ActivityTime(this.name, this.time, this.total, this.color);
}

class _Assessment {
  final String name;
  final int progress;
  final String date;
  final String status;
  final int aiScore;
  final int aiMaxScore;
  final String timeSpent;
  const _Assessment({
    required this.name,
    required this.progress,
    required this.date,
    required this.status,
    required this.aiScore,
    required this.aiMaxScore,
    required this.timeSpent,
  });
}

class _Achievement {
  final String name;
  final String date;
  final String icon;
  const _Achievement(this.name, this.date, this.icon);
}

// ─────────────────────────────────────────
// Circular progress painter
// ─────────────────────────────────────────
class _RingPainter extends CustomPainter {
  final double progress;   // 0.0 – 1.0  (green arc)
  final double remaining;  // 0.0 – 1.0  (blue arc)

  _RingPainter({required this.progress, required this.remaining});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = (size.width / 2) - 10;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;

    // Track
    stroke.color = const Color(0xFFE5E7EB);
    canvas.drawArc(rect, 0, 2 * math.pi, false, stroke);

    // Green arc (progress)
    stroke.color = const Color(0xFF10B981);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, stroke);

    // Blue arc (remaining, starts after green)
    stroke.color = const Color(0xFF4A90E2);
    canvas.drawArc(
      rect,
      -math.pi / 2 + 2 * math.pi * progress,
      2 * math.pi * remaining,
      false,
      stroke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.remaining != remaining;
}

// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class ParentDashboardScreen extends StatefulWidget {
  const ParentDashboardScreen({super.key});

  @override
  State<ParentDashboardScreen> createState() => _ParentDashboardScreenState();
}

class _ParentDashboardScreenState extends State<ParentDashboardScreen>
    with SingleTickerProviderStateMixin {
  // state
  String _selectedWeek = 'Week 01';
  String _selectedMonth = 'February';
  String _selectedYear = '2026';
  bool _showAchievements = false;
  int _unreadNotifications = 3;
  bool _isLoading = true;
<<<<<<< Updated upstream
  Map<String, dynamic>? _summary;
  Map<String, dynamic>? _child;
=======
  Map<String, dynamic>? _child;
  List<_Assessment> _realAssessments = [];
>>>>>>> Stashed changes

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  // static data
  static const _skillsData = [
    _SkillPoint('Mon', 68, 28),
    _SkillPoint('Tue', 72, 38),
    _SkillPoint('Wed', 70, 48),
    _SkillPoint('Thu', 78, 42),
    _SkillPoint('Fri', 82, 55),
    _SkillPoint('Sat', 75, 62),
    _SkillPoint('Sun', 85, 50),
  ];

  static const _activityTimeData = [
    _ActivityTime('Letter Tracing', 1.8, 2.5, Color(0xFF5B9BD5)),
    _ActivityTime('Phonics Games', 1.2, 1.2, Color(0xFF9B7BB3)),
    _ActivityTime('Reading Practice', 0.5, 0.5, Color(0xFF10B981)),
  ];

  static const _assessments = [
    _Assessment(
      name: 'Letter Recognition Practice',
      progress: 65,
      date: 'Today',
      status: 'In Progress',
      aiScore: 8,
      aiMaxScore: 10,
      timeSpent: '15 min',
    ),
    _Assessment(
      name: 'Phonics Sound Blending',
      progress: 85,
      date: 'Today',
      status: 'In Progress',
      aiScore: 9,
      aiMaxScore: 10,
      timeSpent: '22 min',
    ),
    _Assessment(
      name: 'Reading Comprehension',
      progress: 42,
      date: 'Today',
      status: 'In Progress',
      aiScore: 6,
      aiMaxScore: 10,
      timeSpent: '18 min',
    ),
  ];

  static const _achievements = [
    _Achievement('Bronze Reader Badge', 'Yesterday', '🥉'),
    _Achievement('Perfect Week Streak', '2 days ago', '🔥'),
    _Achievement('Spelling Master', '3 days ago', '🌟'),
  ];

  static const _weeks = ['Week 01', 'Week 02', 'Week 03', 'Week 04', 'All Weeks'];
  static const _months = [
    'January','February','March','April','May','June',
    'July','August','September','October','November','December'
  ];
  static const _years = ['2024', '2025', '2026', '2027'];

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
<<<<<<< Updated upstream
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final user = authService.currentUser;
      if (user == null) return;

      // Get child
      _child = await childService.getChildByParentId(user.id);
      if (_child != null) {
        _summary = await dashboardDataService.getChildAssessmentSummary(_child!['id']);
      }
    } catch (e) {
      debugPrint('Error loading parent dashboard data: $e');
    } finally {
=======
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final user = authService.currentUser;
      debugPrint('Dashboard: Current user ID: ${user?.id}');
      if (user == null) return;

      // 1. Get the child
      final childData = await supabase
          .from('children')
          .select()
          .eq('parent_id', user.id)
          .limit(1)
          .maybeSingle();

      debugPrint('Dashboard: Child data: $childData');
      if (childData == null) {
        debugPrint('Dashboard: No child found for parent ${user.id}');
        setState(() => _isLoading = false);
        return;
      }

      _child = childData;

      // 2. Get assessment summary
      final summary = await dashboardDataService.getChildAssessmentSummary(childData['id']);
      debugPrint('Dashboard: Raw summary keys: ${summary.keys}');
      debugPrint('Dashboard: Raw phonics: ${summary['phonics']}');
      debugPrint('Dashboard: Raw ran: ${summary['ran']}');

      // 3. Map to UI models
      final List<_Assessment> assessments = [];

      // Phonics
      if (summary['phonics'] != null) {
        final p = summary['phonics'];
        final rawDate = p['created_at'] ?? p['completed_at'];
        final date = rawDate != null 
            ? DateFormat('MMM d').format(DateTime.parse(rawDate))
            : 'Recently';
        double durationS = ((p['session_duration_ms'] as num?)?.toDouble() ?? 0) / 1000;
        if (durationS == 0 && p['created_at'] != null && p['completed_at'] != null) {
          final start = DateTime.tryParse(p['created_at']);
          final end = DateTime.tryParse(p['completed_at']);
          if (start != null && end != null) {
            durationS = end.difference(start).inSeconds.toDouble();
          }
        }
        
        assessments.add(_Assessment(
          name: 'Letter & Word Fun',
          progress: (p['accuracy_percent'] as num?)?.toInt() ?? 0,
          date: date,
          status: 'Completed',
          aiScore: (p['correct_answers'] as num?)?.toInt() ?? 0,
          aiMaxScore: (p['total_questions'] as num?)?.toInt() ?? 1,
          timeSpent: durationS > 60 
            ? '${(durationS / 60).toStringAsFixed(1)} min'
            : durationS > 0 ? '${durationS.toStringAsFixed(1)}s' : '< 1s',
        ));

      }

      // RAN
      if (summary['ran'] != null) {
        final r = summary['ran'];
        final rawDate = r['created_at'] ?? r['completed_at'];
        final date = rawDate != null 
            ? DateFormat('MMM d').format(DateTime.parse(rawDate))
            : 'Recently';
        final timeS = (r['naming_time_s'] as num?)?.toDouble() ?? 0;

        assessments.add(_Assessment(
          name: 'Quick Naming',
          progress: (r['ran_score'] as num?)?.toInt() ?? 0,
          date: date,
          status: 'Completed',
          aiScore: (r['accuracy_count'] as num?)?.toInt() ?? 0,
          aiMaxScore: 5,
          timeSpent: timeS > 0 ? '${timeS.toStringAsFixed(1)}s' : '< 1s',
        ));

      }

      // Sound Games
      if (summary['sound_game'] != null) {
        final s = summary['sound_game'];
        final dateStr = s['completed_at'] ?? s['created_at'] ?? DateTime.now().toIso8601String();
        final date = dateStr != null 
            ? DateFormat('MMM d').format(DateTime.parse(dateStr))
            : 'Recently';
        double durationS = ((s['session_duration_ms'] as num?)?.toDouble() ?? 0) / 1000;
        if (durationS == 0 && s['created_at'] != null && s['completed_at'] != null) {
          final start = DateTime.tryParse(s['created_at']);
          final end = DateTime.tryParse(s['completed_at']);
          if (start != null && end != null) {
            durationS = end.difference(start).inSeconds.toDouble();
          }
        }

        assessments.add(_Assessment(
          name: 'Sound Games',
          progress: (s['total_score'] as num?)?.toInt() ?? 0,
          date: date,
          status: 'Completed',
          aiScore: (s['total_score'] as num?)?.toInt() ?? 0,
          aiMaxScore: 100,
          timeSpent: durationS > 60 
            ? '${(durationS / 60).toStringAsFixed(1)} min'
            : durationS > 0 ? '${durationS.toStringAsFixed(1)}s' : '< 1s',
        ));

      }

      // Writing
      if (summary['writing'] != null) {
        final w = summary['writing'];
        final rawDate = w['created_at'];
        final date = rawDate != null 
            ? DateFormat('MMM d').format(DateTime.parse(rawDate))
            : 'Recently';
        final durationS = (w['time_spent_seconds'] as num?)?.toDouble() ?? 0;

        assessments.add(_Assessment(
          name: 'Writing Quest',
          progress: w['risk_level'] == 'Low Risk' ? 100 : 50,
          date: date,
          status: 'Completed',
          aiScore: (w['final_score'] as num?)?.toInt() ?? 0,
          aiMaxScore: 100,
          timeSpent: durationS > 60 
            ? '${(durationS / 60).toStringAsFixed(1)} min'
            : durationS > 0 ? '${durationS.toStringAsFixed(1)}s' : '< 1s',
        ));

      }

      if (mounted) {
        setState(() {
          _realAssessments = assessments;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Dashboard fetch error: $e');
>>>>>>> Stashed changes
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

// ── navigation ──
  void _goNotifications() =>
      Navigator.pushNamed(context, AppRoutes.notifications);
  void _goChildDetail() =>
      Navigator.pushNamed(context, AppRoutes.parentDashboardDetail);
  void _goTeacherChat() =>
      Navigator.pushNamed(context, AppRoutes.teacherDirectory);
  void _goAssignments() =>
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AssignmentsDetailView(
            onBack: () => Navigator.pop(context),
          ),
        ),
      );
  void _goActivitiesReport() =>
      Navigator.pushNamed(context, AppRoutes.activitiesReport);
  void _goSideNav() =>
      Navigator.pushNamed(context, AppRoutes.parentSideNav);

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      floatingActionButton: _buildFAB(),
      body: SafeArea(
<<<<<<< Updated upstream
        child: _isLoading 
          ? const Center(child: CircularProgressIndicator())
          : FadeTransition(
              opacity: _fadeAnim,
              child: RefreshIndicator(
                onRefresh: _loadData,
                child: SingleChildScrollView(
=======
        child: FadeTransition(
          opacity: _fadeAnim,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
>>>>>>> Stashed changes
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 20),
                      _buildPeriodRow(),
                      const SizedBox(height: 20),
                      _buildPracticeCard(),
                      const SizedBox(height: 16),
                      _buildTimeSpentCard(),
                      const SizedBox(height: 16),
                      _buildStrengthsRow(),
                      const SizedBox(height: 16),
                      _buildMilestoneCard(),
                      const SizedBox(height: 16),
                      _buildAssignmentsCard(),
                    ],
                  ),
                ),
<<<<<<< Updated upstream
              ),
            ),
=======
        ),
>>>>>>> Stashed changes
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader() {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.menu, size: 26, color: Color(0xFF333333)),
          onPressed: _goSideNav,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
        const SizedBox(width: 6),
        CircleAvatar(
          radius: 18,
          backgroundColor: const Color(0xFF4A90E2),
          child: const Text('P',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14)),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Parent Dashboard',
                  style: TextStyle(fontSize: 10, color: Color(0xFF6B7280))),
              Text('Dyssist',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF333333))),
            ],
          ),
        ),
        // Bell
        Stack(
          children: [
            IconButton(
              icon: const Icon(Icons.notifications_outlined,
                  color: Color(0xFF333333), size: 22),
              onPressed: _goNotifications,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            if (_unreadNotifications > 0)
              Positioned(
                right: 2,
                top: 2,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                      color: Color(0xFFEF4444), shape: BoxShape.circle),
                ),
              ),
          ],
        ),
        const SizedBox(width: 4),
        // Icon-only buttons to save space
        _headerIconBtn(Icons.visibility_outlined, _goChildDetail),
        const SizedBox(width: 4),
        _headerIconBtn(Icons.message_outlined, _goTeacherChat,
            color: const Color(0xFF5B9BD5)),
      ],
    );
  }

  Widget _headerIconBtn(IconData icon, VoidCallback onTap, {Color? color}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color ?? Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Icon(icon,
            size: 18, color: color != null ? Colors.white : const Color(0xFF333333)),
      ),
    );
  }

  // ─────────────────────────────────────────
  // PERIOD DROPDOWNS
  // ─────────────────────────────────────────
  Widget _buildPeriodRow() {
    return Row(
      children: [
        Expanded(
            child: _dropdown(
                label: 'Week',
                value: _selectedWeek,
                items: _weeks,
                onChanged: (v) => setState(() => _selectedWeek = v))),
        const SizedBox(width: 10),
        Expanded(
            child: _dropdown(
                label: 'Month',
                value: _selectedMonth,
                items: _months,
                onChanged: (v) => setState(() => _selectedMonth = v))),
        const SizedBox(width: 10),
        Expanded(
            child: _dropdown(
                label: 'Year',
                value: _selectedYear,
                items: _years,
                onChanged: (v) => setState(() => _selectedYear = v))),
      ],
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280))),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 1))
            ],
          ),
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            underline: const SizedBox(),
            icon: const Icon(Icons.keyboard_arrow_down,
                color: Color(0xFF6B7280), size: 18),
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF333333)),
            items: items
                .map((i) => DropdownMenuItem(
                value: i,
                child: Text(i,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: i == value
                            ? FontWeight.w700
                            : FontWeight.w400))))
                .toList(),
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // PRACTICE vs PERFORMANCE CARD
  // ─────────────────────────────────────────
  Widget _buildPracticeCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.07),
              blurRadius: 16,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.show_chart, color: Color(0xFF3B82F6), size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Practice vs. Performance',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF333333))),
                    Text(
                        'Daily time spent vs. average score on activities & assignments',
                        style: TextStyle(
                            fontSize: 11, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              TextButton(
                onPressed: _goChildDetail,
                child: const Text('View Details →',
                    style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF5B9BD5),
                        fontWeight: FontWeight.w500)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(height: 220, child: _buildLineChart()),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _legendDot(const Color(0xFF6366F1), 'Avg. Activity Score (%)'),
              const SizedBox(width: 20),
              _legendDot(const Color(0xFFF97316), 'Time Spent (mins)'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      children: [
        Container(
            width: 10,
            height: 10,
            decoration:
            BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
      ],
    );
  }

  Widget _buildLineChart() {
    // Manual line chart using CustomPaint
    return CustomPaint(
      painter: _LineChartPainter(data: _skillsData),
      child: const SizedBox.expand(),
    );
  }

  // ─────────────────────────────────────────
  // TIME SPENT CARD
  // ─────────────────────────────────────────
  Widget _buildTimeSpentCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F8F5),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.07),
              blurRadius: 16,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.access_time, color: Color(0xFF10B981), size: 20),
              SizedBox(width: 8),
              Text('Time Spent by Activity Type',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333))),
            ],
          ),
          const SizedBox(height: 16),
          ..._activityTimeData.map((a) => _activityBar(a)),
          const SizedBox(height: 8),
          const Text('Memory Games',
              style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
          const SizedBox(height: 4),
          const Text('6.8 hours this week',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333))),
        ],
      ),
    );
  }

  Widget _activityBar(_ActivityTime a) {
    final pct = a.total > 0 ? a.time / a.total : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${a.name}: ${a.time} hours',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF4A5568))),
              Text('${a.total} hours',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280))),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 28,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: AlwaysStoppedAnimation<Color>(a.color),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // STRENGTHS + NEEDS ATTENTION
  // ─────────────────────────────────────────
  Widget _buildStrengthsRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _strengthsCard()),
        const SizedBox(width: 12),
        Expanded(child: _needsCard()),
      ],
    );
  }

  Widget _strengthsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F8F5),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 12,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: const [
            Icon(Icons.auto_awesome, color: Color(0xFF10B981), size: 18),
            SizedBox(width: 6),
            Text('Strengths',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333))),
          ]),
          const SizedBox(height: 12),
          _bulletCheck(
              'Excellent Phonological Awareness in initial sounds.',
              const Color(0xFF10B981),
              isCheck: true),
          const SizedBox(height: 8),
          _bulletCheck(
              'High engagement in Phonics Games (1.2h this week).',
              const Color(0xFF10B981),
              isCheck: true),
        ],
      ),
    );
  }

  Widget _needsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3E8),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 12,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.track_changes, color: Color(0xFFF97316), size: 18),
            const SizedBox(width: 6),
            const Expanded(
              child: Text('Needs Attention',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333))),
            ),
          ]),
          const SizedBox(height: 12),
          _bulletCheck(
              'Letter Formation: Reversing "b" and "d" in handwriting.',
              const Color(0xFFF97316),
              isCheck: false),
          const SizedBox(height: 8),
          _bulletCheck(
              'Reading Fluency: Struggling with multi-syllabic words.',
              const Color(0xFFF97316),
              isCheck: false),
        ],
      ),
    );
  }

  Widget _bulletCheck(String text, Color color, {required bool isCheck}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        isCheck
            ? Icon(Icons.check_circle, color: color, size: 18)
            : Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(top: 5),
          decoration:
          BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF4A5568),
                  height: 1.5)),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // NEXT MILESTONE CARD
  // ─────────────────────────────────────────
  Widget _buildMilestoneCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFEDE9FE),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.07),
              blurRadius: 16,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        children: [
          Row(
            children: const [
              Icon(Icons.emoji_events, color: Color(0xFF9B7BB3), size: 20),
              SizedBox(width: 8),
              Text('Next Milestone',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333))),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: 128,
            height: 128,
            child: Stack(
              children: [
                CustomPaint(
                  size: const Size(128, 128),
                  painter: _RingPainter(progress: 0.80, remaining: 0.20),
                ),
                Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                        color: Color(0xFFF97316), shape: BoxShape.circle),
                    child: const Icon(Icons.star,
                        color: Colors.white, size: 30),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '8/10 activities to unlock\n"Bronze Reader" badge',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 14,
                color: Color(0xFF4A5568),
                height: 1.6),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // ASSIGNMENTS / ACHIEVEMENTS CARD
  // ─────────────────────────────────────────
  Widget _buildAssignmentsCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3E8),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.07),
              blurRadius: 16,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row with toggle
          Row(
            children: [
              Icon(
                _showAchievements
                    ? Icons.emoji_events
                    : Icons.description_outlined,
                color: const Color(0xFFF97316),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _showAchievements
                      ? 'Recent Achievements'
                      : "Today's Assignments 📘",
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333)),
                ),
              ),
              Switch(
                value: _showAchievements,
                onChanged: (v) => setState(() => _showAchievements = v),
                activeColor: const Color(0xFFF97316),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!_showAchievements) ...[
<<<<<<< Updated upstream
            if (_summary != null && _summary!.values.any((v) => v != null)) 
              ..._summary!.entries.where((e) => e.value != null).map((e) {
                final val = e.value as Map<String, dynamic>;
                String name = 'Assessment';
                int score = 0;
                int maxScore = 10;
                
                if (e.key == 'sound_game') {
                  name = 'Sound Game';
                  score = (val['total_score'] as num? ?? 0).toInt();
                } else if (e.key == 'writing') {
                  name = 'Writing Assessment';
                  score = (val['risk_score'] as num? ?? 0).toInt();
                } else if (e.key == 'phonics') {
                  name = 'Phonics Quiz';
                  score = (val['score'] as num? ?? 0).toInt();
                  maxScore = (val['total_questions'] as num? ?? 10).toInt();
                } else if (e.key == 'ran') {
                  name = 'Quick Naming (RAN)';
                  score = (val['total_time'] as num? ?? 0).toInt();
                  maxScore = 60; // Just for visualization
                }

                return _assessmentTile(_Assessment(
                  name: name,
                  progress: (score / maxScore * 100).clamp(0, 100).toInt(),
                  date: 'Recent',
                  status: 'Completed',
                  aiScore: score,
                  aiMaxScore: maxScore,
                  timeSpent: 'N/A',
                ));
              })
            else
              ..._assessments.map((a) => _assessmentTile(a)),
=======
            if (_realAssessments.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                    child: Text('No assessments completed yet',
                        style: TextStyle(color: Colors.grey))),
              )
            else
              ..._realAssessments.take(3).map((a) => _assessmentTile(a)),
>>>>>>> Stashed changes
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: _goAssignments,
                child: const Text('View All Assignments →',
                    style: TextStyle(
                        fontSize: 15,
                        color: Color(0xFF5B9BD5),
                        fontWeight: FontWeight.w500)),
              ),
            ),
          ] else ...[
            ..._achievements.map((a) => _achievementTile(a)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: _goActivitiesReport,
                child: const Text('View All Activities →',
                    style: TextStyle(
                        fontSize: 15,
                        color: Color(0xFF5B9BD5),
                        fontWeight: FontWeight.w500)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _assessmentTile(_Assessment a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(a.name,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2D3748))),
              ),
              Text('${a.progress}%',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF5B9BD5))),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: a.progress / 100,
              minHeight: 10,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF5B9BD5)),
            ),
          ),
          const SizedBox(height: 8),
          Text('AI Score: ${a.aiScore}/${a.aiMaxScore}',
              style: const TextStyle(
                  fontSize: 12, color: Color(0xFF6B7280))),
          const SizedBox(height: 2),
          Text('Time: ${a.timeSpent}',
              style: const TextStyle(
                  fontSize: 12, color: Color(0xFF6B7280))),
        ],
      ),
    );
  }

  Widget _achievementTile(_Achievement a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Text(a.icon, style: const TextStyle(fontSize: 28)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.name,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333))),
                Text(a.date,
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF6B7280))),
              ],
            ),
          ),
          const Icon(Icons.emoji_events,
              color: Color(0xFFF97316), size: 22),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // FAB
  // ─────────────────────────────────────────
  Widget _buildFAB() {
    return FloatingActionButton(
      onPressed: () => AIAssistantPopup.show(context),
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
        child: const Icon(Icons.auto_awesome, color: Colors.white, size: 26),
      ),
    );
  }
}

// ─────────────────────────────────────────
// Line chart painter
// ─────────────────────────────────────────
class _LineChartPainter extends CustomPainter {
  final List<_SkillPoint> data;
  _LineChartPainter({required this.data});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    const double padL = 40, padR = 16, padT = 10, padB = 40;
    final chartW = size.width - padL - padR;
    final chartH = size.height - padT - padB;

    // Grid + axes
    final gridPaint = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final y = padT + chartH - (i / 4) * chartH;
      canvas.drawLine(
          Offset(padL, y), Offset(padL + chartW, y), gridPaint);
      final tp = _tp('${(i * 25)}%', 10, const Color(0xFF9CA3AF));
      tp.paint(canvas, Offset(padL - tp.width - 4, y - tp.height / 2));
    }

    final n = data.length;
    Offset point(int i, double val) {
      final x = padL + (i / (n - 1)) * chartW;
      final y = padT + chartH - (val / 100) * chartH;
      return Offset(x, y);
    }

    // X labels
    for (int i = 0; i < n; i++) {
      final tp = _tp(data[i].day, 10, const Color(0xFF9CA3AF));
      final pt = point(i, 0);
      tp.paint(canvas,
          Offset(pt.dx - tp.width / 2, size.height - padB + 6));
    }

    void drawLine(List<Offset> pts, Color color, bool dashed) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      if (!dashed) {
        final path = Path()..moveTo(pts[0].dx, pts[0].dy);
        for (int i = 1; i < pts.length; i++) {
          path.lineTo(pts[i].dx, pts[i].dy);
        }
        canvas.drawPath(path, paint);
      } else {
        for (int i = 0; i < pts.length - 1; i++) {
          final dx = pts[i + 1].dx - pts[i].dx;
          final dy = pts[i + 1].dy - pts[i].dy;
          final len = math.sqrt(dx * dx + dy * dy);
          final steps = (len / 8).ceil();
          for (int s = 0; s < steps; s += 2) {
            final t0 = s / steps;
            final t1 = math.min((s + 1) / steps, 1.0);
            canvas.drawLine(
              Offset(pts[i].dx + dx * t0, pts[i].dy + dy * t0),
              Offset(pts[i].dx + dx * t1, pts[i].dy + dy * t1),
              paint,
            );
          }
        }
      }

      // Dots
      final dot = Paint()..color = color..style = PaintingStyle.fill;
      for (final pt in pts) {
        canvas.drawCircle(pt, 5, dot);
      }
    }

    final perfPts = List.generate(n, (i) => point(i, data[i].performance));
    final pracPts = List.generate(n, (i) => point(i, data[i].practice));

    drawLine(pracPts, const Color(0xFFF97316), true);
    drawLine(perfPts, const Color(0xFF6366F1), false);
  }

  TextPainter _tp(String text, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(fontSize: size, color: color)),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    return tp;
  }

  @override
  bool shouldRepaint(_LineChartPainter old) => false;
}