import 'package:flutter/material.dart';
import '../../widgets/assignments_detail_view.dart';

import '../../theme/themed_colors.dart';
// ─── Data Model ───────────────────────────────────────────────────────────────

enum AssignmentStatus { completed, inProgress, notStarted }

class _Assignment {
  final int id;
  final String title;
  final int progress;
  final int aiScore;
  final AssignmentStatus status;
  final String category;
  final String estimatedTime;

  const _Assignment({
    required this.id,
    required this.title,
    required this.progress,
    required this.aiScore,
    required this.status,
    required this.category,
    required this.estimatedTime,
  });
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class AssignmentDetailsScreen extends StatefulWidget {
  final VoidCallback onBack;
  final void Function(int points)? onPointsEarned;

  const AssignmentDetailsScreen({
    super.key,
    required this.onBack,
    this.onPointsEarned,
  });

  @override
  State<AssignmentDetailsScreen> createState() =>
      _AssignmentDetailsScreenState();
}

class _AssignmentDetailsScreenState extends State<AssignmentDetailsScreen> {
  static const List<_Assignment> _assignments = [
    _Assignment(
      id: 1,
      title: 'Read 3 short stories',
      progress: 60,
      aiScore: 8,
      status: AssignmentStatus.inProgress,
      category: 'Reading',
      estimatedTime: '15 mins',
    ),
    _Assignment(
      id: 2,
      title: 'Answer fun questions',
      progress: 100,
      aiScore: 9,
      status: AssignmentStatus.completed,
      category: 'Comprehension',
      estimatedTime: '10 mins',
    ),
  ];

  // ── Helpers ──────────────────────────────────────────────────────────────────

  Color _statusColor(AssignmentStatus s) {
    switch (s) {
      case AssignmentStatus.completed:  return ThemedColors.bg(const Color(0xFF10B981));
      case AssignmentStatus.inProgress: return ThemedColors.bg(const Color(0xFF6366F1));
      case AssignmentStatus.notStarted: return ThemedColors.fg(const Color(0xFF9CA3AF));
    }
  }

  String _statusLabel(AssignmentStatus s) {
    switch (s) {
      case AssignmentStatus.completed:  return 'Completed';
      case AssignmentStatus.inProgress: return 'In Progress';
      case AssignmentStatus.notStarted: return 'Not Started';
    }
  }

  Color _categoryColor(String category) {
    switch (category) {
      case 'Reading':     return ThemedColors.bg(const Color(0xFFE8F4FD));
      case 'Phonics':     return ThemedColors.bg(const Color(0xFFF3E8FF));
      case 'Vocabulary':  return ThemedColors.bg(const Color(0xFFD1FAE5));
      case 'Spelling':    return ThemedColors.bg(const Color(0xFFFEF3C7));
      default:            return ThemedColors.bg(const Color(0xFFF3F4F6));
    }
  }

