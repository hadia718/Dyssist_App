import 'package:flutter/material.dart';
import '../../app_router.dart';
import '../../services/activity_report.dart';
import '../../services/assignment_report_notifier.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../services/supabase_client.dart';

import '../../theme/themed_colors.dart';
import '../../widgets/report_download_button.dart';
// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  List<AppNotification> _notifications = [];
  bool _loading = true;
  String _role = 'parent';

  @override
  void initState() {
    super.initState();
    _loadRole();
    _fetch();
  }

  Future<void> _loadRole() async {
    try {
      final uid = authService.currentUser?.id;
      if (uid == null) return;
      final row = await supabase.from('profiles').select('role').eq('id', uid).maybeSingle();
      if (mounted && row != null) setState(() => _role = (row['role'] as String?) ?? 'parent');
    } catch (_) {}
  }

  /// Tapping a notification opens what it is about.
  ///  - assignment       -> that assignment's card in the parent tracker
  ///  - assessment_complete -> parent: child detail; teacher: student history
  Future<void> _open(AppNotification n) async {
    if (!n.isRead) _markRead(n.id);
    final m = n.metadata;
    final childId = m['child_id']?.toString();
    final childName = m['child_name']?.toString();

    if (n.type == 'assignment') {
      await Navigator.pushNamed(context, AppRoutes.parentAssignments, arguments: {
        'childId': childId,
        'childName': childName,
        'assignmentId': n.id,
      });
    } else if (n.type == AssignmentReportNotifier.type && _role != 'teacher') {
      await Navigator.pushNamed(context, AppRoutes.parentAssignments, arguments: {
        'childId': childId,
        'childName': childName,
        'assignmentId': m['assignment_id']?.toString(),
      });
    } else if (_role == 'teacher' && childId != null) {
      await Navigator.pushNamed(context, AppRoutes.studentHistory, arguments: {
        'studentId': childId,
        'studentName': childName ?? '',
      });
    } else if (n.type == 'assessment_complete') {
      await Navigator.pushNamed(context, AppRoutes.parentDashboardDetail);
    }
    if (mounted) _fetch();
  }

  bool _opens(AppNotification n) =>
      n.type == 'assignment' ||
      n.type == AssignmentReportNotifier.type ||
      n.type == 'assessment_complete' ||
      (_role == 'teacher' && n.metadata['child_id'] != null);

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final data = await NotificationService.fetchNotifications();
      if (mounted) setState(() { _notifications = data; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _unreadCount => _notifications.where((n) => !n.isRead).length;

  Future<void> _markAllRead() async {
    await NotificationService.markAllAsRead();
    if (!mounted) return;
    setState(() { for (final n in _notifications) n.isRead = true; });
  }

  Future<void> _markRead(String id) async {
    await NotificationService.markAsRead(id);
    if (!mounted) return;
    setState(() {
      final idx = _notifications.indexWhere((n) => n.id == id);
      if (idx != -1) _notifications[idx].isRead = true;
    });
  }

  // ── helpers ──────────────────────────────────────────────────────────────
  Color _accentColor(int? score) {
    if (score == null) return ThemedColors.bg(const Color(0xFF48BB78));
    if (score >= 80) return ThemedColors.bg(const Color(0xFF48BB78));
    if (score >= 60) return ThemedColors.bg(const Color(0xFFF59E0B));
    return ThemedColors.bg(const Color(0xFFEF4444));
  }

  String _gradeLabel(int? score) {
    if (score == null) return '';
    if (score >= 80) return 'Excellent 🌟';
    if (score >= 60) return 'Good job 👍';
    return 'Keep practicing 📚';
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF5F1E8)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetch,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 24),
                if (_loading)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: CircularProgressIndicator(color: ThemedColors.bg(const Color(0xFF5B9BD5))),
                    ),
                  )
                else if (_notifications.isEmpty)
                  _buildEmptyState()
                else
                  _buildList(),
              ],
            ),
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
          icon: Icon(Icons.arrow_back, color: ThemedColors.fg(const Color(0xFF2D3748)), size: 22),
          label: Text(
            'Back to Dashboard',
            style: TextStyle(color: ThemedColors.fg(const Color(0xFF2D3748)), fontSize: 17, fontWeight: FontWeight.w500),
          ),
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Notifications 🔔',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF2D3748))),
              ),
            ),
            if (_unreadCount > 0)
              TextButton.icon(
                onPressed: _markAllRead,
                icon: Icon(Icons.done_all, size: 16, color: ThemedColors.fg(const Color(0xFF5B9BD5))),
                label: Text(
                  'Mark all read',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF5B9BD5))),
                ),
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          _unreadCount > 0
              ? '$_unreadCount new notification${_unreadCount > 1 ? 's' : ''}'
              : 'All caught up!',
          style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF718096))),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // EMPTY STATE
  // ─────────────────────────────────────────
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 64),
        child: Column(
          children: [
            Container(
              width: 80, height: 80,
              decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE6F9F0)), shape: BoxShape.circle),
              child: Icon(Icons.notifications_none, color: ThemedColors.fg(const Color(0xFF48BB78)), size: 40),
            ),
            const SizedBox(height: 16),
            Text('No notifications yet 🎉',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF2D3748)))),
            const SizedBox(height: 8),
            Text('Pull down to refresh.',
                style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF718096)))),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // LIST
  // ─────────────────────────────────────────
  Widget _buildList() {
    return Column(
      children: _notifications
          .map((n) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _notifCard(n),
              ))
          .toList(),
    );
  }

  // ─────────────────────────────────────────
  // RICH NOTIFICATION CARD
  // ─────────────────────────────────────────
  Widget _notifCard(AppNotification n) {
    final score      = (n.metadata['score'] as num?)?.toInt();
    final assessType = n.metadata['assessment_type'] as String?;
    final riskLevel  = n.metadata['risk_level'] as String?;
    final accent     = n.type == 'assignment' ? ThemedColors.bg(const Color(0xFF6366F1)) : _accentColor(score);
    // An "assignment completed" notification carries the full report.
    final report     = n.type == AssignmentReportNotifier.type
        ? ActivityReportData.tryFromJson(n.metadata['report'])
        : null;
    final grade      = _gradeLabel(score);

    return GestureDetector(
      onTap: () => _open(n),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: n.isRead ? ThemedColors.bg(Colors.white) : ThemedColors.bg(const Color(0xFFFFFBEB)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: n.isRead ? ThemedColors.line(const Color(0xFFE5E7EB)) : ThemedColors.line(const Color(0xFFFDE68A)),
            width: n.isRead ? 1 : 2,
          ),
          boxShadow: [
            BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.07), blurRadius: 14, offset: const Offset(0, 4))
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Coloured accent strip ────────────────────
              Container(height: 5, color: accent),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Row 1: icon + title + unread dot ────
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 46, height: 46,
                          decoration: BoxDecoration(
                            color: accent.withOpacity(0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(n.type == 'assignment' ? Icons.assignment_outlined : Icons.check_circle_outline_rounded, color: accent, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                n.title,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w700,
                                  color: ThemedColors.fg(const Color(0xFF1A202C)),
                                  height: 1.35,
                                ),
                              ),
                              if (report != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Finished ${report.dateText}, ${report.timeText} · '
                                  'took ${ActivityReportData.formatDuration(report.timeTaken)}',
                                  style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.4),
                                ),
                              ],
                              if (assessType != null) ...[
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: accent.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    assessType,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!n.isRead)
                          Container(
                            width: 10, height: 10,
                            decoration: BoxDecoration(
                              color: ThemedColors.bg(const Color(0xFFEF4444)),
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),

                    if (score == null && n.body.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(n.body,
                          style: TextStyle(fontSize: 13, height: 1.5, color: ThemedColors.fg(const Color(0xFF4A5568)))),
                    ],

                    const SizedBox(height: 14),

                    // ── Row 2: score chip + risk tag ─────────
                    if (score != null)
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          // Score chip
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: accent.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: accent.withOpacity(0.35)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.bar_chart_rounded, size: 14, color: accent),
                                const SizedBox(width: 5),
                                Text(
                                  'Score: $score%',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Risk level tag
                          if (riskLevel != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: ThemedColors.line(const Color(0xFFD1D5DB))),
                              ),
                              child: Text(
                                riskLevel,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFF4B5563)),
                                ),
                              ),
                            ),
                          // Grade label
                          if (grade.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: ThemedColors.bg(const Color(0xFFF0FDF4)),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: ThemedColors.line(const Color(0xFFBBF7D0))),
                              ),
                              child: Text(
                                grade,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFF15803D)),
                                ),
                              ),
                            ),
                        ],
                      ),

                    const SizedBox(height: 12),

                    // ── Row 3: time + mark as read ───────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.access_time, size: 12, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                            const SizedBox(width: 4),
                            Text(
                              n.relativeTime,
                              style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                            ),
                          ],
                        ),
                        if (_opens(n))
                          Text(
                            n.type == 'assignment' ? 'View assignment →' : 'View details →',
                            style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6366F1)), fontWeight: FontWeight.w700),
                          )
                        else if (!n.isRead)
                          GestureDetector(
                            onTap: () => _markRead(n.id),
                            child: Text(
                              'Mark as read',
                              style: TextStyle(
                                fontSize: 12,
                                color: ThemedColors.fg(const Color(0xFF5B9BD5)),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (report != null) ...[
                      const SizedBox(height: 12),
                      ReportDownloadButton(report: report),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}