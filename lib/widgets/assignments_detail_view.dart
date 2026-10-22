import 'package:flutter/material.dart';

import '../services/recommendation_api_service.dart';
import 'recommendation_card.dart';

import '../theme/themed_colors.dart';
// ─── Data Model ───────────────────────────────────────────────────────────────

class Assignment {
  final String name;
  final int progress;
  final int aiScore;
  final int aiMaxScore;
  final String timeSpent;
  final String? deadline;
  final String? mistakes;
  final String? recommendations;

  const Assignment({
    required this.name,
    required this.progress,
    required this.aiScore,
    required this.aiMaxScore,
    required this.timeSpent,
    this.deadline,
    this.mistakes,
    this.recommendations,
  });
}

// ─── Tab Enum ─────────────────────────────────────────────────────────────────

enum AssignmentFilter { all, complete, inProgress, incomplete }

extension AssignmentFilterLabel on AssignmentFilter {
  String get label {
    switch (this) {
      case AssignmentFilter.all:        return 'All Assignments';
      case AssignmentFilter.complete:   return 'Complete';
      case AssignmentFilter.inProgress: return 'In Progress';
      case AssignmentFilter.incomplete: return 'Incomplete';
    }
  }
}

// ─── Widget ───────────────────────────────────────────────────────────────────

class AssignmentsDetailView extends StatefulWidget {
  final VoidCallback onBack;

  /// When set, the child's real recommendation is shown above the list.
  ///
  /// The per-assignment cards below it are still sample content; this puts
  /// the one genuinely computed suggestion at the top rather than leaving
  /// the whole screen fictional. Null (a caller with no child in context)
  /// leaves the screen exactly as it was.
  final String? childId;

  /// Used in the recommendation copy when available.
  final String? childName;

  const AssignmentsDetailView({
    super.key,
    required this.onBack,
    this.childId,
    this.childName,
  });

  @override
  State<AssignmentsDetailView> createState() => _AssignmentsDetailViewState();
}

