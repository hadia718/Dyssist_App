// lib/widgets/recommendation_card.dart
//
// The one place a recommendation is rendered. Used by the child's home
// screen, the parent dashboard's Recommendations and AI Insights tabs, and
// the teacher's student detail — so a suggestion reads the same wherever it
// appears, and there is no second copy to forget to update.
//
// All three statuses get a real card, not an error and not a spinner:
//
//   ok                 the suggestion, with the numbers behind it
//   insufficient_data  "not enough practice yet", which a new child will see
//   all_mastered       "nothing needs extra practice", which is good news
//
// That completeness is the point. Without it a brand-new child sees either
// an empty box or a false "needs practice" claim.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_router.dart';
import '../services/recommendation_api_service.dart';
import 'why_button.dart';

import '../theme/themed_colors.dart';
/// How much of the card to draw. The child's home card is deliberately
/// quieter than the parent's — a 52% accuracy figure belongs on the parent's
/// dashboard, not on a seven-year-old's home screen.
enum RecommendationAudience { child, parent, teacher }

class RecommendationCard extends StatelessWidget {
  final Recommendation recommendation;
  final RecommendationAudience audience;

  /// Shows a "Start" button that opens the recommended activity.
  final bool showStartAction;

  /// Passed through to the game when [showStartAction] launches it.
  final String? childId;

  /// Name used in the copy. Falls back to neutral wording when absent.
  final String? childName;

  const RecommendationCard({
    super.key,
    required this.recommendation,
    this.audience = RecommendationAudience.parent,
    this.showStartAction = false,
    this.childId,
    this.childName,
  });

  bool get _isChild => audience == RecommendationAudience.child;

