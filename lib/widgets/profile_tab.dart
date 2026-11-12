// lib/widgets/profile_tab.dart

import 'package:flutter/material.dart';
import '../services/child_service.dart';
import '../services/achievement_service.dart';

import '../theme/themed_colors.dart';
// ─── ProfileTabView ───────────────────────────────────────────────────────────

class ProfileTabView extends StatelessWidget {
  final int level;
  final int points;
  final int streak;
  final double levelProgress;
  final int pointsToNextLevel;
  final int activitiesThisWeek;
  final int learningMinutesThisWeek;
  final VoidCallback? onLevelTap;
  final VoidCallback? onPointsTap;
  final VoidCallback? onStreakTap;
  final List<ChildAchievement> recentAchievements;
  final VoidCallback? onViewAllBadges;

  const ProfileTabView({
    super.key,
    required this.level,
    required this.points,
    required this.streak,
    required this.levelProgress,
    required this.pointsToNextLevel,
    required this.activitiesThisWeek,
    required this.learningMinutesThisWeek,
    this.onLevelTap,
    this.onPointsTap,
    this.onStreakTap,
    this.recentAchievements = const [],
    this.onViewAllBadges,
  });

  @override
  Widget build(BuildContext context) {
    final stats = [
      _StatItem(label: 'Level',       value: '$level',        emoji: '📊', color: ThemedColors.bg(const Color(0xFFD6E9F8))),
      _StatItem(label: 'Star-Shards', value: _fmt(points),    emoji: '⭐', color: ThemedColors.bg(const Color(0xFFFFF9E6))),
      _StatItem(label: 'Day Streak',  value: '$streak days',  emoji: '🔥', color: ThemedColors.bg(const Color(0xFFFFE5DC))),
    ];

    return Container(
      color: ThemedColors.bg(const Color(0xFFF8F9FC)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            _Header(),
            const SizedBox(height: 20),

            // Profile card
            _ProfileCard(level: level),
            const SizedBox(height: 24),

            // Stats row
            _StatsRow(
              stats: stats,
              onTaps: [onLevelTap, onPointsTap, onStreakTap],
            ),
            const SizedBox(height: 24),

            // Progress section
            _ProgressSection(
              level: level,
              progress: levelProgress,
              pointsToNextLevel: pointsToNextLevel,
              activitiesThisWeek: activitiesThisWeek,
              learningMinutesThisWeek: learningMinutesThisWeek,
            ),
            const SizedBox(height: 24),

            // Recent badges
            _RecentBadgesCard(
              achievements: recentAchievements,
              onViewAll: onViewAllBadges,
            ),
            const SizedBox(height: 24),

            // Motivational quote
            _MotivationalCard(),
          ],
        ),
      ),
    );
  }

  // Format integer with comma separator (e.g. 1250 → "1,250")
  static String _fmt(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

// ─── Data class ───────────────────────────────────────────────────────────────

class _StatItem {
  final String label;
  final String value;
  final String emoji;
  final Color color;

  const _StatItem({
    required this.label,
    required this.value,
    required this.emoji,
    required this.color,
  });
}

// ─── _Header ─────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '👤 My Profile',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: ThemedColors.fg(const Color(0xFF333333)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your learning journey',
          style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
        ),
      ],
    );
  }
}

// ─── _ProfileCard ─────────────────────────────────────────────────────────────

class _ProfileCard extends StatefulWidget {
  final int level;
  const _ProfileCard({required this.level});

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  String _getAvatarEmoji(String avatarName) {
    switch (avatarName.toLowerCase()) {
      case 'dino': return '🦖';
      case 'cat': return '🐱';
      case 'dog': return '🐶';
      case 'robot': return '🤖';
      default: return '👤'; // Default fallback
    }
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [ThemedColors.bg(const Color(0xFFE8F4FD)), ThemedColors.bg(const Color(0xFFF3E8FF))],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ThemedColors.line(Colors.white).withValues(alpha: 0.8)),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(const Color(0x338B5CF6)),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              // Avatar
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFD6F8E8)),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: ThemedColors.bg(const Color(0x4D8B5CF6)),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(_getAvatarEmoji(childService.currentChild?['avatar'] ?? 'dino'),
                    style: const TextStyle(fontSize: 44)),
              ),
              const SizedBox(height: 16),

              // Name
              Text(
                childService.currentChild?['name'] ?? 'Alex',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF333333)),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Super Learner 🌟',
                style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
              ),
              const SizedBox(height: 16),

              // Level badge
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Level ${widget.level}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── _StatsRow ────────────────────────────────────────────────────────────────

