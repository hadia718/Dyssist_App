// lib/widgets/why_button.dart
//
// The shared "Why?" control. Built once, placed next to every piece of
// AI-driven content on the child-related screens: the parent dashboard's AI
// Insights and Recommendations tabs, the child's Today's Assignments card,
// and the teacher's student detail.
//
// ── The rule this widget exists to enforce ──────────────────────────────
//
// The popup is what puts your numbers in front of a parent, so every figure
// in it has to be traceable to `child_recommendations.metrics`. The backend
// hands the language model those stored figures and asks it to phrase them;
// it never asks the model to work out how the child is doing. This widget
// then shows the metrics *next to* the generated text, from the same object
// the model was given — so the wording and the numbers cannot drift apart.
//
// Two consequences worth not undoing later:
//   * The button is never hidden when there is no data. It explains the
//     absence honestly ("not enough practice yet to say").
//   * The window is always stated in words — "out of their last 20 tries" —
//     because an unqualified "52%" invites "out of what?".

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/recommendation_api_service.dart';

import '../theme/themed_colors.dart';
class WhyButton extends StatelessWidget {
  /// The row to explain. Either is enough; the id is preferred because it
  /// pins the explanation to the exact row the card was drawn from.
  final String? recommendationId;
  final String? childId;

  /// Explain one game on the learning path instead of the headline
  /// recommendation.
  final String? activityCode;

  /// Shown above the explanation so the parent can see what is being
  /// explained without scrolling back.
  final String? contextLine;

  /// The metrics the card itself was built from. Shown immediately while the
  /// text loads, and kept if the request fails.
  final RecommendationMetrics? metrics;

  /// Lets a parent type a follow-up, like the AI Buddy chat bubble.
  final bool allowFollowUp;

  final bool compact;
  final Color color;

  const WhyButton({
    super.key,
    this.recommendationId,
    this.childId,
    this.activityCode,
    this.contextLine,
    this.metrics,
    this.allowFollowUp = true,
    this.compact = false,
    this.color = const Color(0xFF6366F1),
  }) : assert(recommendationId != null || childId != null,
            'WhyButton needs a recommendationId or a childId');

  void _open(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WhyExplanationSheet(
        recommendationId: recommendationId,
        childId: childId,
        activityCode: activityCode,
        contextLine: contextLine,
        metrics: metrics,
        allowFollowUp: allowFollowUp,
        color: color,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return IconButton(
        onPressed: () => _open(context),
        tooltip: 'Why this suggestion?',
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        icon: Icon(Icons.help_outline, size: 18, color: color),
      );
    }

    return InkWell(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.help_outline, size: 15, color: color),
            const SizedBox(width: 5),
            Text(
              'Why?',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// The popup itself. Kept in this file so the button and the thing it opens
/// stay one unit — there is no second way to show an explanation.
class WhyExplanationSheet extends StatefulWidget {
  final String? recommendationId;
  final String? childId;
  final String? activityCode;
  final String? contextLine;
  final RecommendationMetrics? metrics;
  final bool allowFollowUp;
  final Color color;

  const WhyExplanationSheet({
    super.key,
    this.recommendationId,
    this.childId,
    this.activityCode,
    this.contextLine,
    this.metrics,
    this.allowFollowUp = true,
    this.color = const Color(0xFF6366F1),
  });

  @override
  State<WhyExplanationSheet> createState() => _WhyExplanationSheetState();
}

class _WhyExplanationSheetState extends State<WhyExplanationSheet> {
  final _questionController = TextEditingController();

  String? _explanation;
  String? _error;
  bool _loading = true;
  Map<String, dynamic> _metricsUsed = const {};

  /// Follow-up questions and their answers, oldest first. The first
  /// explanation stays put; answers appear under the question that asked
  /// them, so a parent can see their question was heard.
  final List<_FollowUp> _thread = [];
  bool get _asking => _thread.isNotEmpty && _thread.last.pending;

  @override
  void initState() {
    super.initState();
    _metricsUsed = widget.metrics?.raw ?? const {};
    _load();
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _load({String? question}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await RecommendationApiService.explain(
        recommendationId: widget.recommendationId,
        childId: widget.childId,
        activityCode: widget.activityCode,
        question: question,
      );
      if (!mounted) return;
      setState(() {
        _explanation = result.explanation;
        // Prefer what the backend says it used over what the card had, so
        // the numbers on screen are always the ones behind the words.
        if (result.metricsUsed.isNotEmpty) _metricsUsed = result.metricsUsed;
        _loading = false;
      });
    } on RecommendationApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.friendlyMessage;
        _loading = false;
      });
    }
  }

  Future<void> _ask() async {
    final q = _questionController.text.trim();
    if (q.isEmpty || _asking) return;
    _questionController.clear();
    // Everything said so far, so a follow-up like "and the second one?"
    // is understood. The opening explanation counts as the first answer.
    final history = <Map<String, String>>[
      if (_explanation != null && _explanation!.isNotEmpty)
        {'question': 'Why this suggestion?', 'answer': _explanation!},
      for (final f in _thread)
        if (f.answer != null) {'question': f.question, 'answer': f.answer!},
    ];
    final entry = _FollowUp(q);
    setState(() => _thread.add(entry));
    try {
      final result = await RecommendationApiService.explain(
        recommendationId: widget.recommendationId,
        childId: widget.childId,
        activityCode: widget.activityCode,
        question: q,
        history: history,
      );
      if (!mounted) return;
      setState(() {
        entry.answer = result.explanation;
        entry.pending = false;
      });
    } on RecommendationApiException catch (e) {
      if (!mounted) return;
      setState(() {
        entry.error = e.friendlyMessage;
        entry.pending = false;
      });
    }
  }