  Color get _accent => switch (recommendation.status) {
        RecommendationStatus.ok => ThemedColors.bg(const Color(0xFF6366F1)),
        RecommendationStatus.allMastered => ThemedColors.bg(const Color(0xFF10B981)),
        RecommendationStatus.insufficientData => ThemedColors.fg(const Color(0xFF9CA3AF)),
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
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
          _headerRow(),
          const SizedBox(height: 12),
          ...switch (recommendation.status) {
            RecommendationStatus.ok => _okBody(context),
            RecommendationStatus.allMastered => _allMasteredBody(),
            RecommendationStatus.insufficientData => _insufficientBody(),
          },
          if (recommendation.isStale) ...[
            const SizedBox(height: 10),
            _stalenessNote(),
          ],
        ],
      ),
    );
  }

  Widget _headerRow() {
    final title = switch (recommendation.status) {
      RecommendationStatus.ok =>
        _isChild ? 'Try this next' : 'What to practise next',
      RecommendationStatus.allMastered => 'All caught up',
      RecommendationStatus.insufficientData => 'Just getting started',
    };

    final icon = switch (recommendation.status) {
      RecommendationStatus.ok => Icons.lightbulb_outline,
      RecommendationStatus.allMastered => Icons.verified_outlined,
      RecommendationStatus.insufficientData => Icons.hourglass_empty,
    };

    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _accent.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: _accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ThemedColors.fg(const Color(0xFF333333))),
          ),
        ),
        // The "Why?" button is present in every state, including the ones
        // with nothing to recommend — explaining the absence honestly is
        // more use to a parent than hiding the control.
        if (!_isChild)
          WhyButton(
            recommendationId: recommendation.id,
            childId: recommendation.childId.isEmpty
                ? childId
                : recommendation.childId,
            contextLine: recommendation.reasonShort,
            metrics: recommendation.metrics,
            color: _accent,
          ),
      ],
    );
  }

  List<Widget> _okBody(BuildContext context) {
    final skill = recommendation.skillDisplay ?? 'this skill';
    final name = childName;

    return [
      Text(
        _isChild
            ? 'Let\'s work on ${_childFriendly(skill)}.'
            : '${name ?? 'Your child'} would get the most out of practising '
                '$skill right now.',
        style: TextStyle(
            fontSize: 15, color: ThemedColors.fg(const Color(0xFF374151)), height: 1.5),
      ),
      const SizedBox(height: 12),
      _activityChip(),
      // A percentage belongs on a grown-up's screen. The child gets the
      // suggestion; the reasoning behind it stays with the parent.
      if (!_isChild) ...[
        const SizedBox(height: 12),
        _metricsLine(),
        if (recommendation.reasonShort != null) ...[
          const SizedBox(height: 8),
          Text(
            recommendation.reasonShort!,
            style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
          ),
        ],
      ],
      if (showStartAction) ...[
        const SizedBox(height: 14),
        _startButton(context),
      ],
    ];
  }

  List<Widget> _allMasteredBody() => [
        Text(
          _isChild
              ? 'You\'re on top of everything right now. Pick any game you like!'
              : '${childName ?? 'Your child'} isn\'t struggling with anything '
                  'measurable at the moment — every skill with enough recent '
                  'practice behind it is above the threshold where we\'d '
                  'suggest extra work.',
          style: TextStyle(
              fontSize: 15, color: ThemedColors.fg(const Color(0xFF374151)), height: 1.5),
        ),
      ];

  List<Widget> _insufficientBody() => [
        Text(
          _isChild
              ? 'Play a few more rounds and I\'ll have a tip for you!'
              : 'There isn\'t enough practice history yet to point at anything '
                  'specific. A skill needs a handful of recent tries before '
                  'we\'ll say how it\'s going — that\'s deliberate, so a new '
                  'child is never labelled as struggling on thin evidence.',
          style: TextStyle(
              fontSize: 15, color: ThemedColors.fg(const Color(0xFF374151)), height: 1.5),
        ),
      ];

  Widget _activityChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _accent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _accent.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.sports_esports_outlined, size: 16, color: _accent),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              recommendation.activityLabel,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600, color: _accent),
            ),
          ),
        ],
      ),
    );
  }

  /// The accuracy, always with what it's out of. An unqualified "52%"
  /// invites "out of what?", and the answer has to be visible.
  Widget _metricsLine() {
    final sentence = recommendation.metrics.accuracySentence;
    if (sentence == null) return const SizedBox.shrink();

    final last = recommendation.metrics.lastAttemptAt;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.insights, size: 15, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            last == null
                ? sentence
                : '$sentence · last practised '
                    '${DateFormat('MMM d').format(last.toLocal())}',
            style: TextStyle(fontSize: 12.5, color: ThemedColors.fg(const Color(0xFF6B7280))),
          ),
        ),
      ],
    );
  }

  Widget _stalenessNote() {
    final at = recommendation.computedAt;
    if (at == null) return const SizedBox.shrink();
    return Text(
      // Shown rather than hidden: stale but honest beats blank.
      'As of ${DateFormat('MMM d, yyyy').format(at.toLocal())}',
      style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
    );
  }

  Widget _startButton(BuildContext context) {
    final route = AppRoutes.routeForActivity(recommendation.activityCode);
    // No screen plays this code — better to show no button than a dead end.
    if (route == null) return const SizedBox.shrink();

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: () => AppRoutes.openActivity(
          context,
          recommendation.activityCode,
          childId: childId,
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: ThemedColors.fg(Colors.white),
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(
          _isChild ? 'LET\'S GO' : 'Open ${recommendation.activityName ?? 'activity'}',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// The registry's parent-facing wording is already plain English; this
  /// only trims the trailing examples that read as clutter to a child.
  String _childFriendly(String display) {
    final cut = display.indexOf(' like ');
    return cut == -1 ? display : display.substring(0, cut);
  }
}

/// Drop-in loader: fetches the cached row and renders the card.
///
/// Fetching, never recomputing — opening a screen is not a trigger. The only
/// thing that recomputes a recommendation is a finished session.
class RecommendationCardLoader extends StatefulWidget {
  final String childId;
  final String? childName;
  final RecommendationAudience audience;
  final bool showStartAction;

  const RecommendationCardLoader({
    super.key,
    required this.childId,
    this.childName,
    this.audience = RecommendationAudience.parent,
    this.showStartAction = false,
  });

  @override
  State<RecommendationCardLoader> createState() =>
      _RecommendationCardLoaderState();
}

class _RecommendationCardLoaderState extends State<RecommendationCardLoader> {
  late Future<Recommendation> _future;

  @override
  void initState() {
    super.initState();
    _future = RecommendationApiService.fetch(widget.childId);
  }

  @override
  void didUpdateWidget(RecommendationCardLoader old) {
    super.didUpdateWidget(old);
    if (old.childId != widget.childId) {
      _future = RecommendationApiService.fetch(widget.childId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Recommendation>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _CardSkeleton();
        }
        // fetch() already degrades to the cached row and then to the
        // insufficient-data state, so there is no error branch to draw —
        // a parent always gets a real card.
        final rec = snapshot.data ??
            Recommendation.insufficient(widget.childId);
        return RecommendationCard(
          recommendation: rec,
          audience: widget.audience,
          showStartAction: widget.showStartAction,
          childId: widget.childId,
          childName: widget.childName,
        );
      },
    );
  }
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 132,
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
      ),
      child: const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ),
    );
  }
}
