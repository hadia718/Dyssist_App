// lib/widgets/rewards_tab.dart

import 'package:flutter/material.dart';

import '../theme/themed_colors.dart';
// ─── Data Models ─────────────────────────────────────────────────────────────

class _Badge {
  final int id;
  final String name;
  final String emoji;
  final String description;
  final bool earned;
  final Color color;

  const _Badge({
    required this.id,
    required this.name,
    required this.emoji,
    required this.description,
    required this.earned,
    required this.color,
  });
}

class _Achievement {
  final String title;
  final String date;
  final int points;

  const _Achievement({
    required this.title,
    required this.date,
    required this.points,
  });
}

// ─── RewardsTabView ───────────────────────────────────────────────────────────

class RewardsTabView extends StatelessWidget {
  const RewardsTabView({super.key});

  static const List<_Badge> _badges = [
    _Badge(id: 1, name: 'First Steps',    emoji: '👣', description: 'Completed first activity',  earned: true,  color: Color(0xFFD6E9F8)),
    _Badge(id: 2, name: 'Reading Star',   emoji: '⭐', description: 'Read 10 stories',            earned: true,  color: Color(0xFFFFF9E6)),
    _Badge(id: 3, name: 'Word Wizard',    emoji: '🧙', description: 'Learned 50 new words',       earned: true,  color: Color(0xFFE8D6F8)),
    _Badge(id: 4, name: 'Dragon Slayer',  emoji: '🐲', description: 'Completed hard level',       earned: false, color: Color(0xFFF8E6D6)),
    _Badge(id: 5, name: 'Streak Master',  emoji: '🔥', description: '7-day streak',               earned: false, color: Color(0xFFFFE5DC)),
    _Badge(id: 6, name: 'Perfect Score',  emoji: '💯', description: 'Got 100% on a quiz',         earned: false, color: Color(0xFFD6F8E8)),
  ];

  static const List<_Achievement> _achievements = [
    _Achievement(title: '50 Activities Completed', date: 'March 15, 2026', points: 500),
    _Achievement(title: 'Reading Champion',         date: 'March 12, 2026', points: 300),
    _Achievement(title: 'Fast Learner',             date: 'March 10, 2026', points: 200),
  ];

  @override
  Widget build(BuildContext context) {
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

            // Points summary card
            _PointsSummaryCard(),
            const SizedBox(height: 24),

            // Badge collection
            const _SectionTitle(title: '🎖️ Badge Collection'),
            const SizedBox(height: 12),
            const _BadgeGrid(badges: _badges),
            const SizedBox(height: 24),

            // Recent achievements
            const _SectionTitle(title: '🌟 Recent Achievements'),
            const SizedBox(height: 12),
            const _AchievementList(achievements: _achievements),
            const SizedBox(height: 24),

            // Motivational card
            _MotivationalCard(),
          ],
        ),
      ),
    );
  }
}

// ─── _Header ─────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '🏆 Rewards & Badges',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: ThemedColors.fg(const Color(0xFF333333)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your amazing achievements!',
          style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
        ),
      ],
    );
  }
}

// ─── _SectionTitle ────────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: ThemedColors.fg(const Color(0xFF333333)),
      ),
    );
  }
}

// ─── _PointsSummaryCard ───────────────────────────────────────────────────────

class _PointsSummaryCard extends StatefulWidget {
  @override
  State<_PointsSummaryCard> createState() => _PointsSummaryCardState();
}

class _PointsSummaryCardState extends State<_PointsSummaryCard>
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
    _slide = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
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
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(const Color(0x666366F1)),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Star-Shards',
                    style: TextStyle(
                      fontSize: 14,
                      color: ThemedColors.fg(const Color(0xE6FFFFFF)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '⭐ 1,250',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(Colors.white),
                    ),
                  ),
                ],
              ),
              const Text('🎉', style: TextStyle(fontSize: 48)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── _BadgeGrid ───────────────────────────────────────────────────────────────

class _BadgeGrid extends StatelessWidget {
  final List<_Badge> badges;
  const _BadgeGrid({required this.badges});

  @override
  Widget build(BuildContext context) {
    // 2-column grid using Wrap
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: badges.asMap().entries.map((entry) {
        return SizedBox(
          width: (MediaQuery.of(context).size.width - 44) / 2,
          child: _BadgeCard(badge: entry.value, index: entry.key),
        );
      }).toList(),
    );
  }
}

class _BadgeCard extends StatefulWidget {
  final _Badge badge;
  final int index;
  const _BadgeCard({required this.badge, required this.index});

  @override
  State<_BadgeCard> createState() => _BadgeCardState();
}

class _BadgeCardState extends State<_BadgeCard>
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
    final b = widget.badge;

    return FadeTransition(
      opacity: _opacity,
      child: ScaleTransition(
        scale: _scale,
        child: Opacity(
          opacity: b.earned ? 1.0 : 0.5,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: b.earned ? ThemedColors.bg(b.color) : ThemedColors.bg(const Color(0xFFF3F4F6)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: b.earned
                    ? ThemedColors.line(const Color(0xFF6366F1)).withValues(alpha: 0.3)
                    : Colors.transparent,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: ThemedColors.bg(Colors.black)
                      .withValues(alpha: b.earned ? 0.12 : 0.06),
                  blurRadius: b.earned ? 12 : 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(b.emoji, style: const TextStyle(fontSize: 36)),
                const SizedBox(height: 8),
                Text(
                  b.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF333333)),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  b.description,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: ThemedColors.fg(const Color(0xFF6B7280)),
                    height: 1.4,
                  ),
                ),
                if (b.earned) ...[
                  const SizedBox(height: 8),
                  Text(
                    '✓ EARNED',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF6366F1)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── _AchievementList ─────────────────────────────────────────────────────────

class _AchievementList extends StatelessWidget {
  final List<_Achievement> achievements;
  const _AchievementList({required this.achievements});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: achievements.asMap().entries.map((entry) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _AchievementCard(
              achievement: entry.value, index: entry.key),
        );
      }).toList(),
    );
  }
}

class _AchievementCard extends StatefulWidget {
  final _Achievement achievement;
  final int index;
  const _AchievementCard({required this.achievement, required this.index});

  @override
  State<_AchievementCard> createState() => _AchievementCardState();
}

class _AchievementCardState extends State<_AchievementCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide =
        Tween<Offset>(begin: const Offset(-0.15, 0), end: Offset.zero)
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
    final a = widget.achievement;

    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(const Color(0x14000000)),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              // Trophy icon
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [ThemedColors.bg(const Color(0xFFFFF9E6)), ThemedColors.bg(const Color(0xFFFFE5DC))],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Icon(Icons.emoji_events_rounded,
                    size: 24, color: ThemedColors.fg(const Color(0xFFF59E0B))),
              ),
              const SizedBox(width: 12),

              // Title + date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF333333)),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      a.date,
                      style: TextStyle(
                          fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280))),
                    ),
                  ],
                ),
              ),

              // Points badge
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFD6F8E8)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '+${a.points}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF10B981)),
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
    _slide = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

    Future.delayed(const Duration(milliseconds: 500),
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
              colors: [ThemedColors.bg(const Color(0xFFFFF9E6)), ThemedColors.bg(const Color(0xFFFFF0CC))],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(const Color(0x14000000)),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              const Text('🎯', style: TextStyle(fontSize: 48)),
              const SizedBox(height: 12),
              Text(
                'Keep Going!',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333)),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "You're doing amazing! Complete more activities to unlock new badges and rewards! 🚀",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: ThemedColors.fg(const Color(0xFF6B7280)),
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