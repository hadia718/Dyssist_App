import 'package:flutter/material.dart';

import '../../theme/themed_colors.dart';
// ─── Screen ───────────────────────────────────────────────────────────────────

class StudentWorkScreen extends StatefulWidget {
  final String studentName;
  final String studentAvatar;
  final bool turnedIn;
  final String? submittedAt;
  final int? score;
  final int? maxScore;
  final String? assignmentTitle;
  final String? assignmentDueDate;
  final VoidCallback? onBack;

  const StudentWorkScreen({
    super.key,
    required this.studentName,
    required this.studentAvatar,
    required this.turnedIn,
    this.submittedAt,
    this.score,
    this.maxScore,
    this.assignmentTitle,
    this.assignmentDueDate,
    this.onBack,
  });

  @override
  State<StudentWorkScreen> createState() => _StudentWorkScreenState();
}

class _StudentWorkScreenState extends State<StudentWorkScreen> {
  late final TextEditingController _gradeCtrl;
  final TextEditingController _feedbackCtrl = TextEditingController();

  // ── Mock game results ────────────────────────────────────────────────────────
  static const _phonicsScore       = 85;
  static const _accuracy           = 92;
  static const _timeSpent          = '12 min';
  static const _questionsAttempted = 20;
  static const _questionsCorrect   = 17;
  static const _strengths = ['Initial sounds', 'Vowel recognition', 'Blending'];
  static const _needsWork = ['Complex consonants', 'Silent letters'];

  @override
  void initState() {
    super.initState();
    _gradeCtrl = TextEditingController(
        text: widget.score != null ? '${widget.score}' : '');
  }