  int get _remaining =>
      _assignments.where((a) => a.status != AssignmentStatus.completed).length;

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF8F9FC)),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildOverallProgress(),
                    const SizedBox(height: 24),
                    // View All Assignments button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AssignmentsDetailView(
                              onBack: () => Navigator.pop(context),
                            ),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(
                          'View All Assignments',
                          style: TextStyle(
                              color: ThemedColors.fg(Colors.white),
                              fontSize: 15,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ..._assignments.asMap().entries.map(
                          (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _buildAssignmentCard(e.value, e.key),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Top Bar ───────────────────────────────────────────────────────────────────

  Widget _buildTopBar(BuildContext context) {
    return Container(
      // Grows with the text instead of clipping it.
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(const Color(0x0D000000)),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          // Back button
          InkWell(
            onTap: widget.onBack,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              child: Icon(Icons.arrow_back,
                  size: 24, color: ThemedColors.fg(const Color(0xFF6366F1))),
            ),
          ),
          const SizedBox(width: 12),
          // Title + subtitle
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Today's Assignments",
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333))),
                ),
                const SizedBox(height: 2),
                Text(
                  '$_remaining assignment${_remaining == 1 ? '' : 's'} remaining',
                  style: TextStyle(
                      fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Overall Progress Card ─────────────────────────────────────────────────────

  Widget _buildOverallProgress() {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 400),
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: ThemedColors.bg(const Color(0xFFFEFEFE)),
          borderRadius: BorderRadius.circular(16),
          border: Border(
            left: BorderSide(color: ThemedColors.line(const Color(0xFF6366F1)), width: 4),
          ),
          boxShadow: [
            BoxShadow(
              color: ThemedColors.bg(Colors.black).withOpacity(0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Overall Progress',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333))),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text('60% Complete',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: ThemedColors.fg(const Color(0xFF6B7280)))),
                Text('2/3 Completed',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ],
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 0.6),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOut,
              builder: (context, value, _) => ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 14,
                  backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                  valueColor: AlwaysStoppedAnimation<Color>(
                      ThemedColors.bg(const Color(0xFF6366F1))),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              "Great progress! Complete 1 more assignment to finish today's work.",
              style: TextStyle(
                  fontSize: 14,
                  color: ThemedColors.fg(const Color(0xFF6B7280)),
                  height: 1.6),
            ),
          ],
        ),
      ),
    );
  }

  // ── Assignment Card ───────────────────────────────────────────────────────────

  Widget _buildAssignmentCard(_Assignment a, int index) {
    final color = _statusColor(a.status);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 300 + index * 100),
      curve: Curves.easeOut,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: ThemedColors.bg(const Color(0xFFFEFEFE)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
          boxShadow: [
            BoxShadow(
              color: ThemedColors.bg(Colors.black).withOpacity(0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Category + Status badges ──────────────────────────────
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                // Category badge
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: _categoryColor(a.category),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(a.category,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(const Color(0xFF333333)))),
                ),
                // Status badge
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 4),
                      Text(_statusLabel(a.status),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: color)),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            // ── Title ─────────────────────────────────────────────────
            Text(
              a.title,
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333)),
                  height: 1.4),
            ),

            const SizedBox(height: 8),

            // ── Time estimate ─────────────────────────────────────────
            Row(
              children: [
                Icon(Icons.access_time,
                    size: 16, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(a.estimatedTime,
                      style: TextStyle(
                          fontSize: 13, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // ── Progress bar ──────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${a.progress}% complete',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: ThemedColors.fg(const Color(0xFF6B7280)))),
                if (a.status == AssignmentStatus.completed)
                  Icon(Icons.check_circle,
                      size: 20, color: ThemedColors.fg(const Color(0xFF10B981))),
              ],
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: a.progress / 100),
              duration: Duration(milliseconds: 600 + index * 200),
              curve: Curves.easeOut,
              builder: (context, value, _) => ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 10,
                  backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ),

            // ── AI Score ──────────────────────────────────────────────
            if (a.aiScore > 0) ...[
              const SizedBox(height: 12),
              RichText(
                text: TextSpan(
                  style: TextStyle(
                      fontSize: 14, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                  children: [
                    const TextSpan(text: 'AI Score: '),
                    TextSpan(
                      text: '${a.aiScore}/10',
                      style: TextStyle(
                          color: ThemedColors.fg(const Color(0xFF6366F1)),
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            // ── Action button ─────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: a.status == AssignmentStatus.completed
                    ? null
                    : () {},
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                  a.status == AssignmentStatus.completed
                      ? ThemedColors.bg(const Color(0xFFF3F4F6))
                      : a.status == AssignmentStatus.inProgress
                      ? ThemedColors.bg(const Color(0xFF6366F1))
                      : ThemedColors.fg(const Color(0xFF9CA3AF)),
                  disabledBackgroundColor: ThemedColors.bg(const Color(0xFFF3F4F6)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      a.status == AssignmentStatus.completed
                          ? Icons.check_circle
                          : Icons.play_arrow_rounded,
                      size: 20,
                      color: a.status == AssignmentStatus.completed
                          ? ThemedColors.fg(const Color(0xFF6B7280))
                          : ThemedColors.fg(Colors.white),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      a.status == AssignmentStatus.completed
                          ? 'COMPLETED'
                          : a.status == AssignmentStatus.inProgress
                          ? 'CONTINUE'
                          : 'START',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: a.status ==
                              AssignmentStatus.completed
                              ? ThemedColors.fg(const Color(0xFF6B7280))
                              : ThemedColors.fg(Colors.white)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}