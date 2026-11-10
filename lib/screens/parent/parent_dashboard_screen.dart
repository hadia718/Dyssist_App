import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:intl/intl.dart';
import '../../theme/app_theme.dart';
import '../../app_router.dart';
import '../shared/ai_assistant_popup.dart';
import '../shared/notification_screen.dart';
import '../shared/profile_screen.dart';
import '../shared/settings_screen.dart';
import '../../widgets/assignments_detail_view.dart';
import '../../services/dashboard_data_service.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';
import '../../providers/accessibility_provider.dart';
import '../../services/child_service.dart';
import '../../services/parent_dashboard_service.dart';
import '../../services/parent_profile_service.dart';
import '../../services/teacher_assignment_service.dart';

import '../../theme/themed_colors.dart';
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
  final int? aiScore;
  final int aiMaxScore;
  final String timeSpent;
  final String? note;
  const _Assessment({
    required this.name,
    required this.progress,
    required this.date,
    required this.status,
    required this.aiScore,
    required this.aiMaxScore,
    required this.timeSpent,
    this.note,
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
  final double progress;  // 0.0 – 1.0  (green arc)
  final double remaining; // 0.0 – 1.0  (blue arc)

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
    stroke.color = ThemedColors.bg(const Color(0xFFE5E7EB));
    canvas.drawArc(rect, 0, 2 * math.pi, false, stroke);

    // Green arc (progress)
    stroke.color = ThemedColors.bg(const Color(0xFF10B981));
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, stroke);

    // Blue arc (remaining, starts after green)
    stroke.color = ThemedColors.bg(const Color(0xFF4A90E2));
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
  late String _selectedWeek;
  late String _selectedMonth;
  late String _selectedYear;
  bool _showAchievements = false;
  int _unreadNotifications = 0;
  bool _isLoading = true;
  Map<String, dynamic>? _child;
  List<_Assessment> _realAssessments = [];
  List<TeacherAssignment> _assignments = [];
  String? _assignmentsError;
  List<_SkillPoint> _skillsData = const [];
  List<_ActivityTime> _activityTimeData = const [];
  List<_Achievement> _achievements = const [];
  List<String> _strengths = const [];
  List<String> _needsAttention = const [];
  ParentMilestone _milestone = const ParentMilestone(title: 'Start Learning', detail: 'Complete activities to begin progress tracking', progress: 0);
  double _totalHours = 0;

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  // Dashboard data is loaded from Supabase through ParentDashboardService.
  static const _weeks = ['Week 01', 'Week 02', 'Week 03', 'Week 04', 'All Weeks'];
  static const _months = [
    'January','February','March','April','May','June',
    'July','August','September','October','November','December'
  ];
  static const _years = ['2024', '2025', '2026', '2027'];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateFormat('MMMM').format(now);
    _selectedYear = now.year.toString();
    final weekNumber = (((now.day - 1) ~/ 7) + 1).clamp(1, 4);
    _selectedWeek = 'Week ${weekNumber.toString().padLeft(2, '0')}';
    WidgetsBinding.instance.addPostFrameCallback(
            (_) => AccessibilityProvider.instance.enterAdultMode());
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
    ParentProfileService.load(); // fills ParentProfileService.avatarUrl
    _fetchData();
  }

  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final user = authService.currentUser;
      if (user == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final childData = await ParentDashboardService.resolveChild();
      if (childData == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      _child = childData;

      final month = DateFormat('MMMM').parse(_selectedMonth).month;
      final year = int.tryParse(_selectedYear) ?? DateTime.now().year;
      final range = ParentDashboardService.period(
        year: year,
        month: month,
        week: _selectedWeek,
      );
      final overviewFuture = ParentDashboardService.fetch(
        childId: childData['id'].toString(),
        start: range.start,
        end: range.end,
      );

      // Real teacher assignments (pending + done) for the tracker card.
      // A failure shows an error on the card instead of a fake empty list.
      List<TeacherAssignment> assignments = [];
      String? assignmentsError;
      try {
        assignments = await TeacherAssignmentService.allForChild(childData['id'].toString());
      } catch (e) {
        assignmentsError = e.toString().replaceFirst('Exception: ', '');
      }

      final summary = await dashboardDataService.getChildAssessmentSummary(childData['id']);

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
          progress: ((w['final_score'] as num?)?.toInt() ?? 0).clamp(0, 100),
          date: date,
          status: 'Completed',
          note: w['risk_level']?.toString(),
          aiScore: (w['final_score'] as num?)?.toInt(),
          aiMaxScore: 100,
          timeSpent: durationS > 60
              ? '${(durationS / 60).toStringAsFixed(1)} min'
              : durationS > 0 ? '${durationS.toStringAsFixed(1)}s' : '< 1s',
        ));
      }

      final overview = await overviewFuture;
      if (mounted) {
        setState(() {
          _realAssessments = assessments;
          _assignments = assignments;
          _assignmentsError = assignmentsError;
          _skillsData = [for (final p in overview.chart) _SkillPoint(p.label, p.performance, p.practiceMinutes)];
          _activityTimeData = [
            for (var i = 0; i < overview.activityTimes.length; i++)
              _ActivityTime(
                overview.activityTimes[i].name,
                overview.activityTimes[i].hours,
                overview.activityTimes[i].totalHours,
                const [Color(0xFF5B9BD5), Color(0xFF9B7BB3), Color(0xFF10B981)][i % 3],
              ),
          ];
          _achievements = [for (final a in overview.achievements) _Achievement(a.name, a.relativeDate, a.emoji)];
          _strengths = overview.strengths;
          _needsAttention = overview.needsAttention;
          _milestone = overview.milestone;
          _unreadNotifications = overview.unreadNotifications;
          _totalHours = overview.totalHours;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Dashboard fetch error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  void _goNotifications() {
    Navigator.pushNamed(context, AppRoutes.notifications).then((_) {
      if (mounted) _fetchData();
    });
  }
  void _goChildDetail() => Navigator.pushNamed(context, AppRoutes.parentDashboardDetail);
  void _goTeacherChat() => Navigator.pushNamed(context, AppRoutes.teacherDirectory);
  /// Opens the assignment tracker; with [assignmentId] it lands on that card.
  void _goAssignments([String? assignmentId]) {
    final child = _child ?? childService.currentChild;
    Navigator.pushNamed(context, AppRoutes.parentAssignments, arguments: {
      'childId': child?['id']?.toString(),
      'childName': child?['name']?.toString(),
      'assignmentId': assignmentId,
    }).then((_) {
      if (mounted) _fetchData();
    });
  }
  void _goActivitiesReport() => Navigator.pushNamed(context, AppRoutes.activitiesReport);
  void _goSideNav() => Navigator.pushNamed(context, AppRoutes.parentSideNav);

  Future<void> _handleSystemBack() async {
    final leave = await AppNav.confirm(
      context,
      title: 'Close Dyssist?',
      message: 'Do you want to close the app?',
      confirmLabel: 'Close app',
      cancelLabel: 'Stay',
    );
    if (leave && mounted) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleSystemBack();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF8FAFC)),
      floatingActionButton: _buildFAB(),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
            onRefresh: _fetchData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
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
                  const SizedBox(height: 16),
                  _buildAssessmentsCard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        IconButton(
          icon: Icon(Icons.menu, size: 26, color: ThemedColors.fg(const Color(0xFF333333))),
          onPressed: _goSideNav,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
        const SizedBox(width: 6),
        ValueListenableBuilder<String?>(
          valueListenable: ParentProfileService.avatarUrl,
          builder: (_, url, __) => CircleAvatar(
            radius: 18,
            backgroundColor: ThemedColors.bg(const Color(0xFF4A90E2)),
            backgroundImage: url != null ? NetworkImage(url) : null,
            child: url == null
                ? Text('P', style: TextStyle(color: ThemedColors.fg(Colors.white), fontWeight: FontWeight.bold, fontSize: 14))
                : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Parent Dashboard', style: TextStyle(fontSize: 10, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              Text('Dyssist', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
            ],
          ),
        ),
        Stack(
          children: [
            IconButton(
              icon: Icon(Icons.notifications_outlined, color: ThemedColors.fg(const Color(0xFF333333)), size: 22),
              onPressed: _goNotifications,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            if (_unreadNotifications > 0)
              Positioned(
                right: 2, top: 2,
                child: Container(width: 7, height: 7, decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEF4444)), shape: BoxShape.circle)),
              ),
          ],
        ),
        const SizedBox(width: 4),
        _headerIconBtn(Icons.visibility_outlined, _goChildDetail),
        const SizedBox(width: 4),
        _headerIconBtn(Icons.message_outlined, _goTeacherChat, color: ThemedColors.bg(const Color(0xFF5B9BD5))),
      ],
    );
  }

  Widget _headerIconBtn(IconData icon, VoidCallback onTap, {Color? color}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36, height: 36,
        decoration: BoxDecoration(
          color: color ?? ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
        ),
        child: Icon(icon, size: 18, color: color != null ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF333333))),
      ),
    );
  }

  Widget _buildPeriodRow() {
    return Row(
      children: [
        Expanded(child: _dropdown(label: 'Week', value: _selectedWeek, items: _weeks, onChanged: (v) { setState(() => _selectedWeek = v); _fetchData(); })),
        const SizedBox(width: 10),
        Expanded(child: _dropdown(label: 'Month', value: _selectedMonth, items: _months, onChanged: (v) { setState(() => _selectedMonth = v); _fetchData(); })),
        const SizedBox(width: 10),
        Expanded(child: _dropdown(label: 'Year', value: _selectedYear, items: _years, onChanged: (v) { setState(() => _selectedYear = v); _fetchData(); })),
      ],
    );
  }

  Widget _dropdown({required String label, required String value, required List<String> items, required ValueChanged<String> onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
            boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 1))],
          ),
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            underline: const SizedBox(),
            icon: Icon(Icons.keyboard_arrow_down, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 18),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))),
            items: items.map((i) => DropdownMenuItem(value: i, child: Text(i, style: TextStyle(fontSize: 13, fontWeight: i == value ? FontWeight.w700 : FontWeight.w400)))).toList(),
            onChanged: (v) { if (v != null) onChanged(v); },
          ),
        ),
      ],
    );
  }

  Widget _buildPracticeCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFEFF6FF)),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.07), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart, color: ThemedColors.fg(const Color(0xFF3B82F6)), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Practice vs. Performance', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                    Text('Daily time spent vs. average score', style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
                  ],
                ),
              ),
              TextButton(onPressed: _goChildDetail, child: Text('View Details →', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF5B9BD5)), fontWeight: FontWeight.w500))),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(height: 220, child: _skillsData.isEmpty ? const Center(child: Text('No completed activities in this period', style: TextStyle(color: Color(0xFF9CA3AF)))) : CustomPaint(painter: _LineChartPainter(data: _skillsData), child: const SizedBox.expand())),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 20,
            runSpacing: 8,
            children: [
              _legendDot(ThemedColors.bg(const Color(0xFF6366F1)), 'Avg. Activity Score (%)'),
              _legendDot(ThemedColors.bg(const Color(0xFFF97316)), 'Time Spent (mins)'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
      ],
    );
  }

  Widget _buildTimeSpentCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFE8F8F5)),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.07), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Icon(Icons.access_time, color: ThemedColors.fg(const Color(0xFF10B981)), size: 20), const SizedBox(width: 8), Expanded(child: Text('Time Spent by Activity Type', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))))]),
          const SizedBox(height: 16),
          if (_activityTimeData.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('No activity time in this period', style: TextStyle(color: Color(0xFF9CA3AF)))))
          else
            ..._activityTimeData.map((a) => _activityBar(a)),
          const SizedBox(height: 8),
          Text('${_totalHours.toStringAsFixed(1)} hours in selected period', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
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
              Expanded(child: Text('${a.name}: ${a.time.toStringAsFixed(1)} hours', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF4A5568))))),
              Text('${(pct * 100).round()}%', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: pct, minHeight: 28, backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)), valueColor: AlwaysStoppedAnimation<Color>(a.color)),
          ),
        ],
      ),
    );
  }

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
      decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE8F8F5)), borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 3))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Icon(Icons.auto_awesome, color: ThemedColors.fg(const Color(0xFF10B981)), size: 18), const SizedBox(width: 6), Expanded(child: Text('Strengths', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))))]),
          const SizedBox(height: 12),
          if (_strengths.isEmpty)
            Text('More practice is needed before a reliable strength is shown.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.5))
          else
            for (var i = 0; i < _strengths.length; i++) ...[
              _bulletCheck(_strengths[i], ThemedColors.bg(const Color(0xFF10B981)), isCheck: true),
              if (i != _strengths.length - 1) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _needsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFEF3E8)), borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 3))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Icon(Icons.track_changes, color: ThemedColors.fg(const Color(0xFFF97316)), size: 18), const SizedBox(width: 6), Expanded(child: Text('Needs Attention', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))))]),
          const SizedBox(height: 12),
          if (_needsAttention.isEmpty)
            Text('No reliable weak-skill signal yet.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.5))
          else
            for (var i = 0; i < _needsAttention.length; i++) ...[
              _bulletCheck(_needsAttention[i], ThemedColors.bg(const Color(0xFFF97316)), isCheck: false),
              if (i != _needsAttention.length - 1) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _bulletCheck(String text, Color color, {required bool isCheck}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        isCheck ? Icon(Icons.check_circle, color: color, size: 18) : Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 5), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF4A5568)), height: 1.5))),
      ],
    );
  }

  Widget _buildMilestoneCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEDE9FE)), borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.07), blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(
        children: [
          Row(children: [Icon(Icons.emoji_events, color: ThemedColors.fg(const Color(0xFF9B7BB3)), size: 20), const SizedBox(width: 8), Expanded(child: Text('Next Milestone', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))))]),
          const SizedBox(height: 20),
          SizedBox(width: 128, height: 128, child: Stack(children: [CustomPaint(size: const Size(128, 128), painter: _RingPainter(progress: _milestone.progress.clamp(0, 1).toDouble(), remaining: (1 - _milestone.progress).clamp(0, 1).toDouble())), Center(child: Container(width: 56, height: 56, decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF97316)), shape: BoxShape.circle), child: Icon(Icons.star, color: ThemedColors.fg(Colors.white), size: 30)))])),
          const SizedBox(height: 16),
          Text('${_milestone.title}\n${_milestone.detail}', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF4A5568)), height: 1.6)),
        ],
      ),
    );
  }

  /// Open work first (overdue, then soonest due), finished work after.
  List<TeacherAssignment> get _sortedAssignments {
    final list = [..._assignments];
    int rank(TeacherAssignment a) => a.isDone ? 2 : (a.isOverdue ? 0 : 1);
    list.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      if (!a.isDone) {
        final ad = a.dueDate ?? DateTime(2100), bd = b.dueDate ?? DateTime(2100);
        return ad.compareTo(bd);
      }
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  Widget _buildAssignmentsCard() {
    final open = _assignments.where((a) => !a.isDone).length;
    final overdue = _assignments.where((a) => a.isOverdue).length;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFEF3E8)), borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.07), blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Icon(_showAchievements ? Icons.emoji_events : Icons.description_outlined, color: ThemedColors.fg(const Color(0xFFF97316)), size: 20), const SizedBox(width: 8), Expanded(child: Text(_showAchievements ? 'Recent Achievements' : 'Assignments 📘', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))))), Switch(value: _showAchievements, onChanged: (v) => setState(() => _showAchievements = v), activeColor: ThemedColors.bg(const Color(0xFFF97316)))]),
          if (!_showAchievements && _assignments.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                open == 0 ? 'All caught up' : '$open to do${overdue > 0 ? ' · $overdue overdue' : ''}',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ThemedColors.fg(overdue > 0 ? const Color(0xFFEF4444) : const Color(0xFF6B7280))),
              ),
            ),
          const SizedBox(height: 12),
          if (!_showAchievements) ...[
            if (_assignmentsError != null)
              Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('Could not load assignments.\n$_assignmentsError', textAlign: TextAlign.center, style: TextStyle(color: ThemedColors.fg(Colors.grey)))))
            else if (_assignments.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('No assignments from the teacher yet', style: TextStyle(color: ThemedColors.fg(Colors.grey)))))
            else ..._sortedAssignments.take(3).map(_assignmentTile),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: TextButton(onPressed: () => _goAssignments(), child: Text('View All Assignments →', style: TextStyle(fontSize: 15, color: ThemedColors.fg(const Color(0xFF5B9BD5)), fontWeight: FontWeight.w500)))),
          ] else ...[
            if (_achievements.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('No achievements earned yet', style: TextStyle(color: Colors.grey))))
            else
              ..._achievements.map((a) => _achievementTile(a)),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: TextButton(onPressed: _goActivitiesReport, child: Text('View All Activities →', style: TextStyle(fontSize: 15, color: ThemedColors.fg(const Color(0xFF5B9BD5)), fontWeight: FontWeight.w500)))),
          ],
        ],
      ),
    );
  }

  Widget _assignmentTile(TeacherAssignment a) {
    final color = a.isDone ? const Color(0xFF10B981) : (a.isOverdue ? const Color(0xFFEF4444) : const Color(0xFF6366F1));
    final label = a.isDone ? 'Done' : (a.isOverdue ? 'Overdue' : 'To do');
    final due = a.dueDate == null ? null : 'Due ${DateFormat('MMM d').format(a.dueDate!)}';
    return GestureDetector(
      onTap: () => _goAssignments(a.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2))]),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF2D3748)))),
                  const SizedBox(height: 4),
                  Text([if (!a.isMaterialOnly) a.activityLabel, if (due != null) due].join(' · '), style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
              child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ThemedColors.fg(color))),
            ),
            Icon(Icons.chevron_right, size: 20, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
          ],
        ),
      ),
    );
  }

  /// Baseline assessment results. These used to sit under "Today's
  /// Assignments", which made assessments look like homework.
  Widget _buildAssessmentsCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEFF6FF)), borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.07), blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Icon(Icons.fact_check_outlined, color: ThemedColors.fg(const Color(0xFF3B82F6)), size: 20), const SizedBox(width: 8), Expanded(child: Text('Latest Assessment Results', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))))]),
          const SizedBox(height: 16),
          if (_realAssessments.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('No assessments completed yet', style: TextStyle(color: ThemedColors.fg(Colors.grey)))))
          else ...[
            ..._realAssessments.map(_assessmentTile),
            SizedBox(width: double.infinity, child: TextButton(onPressed: _goChildDetail, child: Text('View Full Report →', style: TextStyle(fontSize: 15, color: ThemedColors.fg(const Color(0xFF5B9BD5)), fontWeight: FontWeight.w500)))),
          ],
        ],
      ),
    );
  }

  Widget _assessmentTile(_Assessment a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Expanded(child: Text(a.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF2D3748))))), Text('${a.progress}%', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF5B9BD5))))]),
          const SizedBox(height: 8),
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: a.progress / 100, minHeight: 10, backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)), valueColor: AlwaysStoppedAnimation<Color>(ThemedColors.bg(const Color(0xFF5B9BD5))))),
          const SizedBox(height: 8),
          Text(a.aiScore == null ? 'Score: pending' : 'Score: ${a.aiScore}/${a.aiMaxScore}${a.note == null ? '' : ' · ${a.note}'}', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
          const SizedBox(height: 2),
          Text('${a.date} · Time: ${a.timeSpent}', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        ],
      ),
    );
  }

  Widget _achievementTile(_Achievement a) {
    return Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFEF3C7)), borderRadius: BorderRadius.circular(14)), child: Row(children: [Text(a.icon, style: const TextStyle(fontSize: 28)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))), Text(a.date, style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280))))])), Icon(Icons.emoji_events, color: ThemedColors.fg(const Color(0xFFF97316)), size: 22)]));
  }

  Widget _buildFAB() {
    return FloatingActionButton(
      onPressed: () => AIAssistantPopup.show(context),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(width: 60, height: 60, decoration: BoxDecoration(gradient: LinearGradient(colors: [ThemedColors.bg(const Color(0xFFA855F7)), ThemedColors.bg(const Color(0xFFEC4899))], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(30), boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0xFFA855F7)).withOpacity(0.4), blurRadius: 12, offset: const Offset(0, 4))]), child: Icon(Icons.auto_awesome, color: ThemedColors.fg(Colors.white), size: 26)),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<_SkillPoint> data;
  _LineChartPainter({required this.data});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    const double padL = 40, padR = 16, padT = 10, padB = 40;
    final chartW = size.width - padL - padR;
    final chartH = size.height - padT - padB;
    final gridPaint = Paint()..color = ThemedColors.bg(const Color(0xFFE5E7EB))..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final y = padT + chartH - (i / 4) * chartH;
      canvas.drawLine(Offset(padL, y), Offset(padL + chartW, y), gridPaint);
      final tp = _tp('${(i * 25)}%', 10, ThemedColors.fg(const Color(0xFF9CA3AF)));
      tp.paint(canvas, Offset(padL - tp.width - 4, y - tp.height / 2));
    }

    final n = data.length;
    Offset point(int i, double val) {
      final x = n == 1 ? padL + chartW / 2 : padL + (i / (n - 1)) * chartW;
      final y = padT + chartH - (val / 100) * chartH;
      return Offset(x, y);
    }

    for (int i = 0; i < n; i++) {
      final tp = _tp(data[i].day, 10, ThemedColors.fg(const Color(0xFF9CA3AF)));
      tp.paint(canvas, Offset(point(i, 0).dx - tp.width / 2, size.height - padB + 6));
    }

    void drawLine(List<Offset> pts, Color color, bool dashed) {
      final paint = Paint()..color = color..strokeWidth = 3..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
      if (!dashed) {
        final path = Path()..moveTo(pts[0].dx, pts[0].dy);
        for (int i = 1; i < pts.length; i++) path.lineTo(pts[i].dx, pts[i].dy);
        canvas.drawPath(path, paint);
      } else {
        for (int i = 0; i < pts.length - 1; i++) {
          final dx = pts[i+1].dx - pts[i].dx, dy = pts[i+1].dy - pts[i].dy;
          final len = math.sqrt(dx*dx + dy*dy), steps = (len / 8).ceil();
          for (int s = 0; s < steps; s += 2) {
            final t0 = s/steps, t1 = math.min((s+1)/steps, 1.0);
            canvas.drawLine(Offset(pts[i].dx + dx*t0, pts[i].dy + dy*t0), Offset(pts[i].dx + dx*t1, pts[i].dy + dy*t1), paint);
          }
        }
      }
      final dot = Paint()..color = color..style = PaintingStyle.fill;
      for (final pt in pts) canvas.drawCircle(pt, 5, dot);
    }

    drawLine(List.generate(n, (i) => point(i, data[i].practice)), ThemedColors.bg(const Color(0xFFF97316)), true);
    drawLine(List.generate(n, (i) => point(i, data[i].performance)), ThemedColors.bg(const Color(0xFF6366F1)), false);
  }

  TextPainter _tp(String text, double size, Color color) {
    return TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, color: color)), textDirection: ui.TextDirection.ltr)..layout();
  }

  @override
  bool shouldRepaint(_LineChartPainter old) => false;
}
