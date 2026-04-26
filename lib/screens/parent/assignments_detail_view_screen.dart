import 'package:flutter/material.dart';

// ─────────────────────────────────────────
// Data model
// ─────────────────────────────────────────
class _Assignment {
  final String name;
  final int progress;
  final int aiScore;
  final int aiMaxScore;
  final String timeSpent;
  final String? deadline;
  final String? mistakes;
  final String? recommendations;

  const _Assignment({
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

// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class AssignmentsDetailViewScreen extends StatefulWidget {
  const AssignmentsDetailViewScreen({super.key});

  @override
  State<AssignmentsDetailViewScreen> createState() =>
      _AssignmentsDetailViewScreenState();
}

class _AssignmentsDetailViewScreenState
    extends State<AssignmentsDetailViewScreen> {
  String _activeTab = 'all';
  final Set<int> _expanded = {};

  static const _assignments = [
    _Assignment(
      name: 'Letter Recognition Practice',
      progress: 65,
      aiScore: 8,
      aiMaxScore: 10,
      timeSpent: '15 min',
      deadline: 'March 22, 2026',
      mistakes:
      'Confusion between letters "b" and "d" appeared in 3 exercises. Some hesitation in recognizing reversed letters.',
      recommendations:
      'Practice letter tracing with tactile materials. Use color-coded letters to distinguish similar shapes. Try mirror exercises to strengthen spatial awareness.',
    ),
    _Assignment(
      name: 'Phonics Sound Blending',
      progress: 85,
      aiScore: 9,
      aiMaxScore: 10,
      timeSpent: '22 min',
      deadline: 'March 21, 2026',
      mistakes:
      'Minor difficulties with multi-syllable words. Blending speed could be improved.',
      recommendations:
      'Continue daily phonics practice. Use rhythm-based activities to improve blending fluency. Practice with word families (e.g., -at, -an, -ap).',
    ),
    _Assignment(
      name: 'Reading Comprehension',
      progress: 42,
      aiScore: 6,
      aiMaxScore: 10,
      timeSpent: '18 min',
      deadline: 'March 23, 2026',
      mistakes:
      'Struggled with inference questions. Had trouble identifying main ideas in longer passages.',
      recommendations:
      'Read shorter passages first and gradually increase length. Practice summarizing stories in own words. Use visual aids and graphic organizers.',
    ),
    _Assignment(
      name: 'Spelling Practice - Week 3',
      progress: 78,
      aiScore: 7,
      aiMaxScore: 10,
      timeSpent: '20 min',
      deadline: 'March 20, 2026',
      mistakes:
      'Inconsistent spelling of words with silent letters. Missed 3 out of 10 words with "gh" pattern.',
      recommendations:
      'Focus on spelling patterns with visual cues. Use mnemonic devices for silent letters. Practice with word games and interactive activities.',
    ),
    _Assignment(
      name: 'Word Recognition Speed',
      progress: 90,
      aiScore: 9,
      aiMaxScore: 10,
      timeSpent: '12 min',
      deadline: 'March 19, 2026',
      mistakes:
      'Excellent performance overall. Very minor hesitation on less common words.',
      recommendations:
      'Maintain current practice level. Introduce slightly more challenging vocabulary to continue progress.',
    ),
  ];

  // ── helpers ──
  String _status(int progress) {
    if (progress == 100) return 'complete';
    if (progress == 0) return 'incomplete';
    return 'in-progress';
  }

  List<_Assignment> get _filtered {
    if (_activeTab == 'all') return _assignments;
    return _assignments
        .where((a) => _status(a.progress) == _activeTab)
        .toList();
  }

  int get _total => _assignments.length;
  int get _complete =>
      _assignments.where((a) => a.progress == 100).length;
  int get _incomplete =>
      _assignments.where((a) => a.progress == 0).length;
  int get _inProgress =>
      _assignments
          .where((a) => a.progress > 0 && a.progress < 100)
          .length;

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F1E8),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              _buildStatsGrid(),
              const SizedBox(height: 24),
              _buildTabBar(),
              const SizedBox(height: 16),
              _buildList(),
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
          icon: const Icon(Icons.arrow_back,
              color: Color(0xFF2D3748), size: 22),
          label: const Text('Back to Dashboard',
              style: TextStyle(
                  color: Color(0xFF2D3748),
                  fontSize: 17,
                  fontWeight: FontWeight.w500)),
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                  horizontal: 8, vertical: 6)),
        ),
        const SizedBox(height: 16),
        const Text('All Assignments',
            style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: Color(0xFF2D3748))),
        const SizedBox(height: 4),
        const Text(
            'Complete overview of all assignments with AI insights',
            style:
            TextStyle(fontSize: 14, color: Color(0xFF718096))),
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
            Expanded(
              child: _statCard('Total Assignments', '$_total',
                  Colors.white, const Color(0xFF2D3748)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _statCard('Complete', '$_complete',
                  const Color(0xFFE6F9F0),
                  const Color(0xFF48BB78)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _statCard('Incomplete', '$_incomplete',
                  const Color(0xFFF7FAFC),
                  const Color(0xFF718096)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _statCard('In Progress', '$_inProgress',
                  const Color(0xFFEEF2FF),
                  const Color(0xFF6366F1)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _statCard(
      String label, String value, Color bg, Color textColor) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
              TextStyle(fontSize: 12, color: textColor)),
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
      ('all', 'All Assignments', const Color(0xFF6366F1),
      const Color(0xFFEEF2FF)),
      ('complete', 'Complete', const Color(0xFF48BB78),
      const Color(0xFFE6F9F0)),
      ('in-progress', 'In Progress', const Color(0xFF6366F1),
      const Color(0xFFEEF2FF)),
      ('incomplete', 'Incomplete', const Color(0xFF718096),
      const Color(0xFFF7FAFC)),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.map((tab) {
          final isActive = _activeTab == tab.$1;
          return GestureDetector(
            onTap: () =>
                setState(() => _activeTab = tab.$1),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(
                  horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: isActive
                    ? tab.$4
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text(
                tab.$2,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isActive
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: isActive
                      ? tab.$3
                      : const Color(0xFF718096),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ─────────────────────────────────────────
  // LIST
  // ─────────────────────────────────────────
  Widget _buildList() {
    final list = _filtered;
    if (list.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(48),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          'No assignments found in this category',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 17, color: Color(0xFF718096)),
        ),
      );
    }

    // Use original indices for expand tracking
    return Column(
      children: _assignments
          .asMap()
          .entries
          .where((e) =>
      _activeTab == 'all' ||
          _status(e.value.progress) == _activeTab)
          .map((e) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: _assignmentCard(e.key, e.value),
      ))
          .toList(),
    );
  }

  // ─────────────────────────────────────────
  // ASSIGNMENT CARD
  // ─────────────────────────────────────────
  Widget _assignmentCard(int index, _Assignment a) {
    final isExpanded = _expanded.contains(index);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name + percentage
          Row(
            children: [
              Expanded(
                child: Text(a.name,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333))),
              ),
              Text('${a.progress}%',
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF5B9BD5))),
            ],
          ),
          const SizedBox(height: 10),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: a.progress / 100,
              minHeight: 10,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: const AlwaysStoppedAnimation<Color>(
                  Color(0xFF5B9BD5)),
            ),
          ),
          const SizedBox(height: 12),
          // Meta row
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _meta('AI Score: ', '${a.aiScore}/${a.aiMaxScore}'),
              _meta('Time: ', a.timeSpent),
              if (a.deadline != null)
                _meta('Deadline: ', a.deadline!),
            ],
          ),
          const SizedBox(height: 14),
          // Expandable section
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3E8),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: const Color(0xFFFDE4C8)),
            ),
            child: Column(
              children: [
                // Toggle header
                GestureDetector(
                  onTap: () => setState(() {
                    if (isExpanded) {
                      _expanded.remove(index);
                    } else {
                      _expanded.add(index);
                    }
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      mainAxisAlignment:
                      MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                            'Mistakes & Recommendations',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF333333))),
                        Icon(
                          isExpanded
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          color: const Color(0xFF6B7280),
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
                // Expanded content
                if (isExpanded)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        14, 0, 14, 14),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        const Divider(
                            height: 1,
                            color: Color(0xFFFDE4C8)),
                        const SizedBox(height: 12),
                        if (a.mistakes != null) ...[
                          const Text('MISTAKES',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF6B7280),
                                  letterSpacing: 0.5)),
                          const SizedBox(height: 6),
                          Text(a.mistakes!,
                              style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF4A5568),
                                  height: 1.6)),
                          const SizedBox(height: 12),
                        ],
                        if (a.recommendations != null) ...[
                          const Text('RECOMMENDATIONS',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF6B7280),
                                  letterSpacing: 0.5)),
                          const SizedBox(height: 6),
                          Text(a.recommendations!,
                              style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF4A5568),
                                  height: 1.6)),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _meta(String label, String value) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 13),
        children: [
          TextSpan(
              text: label,
              style:
              const TextStyle(color: Color(0xFF6B7280))),
          TextSpan(
              text: value,
              style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF333333))),
        ],
      ),
    );
  }
}