  @override
  void dispose() {
    _gradeCtrl.dispose();
    _feedbackCtrl.dispose();
    super.dispose();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF9FAFB)),
      body: SafeArea(
        child: Column(
          children: [
            if (widget.onBack != null) _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildStudentHeader(),
                    const SizedBox(height: 20),
                    widget.turnedIn
                        ? _buildTurnedInContent()
                        : _buildMissingContent(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Top Header ────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: widget.onBack,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.arrow_back,
                  size: 26, color: ThemedColors.fg(const Color(0xFF6366F1))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.assignmentTitle ?? 'Assignment Review',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333))),
                ),
                if (widget.assignmentDueDate != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Due: ${widget.assignmentDueDate}',
                    style: TextStyle(
                        fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Student Header ────────────────────────────────────────────────────────

  Widget _buildStudentHeader() {
    final statusBg     = widget.turnedIn ? ThemedColors.bg(const Color(0xFFD1FAE5)) : ThemedColors.bg(const Color(0xFFFEE2E2));
    final statusBorder = widget.turnedIn ? ThemedColors.bg(const Color(0xFFBBF7D0)) : ThemedColors.bg(const Color(0xFFFCA5A5));

    return Container(
      padding: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
      ),
      child: Row(
        children: [
          // Avatar
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: statusBorder, width: 3),
            ),
            child: Center(
              child: Text(widget.studentAvatar,
                  style: const TextStyle(fontSize: 32)),
            ),
          ),
          const SizedBox(width: 14),
          // Name + submitted
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.studentName,
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(const Color(0xFF333333)))),
                if (widget.submittedAt != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.access_time,
                          size: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text('Submitted ${widget.submittedAt}',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: ThemedColors.fg(const Color(0xFF6B7280)))),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          // Submitted badge
          if (widget.turnedIn)
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFD1FAE5)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: ThemedColors.line(const Color(0xFFBBF7D0)), width: 2),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle,
                      size: 16, color: ThemedColors.fg(const Color(0xFF065F46))),
                  const SizedBox(width: 4),
                  Text('Submitted',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(const Color(0xFF065F46)))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── Turned In Content ─────────────────────────────────────────────────────

  Widget _buildTurnedInContent() {
    return Column(
      children: [
        _buildGameResultsCard(),
        const SizedBox(height: 16),
        _buildGradingCard(),
      ],
    );
  }

  // ── Game Results Card ─────────────────────────────────────────────────────

  Widget _buildGameResultsCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFF0F9FF)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFBAE6FD)), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('🎮 Phonics Game Results',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),

          // Score row
          Row(
            children: [
              Expanded(child: _scoreTile(
                  icon: Icons.emoji_events,
                  iconColor: ThemedColors.bg(const Color(0xFF0EA5E9)),
                  value: '$_phonicsScore',
                  label: 'Total Score')),
              const SizedBox(width: 10),
              Expanded(child: _scoreTile(
                  icon: Icons.star,
                  iconColor: ThemedColors.bg(const Color(0xFFF59E0B)),
                  value: '$_accuracy%',
                  label: 'Accuracy')),
              const SizedBox(width: 10),
              Expanded(child: _scoreTile(
                  icon: Icons.access_time,
                  iconColor: ThemedColors.bg(const Color(0xFF8B5CF6)),
                  value: _timeSpent,
                  label: 'Time Spent')),
            ],
          ),

          const SizedBox(height: 16),

          // Questions answered
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text('Questions Answered',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF333333)))),
              ),
              Text('$_questionsCorrect/$_questionsAttempted',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF0EA5E9)))),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(
                begin: 0,
                end: _questionsCorrect / _questionsAttempted),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOut,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: ThemedColors.bg(const Color(0xFFE0E7EB)),
                valueColor: AlwaysStoppedAnimation<Color>(
                    ThemedColors.bg(const Color(0xFF0EA5E9))),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Strengths & Needs Work
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _feedbackBox(
                title: '✅ Strengths',
                items: _strengths,
                bg: ThemedColors.bg(const Color(0xFFD1FAE5)),
                border: ThemedColors.bg(const Color(0xFFBBF7D0)),
                textColor: ThemedColors.bg(const Color(0xFF065F46)),
              )),
              const SizedBox(width: 10),
              Expanded(child: _feedbackBox(
                title: '📝 Needs Work',
                items: _needsWork,
                bg: ThemedColors.bg(const Color(0xFFFEF3C7)),
                border: ThemedColors.bg(const Color(0xFFFDE68A)),
                textColor: ThemedColors.bg(const Color(0xFF92400E)),
              )),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scoreTile({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, size: 24, color: iconColor),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: ThemedColors.fg(const Color(0xFF333333)),
                  height: 1)),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF6B7280)))),
        ],
      ),
    );
  }

  Widget _feedbackBox({
    required String title,
    required List<String> items,
    required Color bg,
    required Color border,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textColor)),
          const SizedBox(height: 8),
          ...items.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('• $item',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: textColor)),
          )),
        ],
      ),
    );
  }

  // ── Grading Card ──────────────────────────────────────────────────────────

  Widget _buildGradingCard() {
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
          Row(
            children: [
              Icon(Icons.emoji_events,
                  size: 20, color: ThemedColors.fg(const Color(0xFF6366F1))),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Grade Assignment',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(const Color(0xFF333333)))),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Score input
          Text('Score (out of 100)',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF6B7280)))),
          const SizedBox(height: 8),
          TextField(
            controller: _gradeCtrl,
            keyboardType: TextInputType.number,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: '85',
              hintStyle: TextStyle(color: ThemedColors.fg(const Color(0xFF9CA3AF))),
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Feedback input
          Row(
            children: [
              Icon(Icons.chat_bubble_outline,
                  size: 16, color: ThemedColors.fg(const Color(0xFF6B7280))),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Feedback for Student',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _feedbackCtrl,
            maxLines: 4,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText:
              'Great work on the phonics exercises! Keep practicing blending sounds...',
              hintStyle: TextStyle(
                  color: ThemedColors.fg(const Color(0xFF9CA3AF)), fontSize: 13),
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Save button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {},
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle,
                      size: 20, color: ThemedColors.fg(Colors.white)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text('Save Grade & Feedback',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: ThemedColors.fg(Colors.white))),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Missing Content ───────────────────────────────────────────────────────

  Widget _buildMissingContent() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFFEF3C7)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFFDE68A)), width: 2),
      ),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFFEE2E2)),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: ThemedColors.line(const Color(0xFFFCA5A5)), width: 3),
            ),
            child: const Center(
              child: Text('⏰', style: TextStyle(fontSize: 48)),
            ),
          ),
          const SizedBox(height: 16),
          Text('Work Not Submitted',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF92400E)))),
          const SizedBox(height: 8),
          Text(
            "${widget.studentName} hasn't turned in this assignment yet.",
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: ThemedColors.fg(const Color(0xFF92400E))),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {},
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemedColors.bg(Colors.white),
              foregroundColor: ThemedColors.bg(const Color(0xFF92400E)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                    color: ThemedColors.line(const Color(0xFFFDE68A)), width: 2),
              ),
              elevation: 0,
              padding: const EdgeInsets.symmetric(
                  horizontal: 24, vertical: 12),
            ),
            child: const Text('Send Reminder',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}