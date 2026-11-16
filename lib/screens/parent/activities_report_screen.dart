import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/child_service.dart';
import '../../theme/app_theme.dart';
import '../../services/activity_report_service.dart';
import '../../services/parent_dashboard_service.dart';
import '../../app_router.dart';

import '../../theme/themed_colors.dart';
import '../../services/session_report_loader.dart';
import '../../widgets/report_download_button.dart';
import '../../services/recommendation_api_service.dart' show activityDisplayName;
import '../../services/supabase_client.dart';
import '../../services/teacher_assignment_service.dart' show RecentActivity;
// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class ActivitiesReportScreen extends StatefulWidget {
  const ActivitiesReportScreen({super.key});

  @override
  State<ActivitiesReportScreen> createState() =>
      _ActivitiesReportScreenState();
}

class _ActivitiesReportScreenState extends State<ActivitiesReportScreen> {
  String _activeTab = 'all'; // all | complete | in-progress | incomplete
  bool _loading = true;
  String? _error;
  ActivityReportSummary _summary = ActivityReportSummary.empty;

  // Recent Activity: the same list, eye and PDF as the teacher's Student
  // Details page — one row per finished game, newest first.
  List<RecentActivity> _recent = [];
  bool _recentLoading = false;
  String? _childName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });
    try {
      final child = await ParentDashboardService.resolveChild();
      final id = child?['id']?.toString() ?? '';
      if (id.isEmpty) {
        if (mounted) setState(() { _summary = ActivityReportSummary.empty; _loading = false; });
        return;
      }
      _childName = child?['name']?.toString();
      _loadRecent(id);
      final data = await ActivityReportService.fetch(id);
      if (mounted) setState(() { _summary = data; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = 'Could not load activities.'; _loading = false; });
    }
  }

  /// The child's latest finished games — the same rows the teacher's
  /// Recent Activity shows (ran_api recent_activity), read directly.
  Future<void> _loadRecent(String childId) async {
    if (mounted) setState(() { _recent = []; _recentLoading = true; });
    var rows = <RecentActivity>[];
    try {
      final data = await supabase
          .from('activity_sessions')
          .select('id, accuracy_percent, completed_at, activities!inner(code)')
          .eq('child_id', childId)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false)
          .limit(10);
      rows = [
        for (final r in data as List)
          () {
            final a = r['activities'];
            final code = a is Map ? a['code']?.toString() : null;
            return RecentActivity(
              activityName: code == null || code.isEmpty ? 'Game' : activityDisplayName(code),
              accuracy: (r['accuracy_percent'] as num?)?.round(),
              completedAt: DateTime.tryParse('${r['completed_at']}') ?? DateTime.now(),
              sessionId: r['id']?.toString(),
            );
          }(),
      ];
    } catch (e) {
      debugPrint('[ActivitiesReport] recent activity failed: $e');
    }
    if (mounted) setState(() { _recent = rows; _recentLoading = false; });
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    if (d.inDays == 1) return '1 day ago';
    if (d.inDays < 7) return '${d.inDays} days ago';
    return DateFormat('MMM d').format(t.toLocal());
  }

  // Copied from the teacher's Student Details "Recent Activity" card.
  Widget _buildRecentActivity() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Recent Activity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 12),
          if (_recentLoading)
            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: CircularProgressIndicator()))
          else if (_recent.isEmpty)
            Text('No games played yet.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))))
          else
            for (final (i, r) in _recent.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              _buildRecentItem(i.isEven ? '🎯' : '✨', r.activityName,
                  r.accuracy == null ? '–' : '${r.accuracy}%', _ago(r.completedAt),
                  sessionId: r.sessionId, childName: _childName),
            ],
        ],
      ),
    );
  }

  Widget _buildRecentItem(String emoji, String title, String score, String time,
      {String? sessionId, String? childName}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF9FAFB)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
      child: Row(
        children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), borderRadius: BorderRadius.circular(10)),
            child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                Text(time, style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFA5B4FC)), borderRadius: BorderRadius.circular(20)),
            child: Text(score, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
          ),
          if (sessionId != null)
            ReportActions.load(
              loader: () => SessionReportLoader.load(sessionId, childName: childName),
            ),
        ],
      ),
    );
  }

  List<ActivityReportItem> get _filtered {
    if (_activeTab == 'all') return _summary.items;
    return _summary.items.where((a) => a.status == _activeTab).toList();
  }

  int get _total => _summary.total;
  int get _complete => _summary.complete;
  int get _incomplete => _summary.incomplete;
  int get _inProgress => _summary.inProgress;
  int get _totalPoints => _summary.totalPoints;

  String _dateFor(ActivityReportItem a) {
    final d = a.lastCompletedAt ?? a.lastStartedAt;
    if (d == null) return 'Not started';
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  String _durationFor(ActivityReportItem a) {
    if (a.durationMs <= 0) return a.status == 'incomplete' ? '--' : '< 1 min';
    final mins = (a.durationMs / 60000).round();
    return '${mins < 1 ? 1 : mins} min';
  }

  String _categoryFor(ActivityReportItem a) {
    final c = a.code.toLowerCase();
    if (c.contains('trace') || c.contains('spell')) return 'Writing';
    if (c.contains('sound') || c.contains('rhyme')) return 'Phonics';
    if (c.contains('read') || c.contains('word') || c.contains('fill') || c.contains('pattern') || c.contains('monster')) return 'Reading';
    return 'Learning';
  }

  // ── helpers ──
  Color _statusBg(String status) {
    switch (status) {
      case 'complete':
        return ThemedColors.bg(const Color(0xFFE6F9F0));
      case 'in-progress':
        return ThemedColors.bg(const Color(0xFFEEF2FF));
      default:
        return ThemedColors.bg(const Color(0xFFF7FAFC));
    }
  }

  Color _statusFg(String status) {
    switch (status) {
      case 'complete':
        return ThemedColors.bg(const Color(0xFF48BB78));
      case 'in-progress':
        return ThemedColors.bg(const Color(0xFF6366F1));
      default:
        return ThemedColors.fg(const Color(0xFF718096));
    }
  }

  Icon _statusIcon(String status) {
    switch (status) {
      case 'complete':
        return Icon(Icons.check_circle,
            color: ThemedColors.fg(const Color(0xFF48BB78)), size: 24);
      case 'in-progress':
        return Icon(Icons.play_circle_filled,
            color: ThemedColors.fg(const Color(0xFF6366F1)), size: 24);
      default:
        return Icon(Icons.access_time,
            color: ThemedColors.fg(const Color(0xFFCBD5E0)), size: 24);
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'complete':
        return 'Complete';
      case 'in-progress':
        return 'In Progress';
      default:
        return 'Incomplete';
    }
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF5F1E8)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              if (_loading)
                const Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator()))
              else if (_error != null)
                Center(child: Column(children: [Text(_error!), const SizedBox(height: 12), OutlinedButton(onPressed: _load, child: const Text('Retry'))]))
              else ...[
                _buildRecentActivity(),
                const SizedBox(height: 24),
                _buildStatsGrid(),
                const SizedBox(height: 24),
                _buildTabBar(),
                const SizedBox(height: 16),
                _buildActivityList(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: Icon(Icons.arrow_back,
              color: ThemedColors.fg(const Color(0xFF2D3748)), size: 22),
          label: Text('Back to Dashboard',
              style: TextStyle(
                  color: ThemedColors.fg(const Color(0xFF2D3748)),
                  fontSize: 17,
                  fontWeight: FontWeight.w500)),
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                  horizontal: 8, vertical: 6)),
        ),
        const SizedBox(height: 16),
        Text('Activities Report',
            style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w600,
                color: ThemedColors.fg(const Color(0xFF2D3748)))),
        const SizedBox(height: 4),
        Text('Complete overview of all learning activities',
            style: TextStyle(
                fontSize: 14, color: ThemedColors.fg(const Color(0xFF718096)))),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () async {
            // currentChild is in-memory only; re-resolve it so a refreshed
            // session doesn't open the tracker with no child.
            final child = childService.currentChild ?? await ParentDashboardService.resolveChild();
            if (!context.mounted) return;
            Navigator.pushNamed(context, AppRoutes.parentAssignments, arguments: {
              'childId': child?['id']?.toString(),
              'childName': child?['name']?.toString(),
            });
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(
                horizontal: 20, vertical: 12),
          ),
          child: Text('View All Assignments',
              style: TextStyle(color: ThemedColors.fg(Colors.white), fontSize: 14)),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // STATS GRID
  // ─────────────────────────────────────────
  Widget _buildStatsGrid() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _statCard('Total Activities',
                '$_total', ThemedColors.bg(Colors.white), ThemedColors.fg(const Color(0xFF2D3748)))),
            const SizedBox(width: 12),
            Expanded(
                child: _statCard('Complete', '$_complete',
                    ThemedColors.bg(const Color(0xFFE6F9F0)), ThemedColors.bg(const Color(0xFF48BB78)))),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
                child: _statCard('Incomplete', '$_incomplete',
                    ThemedColors.bg(const Color(0xFFF7FAFC)), ThemedColors.fg(const Color(0xFF718096)))),
            const SizedBox(width: 12),
            Expanded(
                child: _statCard('In Progress', '$_inProgress',
                    ThemedColors.bg(const Color(0xFFEEF2FF)), ThemedColors.bg(const Color(0xFF6366F1)))),
          ],
        ),
        const SizedBox(height: 12),
        _statCard('Total Points Earned', '$_totalPoints',
            ThemedColors.bg(const Color(0xFFFEF3C7)), ThemedColors.bg(const Color(0xFFF59E0B)),
            fullWidth: true),
      ],
    );
  }

  Widget _statCard(String label, String value, Color bg, Color textColor,
      {bool fullWidth = false}) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12, color: textColor)),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: textColor)),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // TAB BAR
  // ─────────────────────────────────────────
  Widget _buildTabBar() {
    final tabs = [
      ('all', 'All Activities', ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFFEEF2FF))),
      ('complete', 'Complete', ThemedColors.bg(const Color(0xFF48BB78)), ThemedColors.bg(const Color(0xFFE6F9F0))),
      ('in-progress', 'In Progress', ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFFEEF2FF))),
      ('incomplete', 'Incomplete', ThemedColors.fg(const Color(0xFF718096)), ThemedColors.bg(const Color(0xFFF7FAFC))),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.map((tab) {
          final isActive = _activeTab == tab.$1;
          return GestureDetector(
            onTap: () => setState(() => _activeTab = tab.$1),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(
                  horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: isActive ? tab.$4 : Colors.transparent,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text(
                tab.$2,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                  isActive ? FontWeight.w600 : FontWeight.w400,
                  color: isActive ? tab.$3 : ThemedColors.fg(const Color(0xFF718096)),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ─────────────────────────────────────────
  // ACTIVITY LIST
  // ─────────────────────────────────────────
  Widget _buildActivityList() {
    final list = _filtered;

    if (list.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(48),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          'No activities found in this category',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 17, color: ThemedColors.fg(const Color(0xFF718096))),
        ),
      );
    }

    return Column(
      children: list
          .map((activity) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: _activityCard(activity),
      ))
          .toList(),
    );
  }

  Widget _activityCard(ActivityReportItem a) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: icon + name + badges
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _statusIcon(a.status),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.name,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF2D3748)))),
                    const SizedBox(height: 8),
                    // Status + category badges
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _badge(_statusLabel(a.status),
                            _statusBg(a.status), _statusFg(a.status)),
                        _badge(_categoryFor(a),
                            ThemedColors.bg(const Color(0xFFF7FAFC)),
                            ThemedColors.fg(const Color(0xFF718096)),
                            outlined: true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Date + duration
    Text('📅  ${_dateFor(a)}',
    style: TextStyle(
                            fontSize: 13,
                            color: ThemedColors.fg(const Color(0xFF718096)))),
                    const SizedBox(height: 4),
    Text('⏱️  ${_durationFor(a)}',
    style: TextStyle(
                            fontSize: 13,
                            color: ThemedColors.fg(const Color(0xFF718096)))),
                    // Progress bar (not shown for incomplete)
                    if (a.status != 'incomplete') ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment:
                        MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Progress',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: ThemedColors.fg(const Color(0xFF718096)))),
                          Text('${a.progress}%',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFF2D3748)))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: a.progress / 100,
                          minHeight: 8,
                          backgroundColor:
                          ThemedColors.bg(const Color(0xFFE2E8F0)),
                          valueColor:
                          AlwaysStoppedAnimation<Color>(
                              _statusFg(a.status)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Report for the latest finished session, on the right.
              if (a.lastSessionId != null)
                ReportActions.load(
                  loader: () => SessionReportLoader.load(a.lastSessionId!, childName: _childName),
                ),
            ],
          ),
          const SizedBox(height: 14),
          // Divider + points
          Divider(height: 1, color: ThemedColors.line(const Color(0xFFE2E8F0))),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('⭐', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 6),
              Text('${a.points}',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFFF59E0B)))),
              const SizedBox(width: 6),
              Text('points',
                  style: TextStyle(
                      fontSize: 13, color: ThemedColors.fg(const Color(0xFF718096)))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badge(String label, Color bg, Color fg,
      {bool outlined = false}) {
    return Container(
      padding:
      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: outlined ? Colors.transparent : bg,
        borderRadius: BorderRadius.circular(20),
        border: outlined
            ? Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)))
            : null,
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: fg)),
    );
  }
}