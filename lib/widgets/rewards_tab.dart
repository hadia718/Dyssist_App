import 'package:flutter/material.dart';

import '../services/achievement_service.dart';
import '../theme/themed_colors.dart';

class RewardsTabView extends StatelessWidget {
  final int totalPoints;
  final List<ChildAchievement> earnedAchievements;
  final List<AchievementProgress> achievementProgress;
  final Future<void> Function(ChildAchievement achievement)? onClaim;

  const RewardsTabView({
    super.key,
    required this.totalPoints,
    required this.earnedAchievements,
    required this.achievementProgress,
    this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final earnedByCode = {
      for (final a in earnedAchievements) a.definition.code: a,
    };
    final progressByCode = {
      for (final p in achievementProgress) p.definition.code: p,
    };

    return Container(
      color: ThemedColors.bg(const Color(0xFFF8F9FC)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Header(),
            const SizedBox(height: 20),
            _PointsSummaryCard(points: totalPoints),
            const SizedBox(height: 24),
            Text('🎖️ Badge Collection',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF333333)))),
            const SizedBox(height: 6),
            Text(
              'Earned badges are coloured. Locked badges show your progress. Unclaimed badges can be collected here.',
              style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: ThemedColors.fg(const Color(0xFF6B7280))),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: AchievementService.definitions.map((definition) {
                final achievement = earnedByCode[definition.code];
                final progress = progressByCode[definition.code];
                return SizedBox(
                  width: (MediaQuery.of(context).size.width - 44) / 2,
                  child: _BadgeCard(
                    definition: definition,
                    achievement: achievement,
                    progress: progress,
                    onClaim: onClaim,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),
            Text('🌟 Recent Achievements',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF333333)))),
            const SizedBox(height: 12),
            if (earnedAchievements.isEmpty)
              const _EmptyAchievementsCard()
            else
              ...earnedAchievements.take(10).map(
                    (a) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _AchievementRow(achievement: a, onClaim: onClaim),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '🏆 My Rewards',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: ThemedColors.fg(const Color(0xFF333333)),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'See what you have earned and what comes next.',
          style: TextStyle(
              fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
        ),
      ],
    );
  }
}

class _PointsSummaryCard extends StatelessWidget {
  final int points;
  const _PointsSummaryCard({required this.points});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            ThemedColors.bg(const Color(0xFF6366F1)),
            ThemedColors.bg(const Color(0xFF8B5CF6)),
          ],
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
                '⭐ ${_fmt(points)}',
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
    );
  }

  static String _fmt(int n) {
    final raw = n.toString();
    final out = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) out.write(',');
      out.write(raw[i]);
    }
    return out.toString();
  }
}

class _BadgeCard extends StatefulWidget {
  final AchievementDefinition definition;
  final ChildAchievement? achievement;
  final AchievementProgress? progress;
  final Future<void> Function(ChildAchievement achievement)? onClaim;

  const _BadgeCard({
    required this.definition,
    required this.achievement,
    required this.progress,
    required this.onClaim,
  });

  @override
  State<_BadgeCard> createState() => _BadgeCardState();
}

class _BadgeCardState extends State<_BadgeCard> {
  bool _claiming = false;

  Future<void> _claim() async {
    final achievement = widget.achievement;
    if (_claiming || achievement == null || widget.onClaim == null) return;
    setState(() => _claiming = true);
    try {
      await widget.onClaim!(achievement);
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.definition;
    final achievement = widget.achievement;
    final earned = achievement != null;
    final claimed = achievement?.isClaimed ?? false;
    final progress = widget.progress;

    return AnimatedOpacity(
      opacity: earned ? 1 : 0.62,
      duration: const Duration(milliseconds: 200),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: earned
              ? ThemedColors.bg(_badgeColor(d.code))
              : ThemedColors.bg(const Color(0xFFF3F4F6)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: earned
                ? ThemedColors.line(const Color(0xFF6366F1))
                .withValues(alpha: 0.35)
                : ThemedColors.line(const Color(0xFFE5E7EB)),
            width: earned ? 2 : 1,
          ),
          boxShadow: earned
              ? [
            BoxShadow(
              color: ThemedColors.bg(const Color(0x1F6366F1)),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ]
              : null,
        ),
        child: Column(
          children: [
            Text(d.emoji, style: const TextStyle(fontSize: 38)),
            const SizedBox(height: 8),
            Text(
              d.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: ThemedColors.fg(const Color(0xFF333333)),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              d.description,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.35,
                color: ThemedColors.fg(const Color(0xFF6B7280)),
              ),
            ),
            const SizedBox(height: 10),
            if (!earned && progress != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress.fraction,
                  minHeight: 6,
                  backgroundColor: ThemedColors.bg(const Color(0xFFD1D5DB)),
                  valueColor: AlwaysStoppedAnimation<Color>(
                      ThemedColors.bg(const Color(0xFF8B5CF6))),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '🔒 ${progress.progressLabel}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF6B7280)),
                ),
              ),
            ] else if (earned && !claimed) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _claiming ? null : _claim,
                  style: FilledButton.styleFrom(
                    backgroundColor: ThemedColors.bg(const Color(0xFFF2994A)),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    _claiming ? 'Collecting...' : 'COLLECT BADGE',
                    style: const TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ] else ...[
              Text(
                '✓ EARNED',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF6366F1)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static Color _badgeColor(String code) {
    switch (code) {
      case 'first_steps':
        return const Color(0xFFD6E9F8);
      case 'reading_star':
        return const Color(0xFFFFF9E6);
      case 'word_wizard':
        return const Color(0xFFE8D6F8);
      case 'dragon_slayer':
        return const Color(0xFFF8E6D6);
      case 'streak_master':
        return const Color(0xFFFFE5DC);
      case 'perfect_score':
        return const Color(0xFFD6F8E8);
      default:
        return const Color(0xFFF3F4F6);
    }
  }
}

class _AchievementRow extends StatefulWidget {
  final ChildAchievement achievement;
  final Future<void> Function(ChildAchievement achievement)? onClaim;
  const _AchievementRow({required this.achievement, required this.onClaim});

  @override
  State<_AchievementRow> createState() => _AchievementRowState();
}

class _AchievementRowState extends State<_AchievementRow> {
  bool _claiming = false;

  Future<void> _claim() async {
    if (_claiming || widget.onClaim == null) return;
    setState(() => _claiming = true);
    try {
      await widget.onClaim!(widget.achievement);
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.achievement;
    return Container(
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
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFFFF9E6)),
              borderRadius: BorderRadius.circular(24),
            ),
            alignment: Alignment.center,
            child: Text(a.definition.emoji, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.definition.name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF333333)),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatDate(a.earnedAt)} • +${a.definition.bonusPoints} shards',
                  style: TextStyle(
                    fontSize: 12,
                    color: ThemedColors.fg(const Color(0xFF6B7280)),
                  ),
                ),
              ],
            ),
          ),
          if (!a.isClaimed && widget.onClaim != null)
            TextButton(
              onPressed: _claiming ? null : _claim,
              child: Text(_claiming ? '...' : 'Collect'),
            )
          else
            Text(
              'Collected',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: ThemedColors.fg(const Color(0xFF10B981)),
              ),
            ),
        ],
      ),
    );
  }

  static String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

class _EmptyAchievementsCard extends StatelessWidget {
  const _EmptyAchievementsCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        'Complete activities to earn your first badge. Your progress is shown above.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          color: ThemedColors.fg(const Color(0xFF6B7280)),
        ),
      ),
    );
  }
}