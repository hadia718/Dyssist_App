// The "Recent Activity" card from the teacher's Student Details page, for
// the parent: one row per finished game, newest first, each with the same
// score pill, eye (view report) and PDF (download report) buttons.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/recommendation_api_service.dart' show activityDisplayName;
import '../services/session_report_loader.dart';
import '../services/dashboard_data_service.dart';
import '../services/teacher_assignment_service.dart';
import '../theme/themed_colors.dart';
import 'report_download_button.dart';

class RecentActivityCard extends StatefulWidget {
  final String childId;
  final String? childName;
  final int limit;
  const RecentActivityCard({super.key, required this.childId, this.childName, this.limit = 5});

  @override
  State<RecentActivityCard> createState() => _RecentActivityCardState();
}

class _RecentActivityCardState extends State<RecentActivityCard> {
  List<_Row> _recent = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RecentActivityCard old) {
    super.didUpdateWidget(old);
    if (old.childId != widget.childId) _load();
  }

  Future<void> _load() async {
    final childId = widget.childId;
    if (mounted) setState(() { _recent = []; _loading = true; });
    var rows = <_Row>[];
    try {
      // Games: the teacher's own list, from the server. Assessments (and
      // games, if the server can't be reached): read directly.
      final results = await Future.wait([
        TeacherAssignmentService.childRecentActivity(childId, limit: widget.limit),
        DashboardDataService().getChildActivityHistory(childId, limit: 50),
      ]);
      final games = results[0] as List<RecentActivity>?;
      final history = results[1] as List<Map<String, dynamic>>;
      if (games != null) {
        for (final g in games) {
          rows.add(_Row(
            name: g.activityName,
            accuracy: g.accuracy,
            completedAt: g.completedAt,
            sessionId: g.sessionId,
          ));
        }
      }
      for (final h in history) {
        if (h['completed_at'] == null) continue;
        final isGame = h['kind'] == 'activity';
        if (isGame && games != null) continue;
        final code = h['activity_code']?.toString();
        rows.add(_Row(
          name: isGame
              ? (code == null || code.isEmpty ? 'Game' : activityDisplayName(code))
              : '${h['task_category'] ?? 'Assessment'}',
          accuracy: (h['total_score'] as num?)?.round(),
          label: h['risk_level']?.toString(),
          completedAt: DateTime.tryParse('${h['completed_at']}') ?? DateTime.now(),
          sessionId: isGame ? h['id']?.toString() : null,
          assessmentRow: isGame ? null : h,
        ));
      }
      rows.sort((a, b) => b.completedAt.compareTo(a.completedAt));
      if (rows.length > widget.limit) rows = rows.sublist(0, widget.limit);
    } catch (e) {
      debugPrint('[RecentActivityCard] failed: $e');
    }
    if (mounted && childId == widget.childId) setState(() { _recent = rows; _loading = false; });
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

  @override
  Widget build(BuildContext context) {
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
          if (_loading)
            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: CircularProgressIndicator()))
          else if (_recent.isEmpty)
            Text('No activity yet.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))))
          else
            for (final (i, r) in _recent.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              _item(i.isEven ? '🎯' : '✨', r.name,
                  r.accuracy == null ? (r.label ?? '–') : '${r.accuracy}%', _ago(r.completedAt), r),
            ],
        ],
      ),
    );
  }

  Widget _item(String emoji, String title, String score, String time, _Row r) {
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
          if (r.sessionId != null)
            ReportActions.load(
              loader: () => SessionReportLoader.load(r.sessionId!, childName: widget.childName),
            )
          else if (r.assessmentRow != null)
            ReportActions.load(
              loader: () => SessionReportLoader.loadAssessment(r.assessmentRow!, childName: widget.childName),
            ),
        ],
      ),
    );
  }
}

class _Row {
  final String name;
  final int? accuracy;
  final String? label;
  final DateTime completedAt;
  final String? sessionId;
  final Map<String, dynamic>? assessmentRow;
  const _Row({required this.name, required this.accuracy, this.label, required this.completedAt, this.sessionId, this.assessmentRow});
}
