// lib/widgets/ai_assistant_popup.dart

import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

import '../../theme/themed_colors.dart';
class AIAssistantPopup extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;

  const AIAssistantPopup({
    super.key,
    required this.isOpen,
    required this.onClose,
  });

  // 👇 static method goes HERE, inside widget class not State class
  static void show(BuildContext context) {
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => AIAssistantPopup(
        isOpen: true,
        onClose: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
  }

  @override
  State<AIAssistantPopup> createState() => _AIAssistantPopupState();
}

class _AIAssistantPopupState extends State<AIAssistantPopup>
    with SingleTickerProviderStateMixin {
  final TextEditingController _questionController = TextEditingController();
  late AnimationController _animController;
  late Animation<double> _scaleAnim;
  late Animation<double> _opacityAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _scaleAnim = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutBack),
    );
    _opacityAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));

    if (widget.isOpen) _animController.forward();
  }

  @override
  void didUpdateWidget(AIAssistantPopup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _animController.forward();
    } else if (!widget.isOpen && oldWidget.isOpen) {
      _animController.reverse();
    }
  }
  // Add this static method to call from anywhere
  static void show(BuildContext context) {
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => AIAssistantPopup(
        isOpen: true,
        onClose: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
  }
  @override
  void dispose() {
    _animController.dispose();
    _questionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen && _animController.isDismissed) {
      return const SizedBox.shrink();
    }

    return Positioned(
      bottom: 96,
      right: 24,
      child: AnimatedBuilder(
        animation: _animController,
        builder: (context, child) => Opacity(
          opacity: _opacityAnim.value,
          child: SlideTransition(
            position: _slideAnim,
            child: ScaleTransition(
              scale: _scaleAnim,
              alignment: Alignment.bottomRight,
              child: child,
            ),
          ),
        ),
        child: SizedBox(
          width: 360,
          child: Material(
            color: Colors.transparent,
            child: Container(
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: ThemedColors.bg(Colors.black).withOpacity(0.12),
                    blurRadius: 32,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildHeader(),
                    _buildContent(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      color: ThemedColors.bg(const Color(0xFF6366F1)),
      child: Row(
        children: [
          Icon(Icons.auto_awesome, color: ThemedColors.fg(Colors.white), size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'AI Learning Assistant',
              style: TextStyle(
                color: ThemedColors.fg(Colors.white),
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          GestureDetector(
            onTap: widget.onClose,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.close,
                  color: ThemedColors.fg(const Color(0xFF6366F1)), size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPriorityFocusSection(),
          const SizedBox(height: 16),
          _buildPositiveScoreSection(),
          const SizedBox(height: 16),
          _buildWeeklyGoalSection(),
          const SizedBox(height: 16),
          _buildAskQuestionSection(),
        ],
      ),
    );
  }

  // ── Priority Focus Areas ──────────────────────────────────────────────────

  Widget _buildPriorityFocusSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(Icons.track_changes,
                      color: ThemedColors.fg(const Color(0xFFE53E3E)), size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Priority Focus Areas:',
                      style: TextStyle(
                        color: ThemedColors.fg(const Color(0xFF2D3748)),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () {},
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'View All →',
                style: TextStyle(color: ThemedColors.fg(const Color(0xFF6366F1)), fontSize: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildInsightCard(
          bgColor: ThemedColors.bg(const Color(0xFFFFF5F5)),
          borderColor: ThemedColors.bg(const Color(0xFFE53E3E)),
          title: 'Letter "b" and "d" confusion detected',
          subtitle: 'Recommend: Letter Tracing (5 min/day)',
        ),
        const SizedBox(height: 8),
        _buildWhyButton(),
      ],
    );
  }

  // ── Positive Score ────────────────────────────────────────────────────────

  Widget _buildPositiveScoreSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.trending_up,
                color: ThemedColors.fg(const Color(0xFF38A169)), size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Phonological Awareness increased 3%',
                style: TextStyle(
                  color: ThemedColors.fg(const Color(0xFF2D3748)),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildInsightCard(
          bgColor: ThemedColors.bg(const Color(0xFFF0FFF4)),
          borderColor: ThemedColors.bg(const Color(0xFF38A169)),
          title: '1. Consider direct ownership → finish',
          subtitle: '2. 5 day practice streak maintained',
        ),
        const SizedBox(height: 8),
        _buildWhyButton(),
      ],
    );
  }

  // ── Weekly Goal ───────────────────────────────────────────────────────────

  Widget _buildWeeklyGoalSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.error_outline,
                color: ThemedColors.fg(const Color(0xFFE53E3E)), size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Weekly Goal Suggestion',
                style: TextStyle(
                  color: ThemedColors.fg(const Color(0xFF2D3748)),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Complete 3 letter tracing + 2 spelling games',
          style: TextStyle(color: ThemedColors.fg(const Color(0xFF718096)), fontSize: 13),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0))),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Accept Goal',
                  style:
                  TextStyle(color: ThemedColors.fg(const Color(0xFF718096)), fontSize: 13),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {},
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                foregroundColor: ThemedColors.fg(Colors.white),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 10),
              ),
              child: const Text('I Modify', style: TextStyle(fontSize: 13)),
            ),
          ],
        ),
      ],
    );
  }

  // ── Ask Question ──────────────────────────────────────────────────────────

  Widget _buildAskQuestionSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.send, color: ThemedColors.fg(const Color(0xFF6366F1)), size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Send New question...',
                style: TextStyle(
                  color: ThemedColors.fg(const Color(0xFF2D3748)),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          "Quick examples: 'What's my child's current level?' · 'Suggest activities for reading'",
          style: TextStyle(color: ThemedColors.fg(const Color(0xFF718096)), fontSize: 11),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _questionController,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                  "Ask a question about your child's progress...",
                  hintStyle: TextStyle(
                      color: ThemedColors.fg(const Color(0xFFB0B0B0)), fontSize: 12),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                    BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0))),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                    BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0))),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                    BorderSide(color: ThemedColors.line(const Color(0xFF6366F1))),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                _questionController.clear();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                foregroundColor: ThemedColors.fg(Colors.white),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.all(14),
                minimumSize: Size.zero,
              ),
              child: const Icon(Icons.send, size: 18),
            ),
          ],
        ),
      ],
    );
  }

  // ── Shared helpers ────────────────────────────────────────────────────────

  Widget _buildInsightCard({
    required Color bgColor,
    required Color borderColor,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: borderColor, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  color: ThemedColors.fg(const Color(0xFF2D3748)), fontSize: 13)),
          const SizedBox(height: 4),
          Text(subtitle,
              style: TextStyle(
                  color: ThemedColors.fg(const Color(0xFF718096)), fontSize: 11)),
        ],
      ),
    );
  }

  Widget _buildWhyButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: () {},
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: ThemedColors.line(const Color(0xFF6366F1))),
          foregroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8)),
          padding: const EdgeInsets.symmetric(vertical: 8),
        ),
        child: const Text('? Why?', style: TextStyle(fontSize: 13)),
      ),
    );
  }
}