import 'package:flutter/material.dart';
import 'student_work_screen.dart';

// ─── Data Model ───────────────────────────────────────────────────────────────

enum _AssignmentStatus { completed, pending, overdue }

class _Assignment {
  final int id;
  final String title;
  final String dueDate;
  final _AssignmentStatus status;
  final int? score;
  final int? maxScore;
  final String? submittedAt;

  const _Assignment({
    required this.id,
    required this.title,
    required this.dueDate,
    required this.status,
    this.score,
    this.maxScore,
    this.submittedAt,
  });
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class StudentHistoryScreen extends StatefulWidget {
  final int studentId;
  final String studentName;
  final String studentAvatar;
  final int studentAge;
  final int studentGrade;
  final VoidCallback onBack;

  const StudentHistoryScreen({
    super.key,
    required this.studentId,
    required this.studentName,
    required this.studentAvatar,
    required this.studentAge,
    required this.studentGrade,
    required this.onBack,
  });

  @override
  State<StudentHistoryScreen> createState() => _StudentHistoryScreenState();
}

class _StudentHistoryScreenState extends State<StudentHistoryScreen> {
  _AssignmentStatus? _activeFilter; // null = all
  _Assignment? _selectedAssignment;

  static const List<_Assignment> _assignments = [
    _Assignment(
      id: 1,
      title: 'Phonics Practice Module',
      dueDate: 'Feb 28, 2026',
      status: _AssignmentStatus.completed,
      score: 10,
      maxScore: 10,
      submittedAt: 'Feb 27, 2026 at 3:45 PM',
    ),
    _Assignment(
      id: 2,
      title: 'Reading Comprehension Test',
      dueDate: 'Mar 2, 2026',
      status: _AssignmentStatus.completed,
      score: 8,
      maxScore: 10,
      submittedAt: 'Mar 1, 2026 at 2:15 PM',
    ),
    _Assignment(
      id: 3,
      title: 'Spelling Challenge',
      dueDate: 'Feb 25, 2026',
      status: _AssignmentStatus.completed,
      score: 9,
      maxScore: 10,
      submittedAt: 'Feb 24, 2026 at 11:20 AM',
    ),
    _Assignment(
      id: 4,
      title: 'Word Recognition Game',
      dueDate: 'Mar 10, 2026',
      status: _AssignmentStatus.pending,
    ),
    _Assignment(
      id: 5,
      title: 'Vowel Sound Practice',
      dueDate: 'Feb 20, 2026',
      status: _AssignmentStatus.overdue,
    ),
    _Assignment(
      id: 6,
      title: 'Story Writing Assignment',
      dueDate: 'Mar 15, 2026',
      status: _AssignmentStatus.pending,
    ),
    _Assignment(
      id: 7,
      title: 'Rhyming Words Quiz',
      dueDate: 'Feb 18, 2026',
      status: _AssignmentStatus.completed,
      score: 10,
      maxScore: 10,
      submittedAt: 'Feb 17, 2026 at 9:30 AM',
    ),
    _Assignment(
      id: 8,
      title: 'Sentence Building Exercise',
      dueDate: 'Mar 5, 2026',
      status: _AssignmentStatus.pending,
    ),
  ];

  // ── Helpers ──────────────────────────────────────────────────────────────────

  List<_Assignment> get _filtered => _activeFilter == null
      ? _assignments
      : _assignments.where((a) => a.status == _activeFilter).toList();

  int _count(_AssignmentStatus? s) => s == null
      ? _assignments.length
      : _assignments.where((a) => a.status == s).length;

  String get _firstName => widget.studentName.split(' ').first;

  // ── Badge style ───────────────────────────────────────────────────────────────

  ({Color bg, Color border, Color text, String label}) _badge(_Assignment a) {
    switch (a.status) {
      case _AssignmentStatus.completed:
        return (
        bg: const Color(0xFFD1FAE5),
        border: const Color(0xFFBBF7D0),
        text: const Color(0xFF065F46),
        label: a.score != null && a.maxScore != null
            ? '${a.score}/${a.maxScore}'
            : 'Completed',
        );
      case _AssignmentStatus.pending:
        return (
        bg: const Color(0xFFFEF3C7),
        border: const Color(0xFFFDE68A),
        text: const Color(0xFF92400E),
        label: 'Pending',
        );
      case _AssignmentStatus.overdue:
        return (
        bg: const Color(0xFFFEE2E2),
        border: const Color(0xFFFCA5A5),
        text: const Color(0xFF991B1B),
        label: 'Overdue',
        );
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // If assignment selected → show StudentWorkScreen
    if (_selectedAssignment != null) {
      final a = _selectedAssignment!;
      return StudentWorkScreen(
        studentName: widget.studentName,
        studentAvatar: widget.studentAvatar,
        turnedIn: a.status == _AssignmentStatus.completed,
        submittedAt: a.submittedAt,
        score: a.score,
        maxScore: a.maxScore,
        assignmentTitle: a.title,
        assignmentDueDate: a.dueDate,
        onBack: () => setState(() => _selectedAssignment = null),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _filtered.isEmpty
                  ? _buildEmptyState()
                  : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final filters = [
      (status: null,                          label: 'All'),
      (status: _AssignmentStatus.completed,   label: 'Completed'),
      (status: _AssignmentStatus.pending,     label: 'Pending'),
      (status: _AssignmentStatus.overdue,     label: 'Overdue'),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Column(
        children: [
          // Title row
          Row(
            children: [
              GestureDetector(
                onTap: widget.onBack,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.arrow_back,
                      size: 26, color: Color(0xFF6366F1)),
                ),
              ),
              Expanded(
                child: Text(
                  "$_firstName's Assignments",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF333333)),
                ),
              ),
              // Spacer to balance back button
              const SizedBox(width: 34),
            ],
          ),
          const SizedBox(height: 12),
          // Filter pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: filters.map((f) {
                final isActive = _activeFilter == f.status;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () =>
                        setState(() => _activeFilter = f.status),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: isActive
                            ? const Color(0xFF6366F1)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: isActive
                              ? const Color(0xFF6366F1)
                              : const Color(0xFFE5E7EB),
                          width: 2,
                        ),
                      ),
                      child: Text(
                        '${f.label} (${_count(f.status)})',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isActive
                              ? Colors.white
                              : const Color(0xFF6B7280),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ── List ──────────────────────────────────────────────────────────────────────

  Widget _buildList() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final a = _filtered[index];
        final b = _badge(a);
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 200 + index * 50),
          curve: Curves.easeOut,
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: GestureDetector(
            onTap: () => setState(() => _selectedAssignment = a),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: const Color(0xFFE5E7EB), width: 2),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title + due date
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.title,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF333333))),
                        const SizedBox(height: 6),
                        Text('Due: ${a.dueDate}',
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF6B7280))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Status badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: b.bg,
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: b.border, width: 2),
                    ),
                    child: Text(b.label,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: b.text)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Empty State ───────────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    final label = _activeFilter == null
        ? ''
        : _activeFilter == _AssignmentStatus.completed
        ? 'completed'
        : _activeFilter == _AssignmentStatus.pending
        ? 'pending'
        : 'overdue';
    return Center(
      child: Text(
        'No ${label.isNotEmpty ? '$label ' : ''}assignments found',
        style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: Color(0xFF9CA3AF)),
      ),
    );
  }
}