import 'package:flutter/material.dart';

import '../services/activity_service.dart';
import '../services/recommendation_api_service.dart';

import '../theme/themed_colors.dart';
/// The home screen's snapshot of where the child is up to.
///
/// Given a [childId] it shows real activities at the real level the child has
/// reached, read from `activity_progress` — never a fixed lock/unlock
/// pattern. Passing [recommendedActivityCode] lightly highlights the one
/// activity the Recommendation Engine suggests doing next; it changes what is
/// emphasised, never what is unlocked. Only Adaptive Difficulty unlocks a
/// level, and nothing here writes to progress.
class LearningPathPreview extends StatefulWidget {
  final Function(String, String)? onStationClick;

  /// Null falls back to the illustrative demo path below, which is what this
  /// screen showed before any of it was wired to real data.
  final String? childId;

  /// `activities.code` of the suggested next activity, if there is one.
  final String? recommendedActivityCode;

  /// The Recommendation Engine's ordered path: weak skills first, otherwise
  /// the most important skills. When given, the strip follows this order
  /// exactly and its first stop is the one starred.
  final List<LearningPathStop> path;

  const LearningPathPreview({
    super.key,
    this.onStationClick,
    this.childId,
    this.recommendedActivityCode,
    this.path = const [],
  });

  @override
  State<LearningPathPreview> createState() => _LearningPathPreviewState();
}