  Widget _threadBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in _thread) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 520),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(f.question,
                  style: TextStyle(fontSize: 14, color: ThemedColors.fg(Colors.white))),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 620),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                borderRadius: BorderRadius.circular(16),
              ),
              child: f.pending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      f.error ?? f.answer ?? '',
                      style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: f.error != null
                              ? ThemedColors.fg(const Color(0xFF92400E))
                              : ThemedColors.fg(const Color(0xFF374151))),
                    ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.92,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFE5E7EB)),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  children: [
                    _header(),
                    if (widget.contextLine != null) ...[
                      const SizedBox(height: 14),
                      _contextCard(widget.contextLine!),
                    ],
                    const SizedBox(height: 16),
                    _explanationBlock(),
                    const SizedBox(height: 16),
                    _metricsBlock(),
                    if (widget.allowFollowUp) ...[
                      _threadBlock(),
                      const SizedBox(height: 18),
                      _followUpField(),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      'Every number here comes from your child\'s saved practice '
                      'history, not from a guess.',
                      style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: widget.color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.psychology_alt, color: widget.color, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Why this suggestion?',
                  style:
                      TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text('Based on saved practice results',
                  style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
        ),
      ],
    );
  }

  Widget _contextCard(String line) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFF9FAFB)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
      ),
      child: Text(line,
          style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF374151)))),
    );
  }

  Widget _explanationBlock() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }
    if (_error != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ThemedColors.bg(const Color(0xFFFFF7ED)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.wifi_off, size: 18, color: ThemedColors.fg(const Color(0xFFF97316))),
            const SizedBox(width: 10),
            Expanded(
              child: Text(_error!,
                  style: TextStyle(
                      fontSize: 13, color: ThemedColors.fg(const Color(0xFF92400E)), height: 1.5)),
            ),
          ],
        ),
      );
    }
    return Text(
      _explanation ?? '',
      style: TextStyle(
          fontSize: 15, color: ThemedColors.fg(const Color(0xFF374151)), height: 1.6),
    );
  }

  /// The figures, shown next to the words they produced. This is the part
  /// that makes the popup auditable — a parent can see the count and the
  /// date, not just a percentage.
  Widget _metricsBlock() {
    final accuracy = _metricsUsed['accuracy'];
    final attempts = (_metricsUsed['attempts_counted'] as num?)?.toInt() ?? 0;
    final lastAt =
        DateTime.tryParse(_metricsUsed['last_attempt_at']?.toString() ?? '');

    // "All caught up" rows carry no single skill, only the ranking. Show the
    // measured skills from it rather than claiming there is nothing measured.
    if (accuracy == null && attempts == 0) {
      final measured = [
        for (final s in (_metricsUsed['ranking'] as List? ?? const []))
          if (s is Map && s['accuracy'] != null) s,
      ];
      if (measured.isNotEmpty) {
        return _numbersCard([
          for (final s in measured)
            (
              '${s['skill_display'] ?? s['skill_tag']}',
              '${s['accuracy']}% of the last ${s['attempts_counted']} tries',
            ),
        ]);
      }
    }

    if (accuracy == null && attempts == 0) {
      final minAttempts =
          (_metricsUsed['min_attempts'] as num?)?.toInt() ?? 8;
      return _numbersCard([
        ('Practice so far', 'not enough to measure yet'),
        ('Needed before we say anything', '$minAttempts recent tries'),
      ]);
    }

    return _numbersCard([
      if (accuracy != null)
        ('Accuracy', '$accuracy% of the last $attempts tries'),
      if (accuracy == null) ('Tries counted', '$attempts'),
      if (lastAt != null)
        ('Last practised', DateFormat('MMM d, yyyy').format(lastAt.toLocal())),
    ]);
  }

  Widget _numbersCard(List<(String, String)> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('THE NUMBERS BEHIND THIS',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: ThemedColors.fg(const Color(0xFF64748B)))),
          const SizedBox(height: 10),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ),
                  Expanded(
                    flex: 5,
                    child: Text(value,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF334155)))),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _followUpField() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _questionController,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _ask(),
            decoration: InputDecoration(
              hintText: 'Ask a follow-up question…',
              hintStyle:
                  TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB))),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB))),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: (_loading || _asking) ? null : _ask,
          style: IconButton.styleFrom(
            backgroundColor: widget.color,
            foregroundColor: ThemedColors.fg(Colors.white),
            disabledBackgroundColor: ThemedColors.bg(const Color(0xFFD1D5DB)),
          ),
          icon: const Icon(Icons.arrow_upward, size: 18),
        ),
      ],
    );
  }
}

/// One follow-up question in the popup and what came back for it.
class _FollowUp {
  final String question;
  String? answer;
  String? error;
  bool pending = true;

  _FollowUp(this.question);
}
