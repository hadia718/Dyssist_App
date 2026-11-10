import 'package:flutter/material.dart';

import '../../theme/themed_colors.dart';
// ─── Data Models ──────────────────────────────────────────────────────────────

class StudentSubmission {
  final int id;
  final String name;
  final String avatar;
  final bool turnedIn;
  final String? submittedAt;
  final int? score;
  final int? maxScore;

  const StudentSubmission({
    required this.id,
    required this.name,
    required this.avatar,
    required this.turnedIn,
    this.submittedAt,
    this.score,
    this.maxScore,
  });
}

class SubmissionsAssignment {
  final int id;
  final String title;
  final String group;
  final String dueDate;
  final int totalStudents;

  const SubmissionsAssignment({
    required this.id,
    required this.title,
    required this.group,
    required this.dueDate,
    required this.totalStudents,
  });
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class SubmissionsTrackerScreen extends StatefulWidget {
  final SubmissionsAssignment assignment;
  final VoidCallback onBack;
  final void Function(StudentSubmission student)? onSelectStudent;

  const SubmissionsTrackerScreen({
    super.key,
    required this.assignment,
    required this.onBack,
    this.onSelectStudent,
  });

  @override
  State<SubmissionsTrackerScreen> createState() =>
      _SubmissionsTrackerScreenState();
}

class _SubmissionsTrackerScreenState extends State<SubmissionsTrackerScreen> {
  int? _selectedStudentId;

  static const List<StudentSubmission> _students = [
    StudentSubmission(id: 1,  name: 'Alex Johnson',    avatar: '😊', turnedIn: true,  submittedAt: 'Feb 26, 2:30 PM',  score: 85,  maxScore: 100),
    StudentSubmission(id: 2,  name: 'Sarah Williams',  avatar: '⭐', turnedIn: true,  submittedAt: 'Feb 26, 1:15 PM',  score: 92,  maxScore: 100),
    StudentSubmission(id: 3,  name: 'Michael Brown',   avatar: '🤔', turnedIn: false),
    StudentSubmission(id: 4,  name: 'Emma Davis',      avatar: '🌟', turnedIn: true,  submittedAt: 'Feb 27, 9:00 AM',  score: 88,  maxScore: 100),
    StudentSubmission(id: 5,  name: 'James Wilson',    avatar: '👍', turnedIn: true,  submittedAt: 'Feb 26, 4:45 PM',  score: 78,  maxScore: 100),
    StudentSubmission(id: 6,  name: 'Olivia Martinez', avatar: '💫', turnedIn: false),
    StudentSubmission(id: 7,  name: 'Liam Anderson',   avatar: '🎯', turnedIn: true,  submittedAt: 'Feb 27, 10:30 AM', score: 95,  maxScore: 100),
    StudentSubmission(id: 8,  name: 'Sophia Garcia',   avatar: '🌈', turnedIn: false),
    StudentSubmission(id: 9,  name: 'Noah Thompson',   avatar: '🚀', turnedIn: true,  submittedAt: 'Feb 26, 3:20 PM',  score: 82,  maxScore: 100),
    StudentSubmission(id: 10, name: 'Isabella Lee',    avatar: '✨', turnedIn: true,  submittedAt: 'Feb 27, 8:15 AM',  score: 90,  maxScore: 100),
    StudentSubmission(id: 11, name: 'Ethan White',     avatar: '🎨', turnedIn: false),
    StudentSubmission(id: 12, name: 'Mia Harris',      avatar: '🦋', turnedIn: true,  submittedAt: 'Feb 26, 5:00 PM',  score: 87,  maxScore: 100),
  ];

