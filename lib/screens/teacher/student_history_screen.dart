import 'package:flutter/material.dart';
import 'student_work_screen.dart';
import '../../services/dashboard_data_service.dart';
import '../../services/recommendation_api_service.dart';
import '../../widgets/recommendation_card.dart';
import 'package:intl/intl.dart';

import '../../theme/themed_colors.dart';
// ─── Data Model ───────────────────────────────────────────────────────────────

enum _AssignmentStatus { completed, pending, overdue }

class _Assignment {
  final String id;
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
  final String studentId;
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
  bool _isLoading = true;
  List<_Assignment> _realAssignments = [];

  /// This student's real recommendation.
  ///
  /// Open decision #4 of the shared contract, settled: the same endpoint,
  /// keyed by child. A teacher and a parent looking at the same student on
  /// the same day therefore read the identical row — which is the whole
  /// point of caching one recommendation per child rather than computing a
  /// teacher-flavoured one separately.
  Recommendation? _recommendation;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    try {
      final data = await dashboardDataService.getChildAssignments(widget.studentId);
      final recommendation =
          await RecommendationApiService.fetch(widget.studentId);
      if (!mounted) return;
      setState(() {
        _recommendation = recommendation;
        _realAssignments = data.map((a) {
          final completed = a['completed_at'] != null;
          return _Assignment(
            id: a['id'].toString(),
            title: 'Assessment Session',
            dueDate: 'N/A',
            status: completed ? _AssignmentStatus.completed : _AssignmentStatus.pending,
            score: (a['total_score'] as num?)?.toInt(),
            maxScore: 10, // Assuming 10 for now
            submittedAt: a['completed_at'] != null 
              ? DateFormat('MMM d, yyyy at h:mm a').format(DateTime.parse(a['completed_at']))
              : null,
          );
        }).toList();
      });
    } catch (e) {
      debugPrint('Error loading student history: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  List<_Assignment> get _filtered => _activeFilter == null
      ? _realAssignments
      : _realAssignments.where((a) => a.status == _activeFilter).toList();

  int _count(_AssignmentStatus? s) => s == null
      ? _realAssignments.length
      : _realAssignments.where((a) => a.status == s).length;

  String get _firstName => widget.studentName.split(' ').first;

  // ── Badge style ───────────────────────────────────────────────────────────────

  ({Color bg, Color border, Color text, String label}) _badge(_Assignment a) {
    switch (a.status) {
      case _AssignmentStatus.completed:
        return (
        bg: ThemedColors.bg(const Color(0xFFD1FAE5)),
        border: ThemedColors.bg(const Color(0xFFBBF7D0)),
        text: ThemedColors.bg(const Color(0xFF065F46)),
        label: a.score != null && a.maxScore != null
            ? '${a.score}/${a.maxScore}'
            : 'Completed',
        );
      case _AssignmentStatus.pending:
        return (
        bg: ThemedColors.bg(const Color(0xFFFEF3C7)),
        border: ThemedColors.bg(const Color(0xFFFDE68A)),
        text: ThemedColors.bg(const Color(0xFF92400E)),
        label: 'Pending',
        );
      case _AssignmentStatus.overdue:
        return (
        bg: ThemedColors.bg(const Color(0xFFFEE2E2)),
        border: ThemedColors.bg(const Color(0xFFFCA5A5)),
        text: ThemedColors.bg(const Color(0xFF991B1B)),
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
      backgroundColor: ThemedColors.bg(const Color(0xFFF9FAFB)),
      body: SafeArea(
        child: _isLoading 
          ? const Center(child: CircularProgressIndicator())
          // One scroll view, so the header scrolls away on short
          // (landscape) screens instead of squeezing the list.
          : RefreshIndicator(
              onRefresh: _loadHistory,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader()),
                  if (_recommendation != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        // Above the assignment list on purpose: what this student
                        // should work on next is the first thing a teacher opens
                        // this screen to find out.
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: RecommendationCard(
                          recommendation: _recommendation!,
                          audience: RecommendationAudience.teacher,
                          childId: widget.studentId,
                          childName: _firstName,
                        ),
                      ),
                    ),
                  if (_filtered.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyState(),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.all(16),
                      sliver: _buildList(),
                    ),
                ],
              ),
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
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Column(
        children: [
          // Title row
          Row(
            children: [
              GestureDetector(
                onTap: widget.onBack,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.arrow_back,
                      size: 26, color: ThemedColors.fg(const Color(0xFF6366F1))),
                ),
              ),
              Expanded(
                child: Text(
                  "$_firstName's Assignments",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333))),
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
                            ? ThemedColors.bg(const Color(0xFF6366F1))
                            : ThemedColors.bg(Colors.white),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: isActive
                              ? ThemedColors.line(const Color(0xFF6366F1))
                              : ThemedColors.line(const Color(0xFFE5E7EB)),
                          width: 2,
                        ),
                      ),
                      child: Text(
                        '${f.label} (${_count(f.status)})',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isActive
                              ? ThemedColors.fg(Colors.white)
                              : ThemedColors.fg(const Color(0xFF6B7280)),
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
    return SliverList.separated(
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
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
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
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: ThemedColors.fg(const Color(0xFF333333)))),
                        const SizedBox(height: 6),
                        Text('Due: ${a.dueDate}',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: ThemedColors.fg(const Color(0xFF6B7280)))),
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
        style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: ThemedColors.fg(const Color(0xFF9CA3AF))),
      ),
    );
  }
}