class _AssignmentsDetailViewState extends State<AssignmentsDetailView>
    with SingleTickerProviderStateMixin {

  final Set<int> _expandedCards = {};
  AssignmentFilter _activeFilter = AssignmentFilter.all;

  Recommendation? _recommendation;
  late final AnimationController _headerAnim;
  late final Animation<Offset> _headerSlide;
  late final Animation<double> _headerFade;

  // ── Mock Data ───────────────────────────────────────────────────────────────

  static const List<Assignment> _allAssignments = [
    Assignment(
      name: 'Letter Recognition Practice',
      progress: 65,
      aiScore: 8,
      aiMaxScore: 10,
      timeSpent: '15 min',
      deadline: 'March 22, 2026',
      mistakes: 'Confusion between letters "b" and "d" appeared in 3 exercises. Some hesitation in recognizing reversed letters.',
      recommendations: 'Practice letter tracing with tactile materials. Use color-coded letters to distinguish similar shapes. Try mirror exercises to strengthen spatial awareness.',
    ),
    Assignment(
      name: 'Phonics Sound Blending',
      progress: 85,
      aiScore: 9,
      aiMaxScore: 10,
      timeSpent: '22 min',
      deadline: 'March 21, 2026',
      mistakes: 'Minor difficulties with multi-syllable words. Blending speed could be improved.',
      recommendations: 'Continue daily phonics practice. Use rhythm-based activities to improve blending fluency. Practice with word families (e.g., -at, -an, -ap).',
    ),
    Assignment(
      name: 'Reading Comprehension',
      progress: 42,
      aiScore: 6,
      aiMaxScore: 10,
      timeSpent: '18 min',
      deadline: 'March 23, 2026',
      mistakes: 'Struggled with inference questions. Had trouble identifying main ideas in longer passages.',
      recommendations: 'Read shorter passages first and gradually increase length. Practice summarizing stories in own words. Use visual aids and graphic organizers.',
    ),
    Assignment(
      name: 'Spelling Practice - Week 3',
      progress: 78,
      aiScore: 7,
      aiMaxScore: 10,
      timeSpent: '20 min',
      deadline: 'March 20, 2026',
      mistakes: 'Inconsistent spelling of words with silent letters. Missed 3 out of 10 words with "gh" pattern.',
      recommendations: 'Focus on spelling patterns with visual cues. Use mnemonic devices for silent letters. Practice with word games and interactive activities.',
    ),
    Assignment(
      name: 'Word Recognition Speed',
      progress: 90,
      aiScore: 9,
      aiMaxScore: 10,
      timeSpent: '12 min',
      deadline: 'March 19, 2026',
      mistakes: 'Excellent performance overall. Very minor hesitation on less common words.',
      recommendations: 'Maintain current practice level. Introduce slightly more challenging vocabulary to continue progress.',
    ),
  ];

  // ── Helpers ─────────────────────────────────────────────────────────────────

  AssignmentFilter _statusOf(Assignment a) {
    if (a.progress == 100) return AssignmentFilter.complete;
    if (a.progress == 0)   return AssignmentFilter.incomplete;
    return AssignmentFilter.inProgress;
  }

  List<Assignment> get _filtered => _allAssignments.where((a) {
    if (_activeFilter == AssignmentFilter.all) return true;
    return _statusOf(a) == _activeFilter;
  }).toList();

  // ── Lifecycle ────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _headerAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..forward();
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _headerAnim, curve: Curves.easeOut));
    _headerFade = CurvedAnimation(parent: _headerAnim, curve: Curves.easeOut);
    _loadRecommendation();
  }

  /// Reads the cached recommendation for this child. Opening a screen is
  /// never a trigger to recompute one — only a finished session is.
  Future<void> _loadRecommendation() async {
    final childId = widget.childId;
    if (childId == null || childId.isEmpty) return;
    final rec = await RecommendationApiService.fetch(childId);
    if (!mounted) return;
    setState(() => _recommendation = rec);
  }

  @override
  void dispose() {
    _headerAnim.dispose();
    super.dispose();
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final total      = _allAssignments.length;
    final complete   = _allAssignments.where((a) => a.progress == 100).length;
    final incomplete = _allAssignments.where((a) => a.progress == 0).length;
    final inProgress = _allAssignments.where((a) => a.progress > 0 && a.progress < 100).length;

    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF5F1E8)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────────────
              SlideTransition(
                position: _headerSlide,
                child: FadeTransition(
                  opacity: _headerFade,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Back button
                      TextButton.icon(
                        onPressed: widget.onBack,
                        icon: Icon(Icons.arrow_back,
                            size: 22, color: ThemedColors.fg(const Color(0xFF2D3748))),
                        label: Text(
                          'Back to Dashboard',
                          style: TextStyle(
                              fontSize: 16, color: ThemedColors.fg(const Color(0xFF2D3748))),
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 10),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'All Assignments',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(const Color(0xFF2D3748)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Complete overview of all assignments with AI insights',
                        style: TextStyle(
                            fontSize: 14, color: ThemedColors.fg(const Color(0xFF718096))),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // ── Stats Grid ──────────────────────────────────────────────────
              _AnimatedSection(
                delay: const Duration(milliseconds: 100),
                child: GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 2.2,
                  children: [
                    _StatCard(
                        label: 'Total Assignments',
                        value: '$total',
                        bg: ThemedColors.bg(const Color(0xFFFFFFFF)),
                        textColor: ThemedColors.fg(const Color(0xFF2D3748)),
                        labelColor: ThemedColors.fg(const Color(0xFF718096))),
                    _StatCard(
                        label: 'Complete',
                        value: '$complete',
                        bg: ThemedColors.bg(const Color(0xFFE6F9F0)),
                        textColor: ThemedColors.bg(const Color(0xFF48BB78)),
                        labelColor: ThemedColors.bg(const Color(0xFF48BB78))),
                    _StatCard(
                        label: 'Incomplete',
                        value: '$incomplete',
                        bg: ThemedColors.bg(const Color(0xFFF7FAFC)),
                        textColor: ThemedColors.fg(const Color(0xFF718096)),
                        labelColor: ThemedColors.fg(const Color(0xFF718096))),
                    _StatCard(
                        label: 'In Progress',
                        value: '$inProgress',
                        bg: ThemedColors.bg(const Color(0xFFEEF2FF)),
                        textColor: ThemedColors.bg(const Color(0xFF6366F1)),
                        labelColor: ThemedColors.bg(const Color(0xFF6366F1))),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // ── Filter Tabs ─────────────────────────────────────────────────
              _AnimatedSection(
                delay: const Duration(milliseconds: 200),
                child: SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: AssignmentFilter.values.map((filter) {
                      final isActive = _activeFilter == filter;
                      Color activeColor;
                      Color activeBg;
                      switch (filter) {
                        case AssignmentFilter.complete:
                          activeColor = ThemedColors.bg(const Color(0xFF48BB78));
                          activeBg   = ThemedColors.bg(const Color(0xFFE6F9F0));
                          break;
                        case AssignmentFilter.inProgress:
                          activeColor = ThemedColors.bg(const Color(0xFF6366F1));
                          activeBg   = ThemedColors.bg(const Color(0xFFEEF2FF));
                          break;
                        case AssignmentFilter.incomplete:
                          activeColor = ThemedColors.fg(const Color(0xFF718096));
                          activeBg   = ThemedColors.bg(const Color(0xFFF7FAFC));
                          break;
                        default:
                          activeColor = ThemedColors.bg(const Color(0xFF6366F1));
                          activeBg   = ThemedColors.bg(const Color(0xFFEEF2FF));
                      }
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => setState(
                                  () => _activeFilter = filter),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 10),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? activeBg
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Text(
                              filter.label,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: isActive
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: isActive
                                    ? activeColor
                                    : ThemedColors.fg(const Color(0xFF718096)),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // ── What to practise next ────────────────────────────────────────
              // The one genuinely computed item on this screen, above the
              // sample cards below it.
              if (_recommendation != null) ...[
                _AnimatedSection(
                  delay: const Duration(milliseconds: 100),
                  child: RecommendationCard(
                    recommendation: _recommendation!,
                    audience: RecommendationAudience.parent,
                    childId: widget.childId,
                    childName: widget.childName,
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // ── Assignments List ─────────────────────────────────────────────
              ..._filtered.asMap().entries.map((entry) {
                final i          = entry.key;
                final assignment = entry.value;
                return _AnimatedSection(
                  delay: Duration(milliseconds: 50 * i),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _AssignmentCard(
                      assignment: assignment,
                      isExpanded: _expandedCards.contains(i),
                      onToggle: () => setState(() {
                        _expandedCards.contains(i)
                            ? _expandedCards.remove(i)
                            : _expandedCards.add(i);
                      }),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Stat Card ────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color bg;
  final Color textColor;
  final Color labelColor;

  const _StatCard({
    required this.label,
    required this.value,
    required this.bg,
    required this.textColor,
    required this.labelColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(fontSize: 11, color: labelColor)),
          Text(value,
              style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: textColor)),
        ],
      ),
    );
  }
}

// ─── Assignment Card ──────────────────────────────────────────────────────────

class _AssignmentCard extends StatelessWidget {
  final Assignment assignment;
  final bool isExpanded;
  final VoidCallback onToggle;

  const _AssignmentCard({
    required this.assignment,
    required this.isExpanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(Colors.black).withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name + % row
          Row(
            children: [
              Expanded(
                child: Text(
                  assignment.name,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF333333))),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${assignment.progress}%',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF5B9BD5))),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: assignment.progress / 100,
              minHeight: 10,
              backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
              valueColor: AlwaysStoppedAnimation<Color>(ThemedColors.bg(const Color(0xFF5B9BD5))),
            ),
          ),

          const SizedBox(height: 12),

          // AI Score / Time / Deadline chips
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _InfoChip(
                  label: 'AI Score',
                  value:
                  '${assignment.aiScore}/${assignment.aiMaxScore}'),
              _InfoChip(label: 'Time', value: assignment.timeSpent),
              if (assignment.deadline != null)
                _InfoChip(
                    label: 'Deadline', value: assignment.deadline!),
            ],
          ),

          const SizedBox(height: 12),

          // Expandable Mistakes & Recommendations
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFFEF3E8)),
                border: Border.all(color: ThemedColors.line(const Color(0xFFFDE4C8))),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  // Toggle button
                  InkWell(
                    onTap: onToggle,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Mistakes & Recommendations',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: ThemedColors.fg(const Color(0xFF333333))),
                          ),
                          Icon(
                            isExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 22,
                            color: ThemedColors.fg(const Color(0xFF6B7280)),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Expanded content
                  AnimatedCrossFade(
                    firstChild: const SizedBox.shrink(),
                    secondChild: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Divider(
                              height: 1, color: ThemedColors.line(const Color(0xFFFDE4C8))),
                          const SizedBox(height: 10),
                          if (assignment.mistakes != null) ...[
                            Text('MISTAKES',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: ThemedColors.fg(const Color(0xFF6B7280)),
                                    letterSpacing: 0.5)),
                            const SizedBox(height: 4),
                            Text(assignment.mistakes!,
                                style: TextStyle(
                                    fontSize: 14,
                                    color: ThemedColors.fg(const Color(0xFF4A5568)),
                                    height: 1.6)),
                            const SizedBox(height: 10),
                          ],
                          if (assignment.recommendations != null) ...[
                            Text('RECOMMENDATIONS',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: ThemedColors.fg(const Color(0xFF6B7280)),
                                    letterSpacing: 0.5)),
                            const SizedBox(height: 4),
                            Text(assignment.recommendations!,
                                style: TextStyle(
                                    fontSize: 14,
                                    color: ThemedColors.fg(const Color(0xFF4A5568)),
                                    height: 1.6)),
                          ],
                        ],
                      ),
                    ),
                    crossFadeState: isExpanded
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    duration: const Duration(milliseconds: 200),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Info Chip ────────────────────────────────────────────────────────────────

class _InfoChip extends StatelessWidget {
  final String label;
  final String value;

  const _InfoChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
        children: [
          TextSpan(text: '$label: '),
          TextSpan(
            text: value,
            style: TextStyle(
                fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))),
          ),
        ],
      ),
    );
  }
}

// ─── Animated Section ─────────────────────────────────────────────────────────

class _AnimatedSection extends StatefulWidget {
  final Widget child;
  final Duration delay;

  const _AnimatedSection({required this.child, required this.delay});

  @override
  State<_AnimatedSection> createState() => _AnimatedSectionState();
}

class _AnimatedSectionState extends State<_AnimatedSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _fade  = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(
        begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

    Future.delayed(widget.delay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _fade,
    child: SlideTransition(position: _slide, child: widget.child),
  );
}