class _LearningPathPreviewState extends State<LearningPathPreview>
    with SingleTickerProviderStateMixin {
  late AnimationController _bounceController;
  late Animation<double> _bounceAnim;

  /// A small, recognisable face per activity. One that isn't listed still
  /// shows, with a neutral marker.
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

  List<Map<String, dynamic>> _stations = const [];
  bool _isRealPath = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _bounceAnim = Tween<double>(begin: 0, end: -8).animate(
      CurvedAnimation(parent: _bounceController, curve: Curves.easeInOut),
    );
    _loadPath();
  }

  @override
  void didUpdateWidget(LearningPathPreview old) {
    super.didUpdateWidget(old);
    if (old.childId != widget.childId ||
        old.recommendedActivityCode != widget.recommendedActivityCode ||
        !_samePath(old.path, widget.path)) {
      _loadPath();
    }
  }

  static bool _samePath(List<LearningPathStop> a, List<LearningPathStop> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].activityCode != b[i].activityCode ||
          a[i].levelNumber != b[i].levelNumber) {
        return false;
      }
    }
    return true;
  }

  Future<void> _loadPath() async {
    final childId = widget.childId;
    if (childId == null || childId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final summaries =
        await ActivityService.progressOverview(childId: childId);
    if (!mounted) return;

    if (widget.path.isNotEmpty) {
      _applyEnginePath(summaries);
      return;
    }
    if (summaries.isEmpty) {
      setState(() {
        _stations = const [];
        _isRealPath = false;
        _loading = false;
      });
      return;
    }

    // Furthest along first, so the strip reads as a journey. The suggested
    // activity is pulled to the front so it is visible without scrolling.
    final recommended = widget.recommendedActivityCode;
    summaries.sort((a, b) {
      if (a.code == recommended) return -1;
      if (b.code == recommended) return 1;
      final started = (b.hasStarted ? 1 : 0) - (a.hasStarted ? 1 : 0);
      if (started != 0) return started;
      return b.unlockedLevel.compareTo(a.unlockedLevel);
    });

    setState(() {
      _isRealPath = true;
      _loading = false;
      _stations = [
        for (final s in summaries.take(6))
          {
            'id': s.code,
            'name': s.name.isEmpty ? s.code.replaceAll('_', ' ') : s.name,
            'emoji': _emojiFor[s.code] ?? '🎲',
            'status': _statusFor(s),
            'sublabel': _sublabelFor(s),
            'recommended': s.code == recommended,
          },
      ];
    });
  }

  /// The engine's order, stop for stop. Every stop is playable — the engine
  /// only picks unlocked levels — so nothing here is drawn as locked.
  void _applyEnginePath(List<ActivityProgressSummary> summaries) {
    final byCode = {for (final s in summaries) s.code: s};
    setState(() {
      _isRealPath = true;
      _loading = false;
      _stations = [
        for (var i = 0; i < widget.path.length; i++)
          () {
            final stop = widget.path[i];
            final progress = byCode[stop.activityCode];
            return {
              'id': stop.activityCode,
              'name': stop.activityName.isNotEmpty
                  ? stop.activityName
                  : (progress?.name ?? stop.activityCode.replaceAll('_', ' ')),
              'emoji': _emojiFor[stop.activityCode] ?? '🎲',
              'status': i == 0
                  ? 'current'
                  : (progress?.isFullyCleared ?? false)
                      ? 'completed'
                      : 'open',
              'sublabel': stop.needsPractice
                  ? 'Practise · L${stop.levelNumber}'
                  : 'Level ${stop.levelNumber}',
              'recommended': i == 0,
            };
          }(),
      ];
    });
  }

  /// 'completed' once every level is cleared, 'current' for anything the
  /// child has started, 'locked' for what they have not opened yet.
  ///
  /// "locked" here means "not started": Level 1 of every activity is always
  /// available, so this dims what is untouched rather than barring it.
  String _statusFor(ActivityProgressSummary s) {
    if (s.isFullyCleared) return 'completed';
    if (s.hasStarted) return 'current';
    return 'locked';
  }

  String _sublabelFor(ActivityProgressSummary s) {
    if (s.isFullyCleared) return 'All done';
    if (s.hasStarted) return 'Level ${s.playableLevel}';
    return 'Not started';
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 180,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_stations.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: const Column(
          children: [
            Text('🗺️', style: TextStyle(fontSize: 34)),
            SizedBox(height: 8),
            Text('Your personalised path is getting ready',
                style: TextStyle(fontWeight: FontWeight.w700)),
            SizedBox(height: 4),
            Text('Complete some practice and Dyssist will build it from your learning data.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF6B7280))),
          ],
        ),
      );
    }
    return Column(
      children: [
        Container(
          height: 220,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [ThemedColors.bg(const Color(0xFFF0F9F4)), ThemedColors.bg(const Color(0xFFE8F4FD))],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(Colors.black).withOpacity(0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (int i = 0; i < _stations.length; i++) ...[
                    _buildStationCard(_stations[i]),
                    if (i < _stations.length - 1) _buildConnector(),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _recommendedName == null
              ? '🗺️ Tap a station to explore!'
              : '⭐ Suggested next: $_recommendedName',
          style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildConnector() {
    return SizedBox(
      width: 40,
      child: CustomPaint(
        size: const Size(40, 2),
        painter: _DashedLinePainter(),
      ),
    );
  }

  /// Display name of the suggested activity, once the real path has loaded.
  /// Null on the demo path, so the original hint text stays.
  String? get _recommendedName {
    if (!_isRealPath) return null;
    for (final s in _stations) {
      if (s['recommended'] == true) return s['name'] as String?;
    }
    return null;
  }

  Widget _buildStationCard(Map<String, dynamic> station) {
    final status = station['status'] as String;
    final isRecommended = station['recommended'] == true;
    // The suggestion is a highlight, not an unlock: a recommended activity
    // still draws with whatever status its real progress gives it.
    final isCurrent = status == 'current';
    final isCompleted = status == 'completed';
    final isLocked = status == 'locked';

    Color borderColor;
    Color sublabelColor;

    switch (status) {
      case 'completed':
        borderColor = ThemedColors.bg(const Color(0xFF6FCF97));
        sublabelColor = ThemedColors.bg(const Color(0xFF6FCF97));
        break;
      case 'current':
        borderColor = ThemedColors.bg(const Color(0xFFF59E0B));
        sublabelColor = ThemedColors.bg(const Color(0xFFF59E0B));
        break;
      default:
        borderColor = ThemedColors.fg(const Color(0xFF9CA3AF));
        sublabelColor = ThemedColors.fg(const Color(0xFF9CA3AF));
        break;
    }

    if (isRecommended) borderColor = ThemedColors.bg(const Color(0xFF6366F1));

    return GestureDetector(
      onTap: () => widget.onStationClick?.call(station['id'], status),
      child: Opacity(
        opacity: isLocked ? 0.7 : 1.0,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Bouncing pin for current
            if (isCurrent)
              Positioned(
                top: -28,
                left: 0,
                right: 0,
                child: AnimatedBuilder(
                  animation: _bounceAnim,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, _bounceAnim.value),
                    child: Center(
                      child: Icon(
                        Icons.location_pin,
                        color: ThemedColors.fg(const Color(0xFFFF6B6B)),
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),

            // Card
            Container(
              width: 90,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: 3),
                boxShadow: isCurrent
                    ? [
                  BoxShadow(
                    color: ThemedColors.bg(const Color(0xFFF59E0B)).withOpacity(0.25),
                    blurRadius: 0,
                    spreadRadius: 4,
                  ),
                ]
                    : [],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(station['emoji'], style: const TextStyle(fontSize: 28)),
                  const SizedBox(height: 4),
                  Text(
                    station['name'],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF333333)),
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    station['sublabel'],
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: sublabelColor,
                    ),
                  ),
                ],
              ),
            ),

            // Badge
            if (isCompleted)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(Colors.white),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.check_circle,
                      color: ThemedColors.fg(const Color(0xFF6FCF97)), size: 20),
                ),
              ),

            if (isLocked && !isRecommended)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(Colors.white),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.lock,
                      color: ThemedColors.fg(const Color(0xFF9CA3AF)), size: 16),
                ),
              ),

            if (isRecommended)
              Positioned(
                top: -6,
                right: -6,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFF6366F1)),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.star, color: ThemedColors.fg(Colors.white), size: 13),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ThemedColors.bg(const Color(0xFFC5D9E8))
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    double x = 0;
    const dashWidth = 4.0;
    const dashSpace = 4.0;

    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashWidth, 0), paint);
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}