  int get _turnedIn => _students.where((s) => s.turnedIn).length;
  int get _missing  => _students.where((s) => !s.turnedIn).length;
   int get _graded => 0;

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(Colors.white),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildStatsRow(),
                    const SizedBox(height: 16),
                    _buildProgressCard(),
                    const SizedBox(height: 16),
                    _buildRosterCard(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: widget.onBack,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
              ),
              child: Icon(Icons.arrow_back,
                  size: 18, color: ThemedColors.fg(const Color(0xFF6B7280))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.assignment.title,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333))),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${widget.assignment.group} · Due ${widget.assignment.dueDate}',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: ThemedColors.fg(const Color(0xFF6B7280))),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Stats Row ─────────────────────────────────────────────────────────────

  Widget _buildStatsRow() {
    return Row(
      children: [
        Expanded(child: _statCard(
          icon: Icons.check_circle,
          iconColor: ThemedColors.bg(const Color(0xFF059669)),
          value: '$_turnedIn',
          label: 'Turned In',
          bg: ThemedColors.bg(const Color(0xFFD1FAE5)),
          border: ThemedColors.bg(const Color(0xFFBBF7D0)),
          textColor: ThemedColors.bg(const Color(0xFF065F46)),
        )),
        const SizedBox(width: 10),
        Expanded(child: _statCard(
          icon: Icons.error,
          iconColor: ThemedColors.bg(const Color(0xFFDC2626)),
          value: '$_missing',
          label: 'Missing',
          bg: ThemedColors.bg(const Color(0xFFFEE2E2)),
          border: ThemedColors.bg(const Color(0xFFFCA5A5)),
          textColor: ThemedColors.bg(const Color(0xFF991B1B)),
        )),
        const SizedBox(width: 10),
        Expanded(child: _statCard(
          icon: Icons.emoji_events,
          iconColor: ThemedColors.bg(const Color(0xFF6366F1)),
          value: '$_graded',
          label: 'Graded',
          bg: ThemedColors.bg(const Color(0xFFE0E7FF)),
          border: ThemedColors.bg(const Color(0xFFC7D2FE)),
          textColor: ThemedColors.bg(const Color(0xFF4338CA)),
        )),
      ],
    );
  }

  Widget _statCard({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
    required Color bg,
    required Color border,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 3),
        boxShadow: [
          BoxShadow(
            color: border.withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 22, color: iconColor),
          ),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                  height: 1)),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: textColor)),
        ],
      ),
    );
  }

  // ── Progress Card ─────────────────────────────────────────────────────────

  Widget _buildProgressCard() {
    final pct = (_turnedIn / widget.assignment.totalStudents * 100).round();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(Colors.black).withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text('Completion Progress',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(const Color(0xFF333333)))),
              ),
              Text('$pct%',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF6366F1)))),
            ],
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: _turnedIn / widget.assignment.totalStudents),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOut,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 12,
                backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                valueColor: AlwaysStoppedAnimation<Color>(
                    ThemedColors.bg(const Color(0xFF6366F1))),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Roster Card ───────────────────────────────────────────────────────────

  Widget _buildRosterCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(Colors.black).withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Student Roster (${widget.assignment.totalStudents})',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ThemedColors.fg(const Color(0xFF333333))),
          ),
          const SizedBox(height: 16),
          ..._students.asMap().entries.map((e) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _studentRow(e.value, e.key),
          )),
        ],
      ),
    );
  }

  Widget _studentRow(StudentSubmission s, int index) {
    final isSelected = _selectedStudentId == s.id;
    final statusBg     = s.turnedIn ? ThemedColors.bg(const Color(0xFFD1FAE5)) : ThemedColors.bg(const Color(0xFFFEE2E2));
    final statusBorder = s.turnedIn ? ThemedColors.bg(const Color(0xFFBBF7D0)) : ThemedColors.bg(const Color(0xFFFCA5A5));

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 200 + index * 50),
      curve: Curves.easeOut,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: GestureDetector(
        onTap: () {
          setState(() => _selectedStudentId = s.id);
          widget.onSelectStudent?.call(s);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isSelected
                ? ThemedColors.bg(const Color(0xFFF5F3FF))
                : ThemedColors.bg(const Color(0xFFF9FAFB)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? ThemedColors.line(const Color(0xFF8B5CF6))
                  : ThemedColors.line(const Color(0xFFE5E7EB)),
              width: 2,
            ),
          ),
          child: Row(
            children: [
              // Avatar
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: statusBorder, width: 2),
                ),
                child: Center(
                  child: Text(s.avatar,
                      style: const TextStyle(fontSize: 22)),
                ),
              ),
              const SizedBox(width: 12),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: ThemedColors.fg(const Color(0xFF333333))),
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    if (s.turnedIn) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: ThemedColors.bg(const Color(0xFFD1FAE5)),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: ThemedColors.line(const Color(0xFFBBF7D0)),
                                  width: 2),
                            ),
                            child: Text('✓ Turned In',
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: ThemedColors.fg(const Color(0xFF065F46)))),
                          ),
                          const SizedBox(width: 6),
                          if (s.submittedAt != null)
                            Flexible(
                              child: Text(s.submittedAt!,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: ThemedColors.fg(const Color(0xFF6B7280)))),
                            ),
                        ],
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFFEE2E2)),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: ThemedColors.line(const Color(0xFFFCA5A5)), width: 2),
                        ),
                        child: Text('! Missing',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: ThemedColors.fg(const Color(0xFF991B1B)))),
                      ),
                    ],
                  ],
                ),
              ),
              // Score + arrow
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.turnedIn && s.score != null
                        ? '${s.score}/${s.maxScore}'
                        : '--/100',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: s.turnedIn && s.score != null
                            ? ThemedColors.fg(const Color(0xFF6366F1))
                            : ThemedColors.fg(const Color(0xFF9CA3AF))),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right,
                      size: 20, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}