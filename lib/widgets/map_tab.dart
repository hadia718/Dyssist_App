// lib/widgets/map_tab.dart

import 'package:flutter/material.dart';

import '../services/activity_service.dart';
import '../services/recommendation_api_service.dart';
import 'learn_tab.dart' show Activity, Difficulty;
import '../theme/themed_colors.dart';

/// Full learning-path view.
///
/// This is intentionally an extension of the compact LearningPathPreview on
/// Home: it uses the exact same recommendation-engine path/order instead of a
/// second hard-coded sequence of activities.
class MapTabView extends StatefulWidget {
  final String childId;
  final List<LearningPathStop> path;
  final String? recommendedActivityCode;
  final Future<void> Function(Activity activity)? onSelectActivity;
  final VoidCallback? onBack;
  final VoidCallback? onOpenAI;

  const MapTabView({
    super.key,
    required this.childId,
    this.path = const [],
    this.recommendedActivityCode,
    this.onSelectActivity,
    this.onBack,
    this.onOpenAI,
  });

  @override
  State<MapTabView> createState() => _MapTabViewState();
}

class _MapTabViewState extends State<MapTabView> {
  bool _loading = true;
  List<ActivityProgressSummary> _progress = const [];

  static const Map<String, String> _emojiFor = {
    'sound_smash': '💥',
    'sound_detective': '🕵️',
    'letter_trace': '✏️',
    'reading_time': '📚',
    'pattern_detective': '🔍',
    'word_vines': '🌿',
    'fill_the_blank': '🧩',
    'rhyme_match': '🎵',
    'odd_one_out': '🎯',
    'monster_names': '👾',
    'beat_your_score': '⏱️',
    'word_machine': '⚙️',
    'sound_to_spell': '🔤',
    'sight_word_flash': '⭐',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MapTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.childId != widget.childId ||
        _pathChanged(oldWidget.path, widget.path) ||
        oldWidget.recommendedActivityCode != widget.recommendedActivityCode) {
      _load();
    }
  }


  bool _pathChanged(List<LearningPathStop> a, List<LearningPathStop> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].activityCode != b[i].activityCode ||
          a[i].levelNumber != b[i].levelNumber ||
          a[i].kind != b[i].kind) {
        return true;
      }
    }
    return false;
  }

  Future<void> _load() async {
    if (widget.childId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final rows = await ActivityService.progressOverview(childId: widget.childId);
    if (!mounted) return;
    setState(() {
      _progress = rows;
      _loading = false;
    });
  }

  ActivityProgressSummary? _progressFor(String code) {
    for (final row in _progress) {
      if (row.code == code) return row;
    }
    return null;
  }

  List<LearningPathStop> get _effectivePath {
    if (widget.path.isNotEmpty) return widget.path;

    // Old cached recommendations may not contain learning_path yet. In that
    // case show real activity progress only; never fall back to dummy stations.
    return [
      for (final p in _progress)
        LearningPathStop(
          activityCode: p.code,
          activityName: p.name,
          levelNumber: p.playableLevel,
          kind: p.hasStarted ? 'keep_practising' : 'core_skill',
          reason: p.hasStarted
              ? 'Continue from your current progress.'
              : 'Available for practice.',
        ),
    ];
  }

  Activity _activityFor(LearningPathStop stop) {
    final code = stop.activityCode;
    final title = stop.activityName.isNotEmpty
        ? stop.activityName
        : activityDisplayName(code);
    final emoji = _emojiFor[code] ?? '🎲';

    int id = switch (code) {
      'letter_trace' => 1,
      'rhyme_match' => 7,
      'odd_one_out' => 8,
      'pattern_detective' => 16,
      'word_vines' => 17,
      'fill_the_blank' => 21,
      'sound_smash' => 22,
      'reading_time' => 23,
      'sound_detective' => 24,
      'monster_names' => 100,
      'beat_your_score' => 101,
      'word_machine' => 102,
      'sound_to_spell' => 103,
      'sight_word_flash' => 104,
      _ => 999,
    };

    String category = switch (code) {
      'letter_trace' => 'Writing',
      'sound_smash' || 'sound_detective' || 'rhyme_match' || 'odd_one_out' => 'Sounds',
      'pattern_detective' => 'Letters',
      _ => 'Reading',
    };

    return Activity(
      id: id,
      title: title,
      category: category,
      emoji: emoji,
      duration: 'Practice',
      points: 0,
      difficulty: Difficulty.easy,
      isLocked: false,
      color: const Color(0xFFE8F4FD),
    );
  }

  Future<void> _play(LearningPathStop stop) async {
    if (widget.onSelectActivity == null) return;
    await widget.onSelectActivity!(_activityFor(stop));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final path = _effectivePath;
    final completed = path.where((s) => _progressFor(s.activityCode)?.isFullyCleared == true).length;

    return Container(
      color: ThemedColors.bg(const Color(0xFFF8F9FC)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 110),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.onBack != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: widget.onBack,
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
                      label: const Text('Back'),
                      style: TextButton.styleFrom(
                        foregroundColor: ThemedColors.fg(const Color(0xFF6366F1)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                _header(path.length, completed),
                const SizedBox(height: 22),
                if (path.isEmpty)
                  _emptyState()
                else
                  ...[
                    for (var i = 0; i < path.length; i++) ...[
                      _pathCard(path[i], i),
                      if (i != path.length - 1) _connector(i),
                    ],
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(int total, int completed) {
    final progress = total == 0 ? 0.0 : completed / total;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            ThemedColors.bg(const Color(0xFF6366F1)),
            ThemedColors.bg(const Color(0xFF8B5CF6)),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your Recommended Learning Path',
            style: TextStyle(
              color: ThemedColors.fg(Colors.white),
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'This is the full version of the path shown on Home. The order comes from your recommendation engine and updates as you practise.',
            style: TextStyle(
                color: ThemedColors.fg(const Color(0xFFEDE9FE)), height: 1.45),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                '$completed/$total completed',
                style: TextStyle(
                    color: ThemedColors.fg(Colors.white),
                    fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 10,
                    backgroundColor: ThemedColors.bg(Colors.white).withOpacity(0.3),
                    valueColor: AlwaysStoppedAnimation<Color>(
                        ThemedColors.bg(Colors.white)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
      ),
      child: Column(
        children: [
          const Text('🗺️', style: TextStyle(fontSize: 42)),
          const SizedBox(height: 10),
          Text('Your learning path is getting ready',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF1F2937)))),
          const SizedBox(height: 6),
          Text(
            'Complete a little practice and Dyssist will build a personalised path from your learning data.',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _pathCard(LearningPathStop stop, int index) {
    final progress = _progressFor(stop.activityCode);
    final completed = progress?.isFullyCleared ?? false;
    final recommended = index == 0 || stop.activityCode == widget.recommendedActivityCode;
    final border = recommended
        ? ThemedColors.line(const Color(0xFF6366F1))
        : completed
        ? ThemedColors.line(const Color(0xFF10B981))
        : ThemedColors.line(const Color(0xFFE5E7EB));

    final reason = stop.reason.trim().isNotEmpty
        ? stop.reason.trim()
        : (stop.skillDisplay?.trim().isNotEmpty == true
        ? 'Practise ${stop.skillDisplay}.'
        : 'Continue practising this skill.');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _play(stop),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border, width: recommended ? 2.5 : 1.5),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(Colors.black).withOpacity(.045),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: recommended
                      ? ThemedColors.bg(const Color(0xFFEEF2FF))
                      : completed
                      ? ThemedColors.bg(const Color(0xFFECFDF5))
                      : ThemedColors.bg(const Color(0xFFF8FAFC)),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(_emojiFor[stop.activityCode] ?? '🎲',
                    style: const TextStyle(fontSize: 28)),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${index + 1}. ${stop.activityName.isEmpty ? activityDisplayName(stop.activityCode) : stop.activityName}',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: ThemedColors.fg(const Color(0xFF1F2937)),
                          ),
                        ),
                        if (recommended)
                          _pill(
                              '★ Recommended',
                              ThemedColors.bg(const Color(0xFFEEF2FF)),
                              ThemedColors.fg(const Color(0xFF4F46E5))),
                        if (completed)
                          _pill(
                              '✓ Completed',
                              ThemedColors.bg(const Color(0xFFECFDF5)),
                              ThemedColors.fg(const Color(0xFF059669))),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${stop.kindLabel} • Level ${stop.levelNumber}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF6B7280)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      reason,
                      style: TextStyle(
                        color: ThemedColors.fg(const Color(0xFF6B7280)),
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Icon(Icons.play_circle_fill_rounded,
                    color: ThemedColors.fg(const Color(0xFF6366F1)), size: 30),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _connector(int index) {
    return Padding(
      padding: const EdgeInsets.only(left: 43),
      child: Container(
        width: 3,
        height: 24,
        decoration: BoxDecoration(
          color: index == 0
              ? ThemedColors.bg(const Color(0xFF818CF8))
              : ThemedColors.line(const Color(0xFFDDE3EE)),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