class _StatsRow extends StatelessWidget {
  final List<_StatItem> stats;
  final List<VoidCallback?> onTaps;
  const _StatsRow({required this.stats, this.onTaps = const []});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: stats.asMap().entries.map((entry) {
        final onTap = entry.key < onTaps.length ? onTaps[entry.key] : null;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: entry.key == 0 ? 0 : 6,
              right: entry.key == stats.length - 1 ? 0 : 6,
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: _StatCard(stat: entry.value, index: entry.key),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _StatCard extends StatefulWidget {
  final _StatItem stat;
  final int index;
  const _StatCard({required this.stat, required this.index});

  @override
  State<_StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<_StatCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _scale = Tween<double>(begin: 0.9, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

    Future.delayed(
      Duration(milliseconds: widget.index * 100),
          () { if (mounted) _ctrl.forward(); },
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.stat;
    return FadeTransition(
      opacity: _opacity,
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: s.color,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(const Color(0x14000000)),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(s.emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(height: 4),
              Text(
                s.value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF333333)),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                s.label,
                style: TextStyle(
                    fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── _ProgressSection ─────────────────────────────────────────────────────────

class _ProgressSection extends StatelessWidget {
  final int level;
  final double progress;
  final int pointsToNextLevel;
  final int activitiesThisWeek;
  final int learningMinutesThisWeek;
  final VoidCallback? onLevelTap;
  final VoidCallback? onPointsTap;
  final VoidCallback? onStreakTap;
  final List<ChildAchievement> recentAchievements;
  final VoidCallback? onViewAllBadges;

  const _ProgressSection({
    required this.level,
    required this.progress,
    required this.pointsToNextLevel,
    required this.activitiesThisWeek,
    required this.learningMinutesThisWeek,
    this.onLevelTap,
    this.onPointsTap,
    this.onStreakTap,
    this.recentAchievements = const [],
    this.onViewAllBadges,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(const Color(0x14000000)),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '📈 Your Progress',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: ThemedColors.fg(const Color(0xFF333333)),
            ),
          ),
          const SizedBox(height: 12),

          // Level progress bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text('Level $level Progress',
                    style: TextStyle(
                        fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ),
              Text('${(progress * 100).round()}%',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF6366F1)))),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
              valueColor: AlwaysStoppedAnimation<Color>(ThemedColors.bg(const Color(0xFF6366F1))),
            ),
          ),
          const SizedBox(height: 4),
          Text(
    '$pointsToNextLevel more points to Level ${level + 1}!',
    style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280))),
          ),
          const SizedBox(height: 16),

          // Activities this week
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text('$activitiesThisWeek',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(const Color(0xFF6366F1)),
                        )),
                    const SizedBox(height: 2),
    Text('Activities Done',
                        style: TextStyle(
                            fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text('$learningMinutesThisWeek min',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(const Color(0xFF10B981)),
                        )),
                    const SizedBox(height: 2),
    Text('Learning Time',
                        style: TextStyle(
                            fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── _RecentBadgesCard ────────────────────────────────────────────────────────

class _RecentBadgesCard extends StatelessWidget {
  final List<ChildAchievement> achievements;
  final VoidCallback? onViewAll;

  const _RecentBadgesCard({
    required this.achievements,
    this.onViewAll,
  });

  @override
  Widget build(BuildContext context) {
    final recent = achievements.take(3).toList();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(const Color(0x14000000)),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '🏆 Recent Badges',
      style: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: ThemedColors.fg(const Color(0xFF333333)),
      ),
                ),
              ),
              TextButton(
                onPressed: onViewAll,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'View All',
                  style: TextStyle(
                  fontSize: 13,
    fontWeight: FontWeight.w500,
    color: ThemedColors.fg(const Color(0xFF6366F1)),
    ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (recent.isEmpty)
            Text(
              'Complete learning activities to earn your first badge.',
              style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280))),
            )
          else
            Row(
              children: recent.asMap().entries.map((entry) {
                return Padding(
                  padding: EdgeInsets.only(right: entry.key < recent.length - 1 ? 12 : 0),
                  child: Tooltip(
                    message: entry.value.definition.name,
                    child: _BadgeIcon(emoji: entry.value.definition.emoji, index: entry.key),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

class _BadgeIcon extends StatefulWidget {
  final String emoji;
  final int index;
  const _BadgeIcon({required this.emoji, required this.index});

  @override
  State<_BadgeIcon> createState() => _BadgeIconState();
}

class _BadgeIconState extends State<_BadgeIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _scale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut));
    Future.delayed(
      Duration(milliseconds: widget.index * 100),
          () { if (mounted) _ctrl.forward(); },
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: ThemedColors.bg(const Color(0xFFF3E8FF)),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: ThemedColors.bg(const Color(0x338B5CF6)),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(widget.emoji, style: const TextStyle(fontSize: 28)),
      ),
    );
  }
}

// ─── _MotivationalCard ────────────────────────────────────────────────────────

class _MotivationalCard extends StatefulWidget {
  @override
  State<_MotivationalCard> createState() => _MotivationalCardState();
}

class _MotivationalCardState extends State<_MotivationalCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    Future.delayed(const Duration(milliseconds: 300),
            () { if (mounted) _ctrl.forward(); });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [ThemedColors.bg(const Color(0xFFD6F8E8)), ThemedColors.bg(const Color(0xFFE8F4FD))],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(const Color(0x14000000)),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              const Text('💪', style: TextStyle(fontSize: 32)),
              const SizedBox(height: 8),
              Text(
                '"You\'re doing amazing! Keep learning and growing every day!" 🌟',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: ThemedColors.fg(const Color(0xFF333333)),
                  fontStyle: FontStyle.italic,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}