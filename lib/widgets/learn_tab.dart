// lib/widgets/learn_tab.dart

import 'package:flutter/material.dart';
import '../screens/child/games/word_vines_screen.dart';
import '../theme/app_theme.dart';
// import 'activity_player_screen_overlay.dart'; // TODO: uncomment when ActivityPlayerOverlay.tsx is converted

// ─── Data Models ────────────────────────────────────────────────────────────

enum Difficulty { easy, medium, hard }

class Activity {
  final int id;
  final String title;
  final String category;
  final String emoji;
  final String duration;
  final int points;
  final Difficulty difficulty;
  final bool isLocked;
  final Color color;

  const Activity({
    required this.id,
    required this.title,
    required this.category,
    required this.emoji,
    required this.duration,
    required this.points,
    required this.difficulty,
    required this.isLocked,
    required this.color,
  });
}

class ActivityCategory {
  final String name;
  final String emoji;
  final Color color;

  const ActivityCategory({
    required this.name,
    required this.emoji,
    required this.color,
  });
}

// ─── LearnTabView Widget ─────────────────────────────────────────────────────

class LearnTabView extends StatefulWidget {
  final void Function(Activity activity) onSelectActivity;
  final VoidCallback? onBack;
  final VoidCallback? onOpenAI;
  final String initialCategory;

  const LearnTabView({
    super.key,
    required this.onSelectActivity,
    this.onBack,
    this.onOpenAI,
    this.initialCategory = 'All',
  });

  @override
  State<LearnTabView> createState() => _LearnTabViewState();
}

class _LearnTabViewState extends State<LearnTabView>
    with SingleTickerProviderStateMixin {
  late String _activeCategory;

  // ── Static Data ────────────────────────────────────────────────────────────

  static const List<Activity> _activities = [
    // Writing
    Activity(id: 1,  title: 'Letter Tracing Fun',  category: 'Writing', emoji: '✏️',  duration: '5 min',  points: 50,  difficulty: Difficulty.easy,   isLocked: false, color: Color(0xFFD6E9F8)),
    Activity(id: 2,  title: 'Word Builder',         category: 'Writing', emoji: '🏗️', duration: '8 min',  points: 75,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFD6E9F8)),
    Activity(id: 3,  title: 'Story Creator',        category: 'Writing', emoji: '📝',  duration: '12 min', points: 100, difficulty: Difficulty.hard,   isLocked: true,  color: Color(0xFFD6E9F8)),
    // Letters
    Activity(id: 4,  title: 'Alphabet Adventure',   category: 'Letters', emoji: '🔤', duration: '6 min',  points: 60,  difficulty: Difficulty.easy,   isLocked: false, color: Color(0xFFE8D6F8)),
    Activity(id: 5,  title: 'Letter Matching',      category: 'Letters', emoji: '🎯', duration: '7 min',  points: 65,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFE8D6F8)),
    Activity(id: 6,  title: 'Capital Quest',        category: 'Letters', emoji: '👑', duration: '10 min', points: 85,  difficulty: Difficulty.hard,   isLocked: false, color: Color(0xFFE8D6F8)),
    Activity(id: 16, title: 'Pattern Detective', category: 'Letters', emoji: '🕵️', duration: '6 min', points: 60, difficulty: Difficulty.easy, isLocked: false, color: Color(0xFFE8D6F8)),
    // Sounds
  Activity(id: 7,  title: 'Rhyme Match',          category: 'Sounds',  emoji: '🎵', duration: '8 min',  points: 100, difficulty: Difficulty.easy,   isLocked: false, color: Color(0xFFF8E6D6)),
    Activity(id: 8, title: 'Odd One Out', category: 'Sounds', emoji: '🧩', duration: '8 min', points: 100, difficulty: Difficulty.easy, isLocked: false, color: const Color(0xFFD6E8F8),),
    Activity(id: 9,  title: 'Phonics Master',       category: 'Sounds',  emoji: '🎼', duration: '11 min', points: 90,  difficulty: Difficulty.hard,   isLocked: true,  color: Color(0xFFF8E6D6)),
    Activity(id: 22, title: 'Sound Smash',          category: 'Sounds',  emoji: '🔐', duration: '8 min',  points: 80,  difficulty: Difficulty.easy,   isLocked: false, color: Color(0xFFF8E6D6)),
    // Reading
    Activity(id: 10, title: 'Story Time',           category: 'Reading', emoji: '📚', duration: '10 min', points: 80,  difficulty: Difficulty.easy,   isLocked: false, color: Color(0xFFD6F8E8)),
    Activity(id: 11, title: 'Word Detective',       category: 'Reading', emoji: '🔍', duration: '12 min', points: 95,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFD6F8E8)),
    Activity(id: 12, title: 'Reading Race',         category: 'Reading', emoji: '🏁', duration: '15 min', points: 120, difficulty: Difficulty.hard,   isLocked: true,  color: Color(0xFFD6F8E8)),
    Activity(id: 17, title: 'Word Vines',          category: 'Reading', emoji: '🌿', duration: '10 min', points: 100, difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFD6F8E8)),
    Activity(id: 23, title: 'Reading Time',         category: 'Reading', emoji: '📖', duration: 'Free read', points: 0,   difficulty: Difficulty.easy,   isLocked: false, color: Color(0xFFD6F8E8)),
    // Games
    Activity(id: 13, title: 'Color Splash',         category: 'Games',   emoji: '🎨', duration: '7 min',  points: 65,  difficulty: Difficulty.easy,   isLocked: false, color: Color(0xFFF8D6E8)),
    Activity(id: 14, title: 'Memory Magic',         category: 'Games',   emoji: '🧙', duration: '8 min',  points: 70,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFF8D6E8)),
    Activity(id: 15, title: 'Puzzle Paradise',      category: 'Games',   emoji: '🧩', duration: '13 min', points: 100, difficulty: Difficulty.hard,   isLocked: false, color: Color(0xFFF8D6E8)),
    Activity(id: 21, title: 'Fill the Blank',       category: 'Reading', emoji: '📝', duration: '8 min',  points: 100, difficulty: Difficulty.medium, isLocked: false, color: const Color(0xFFFFE8D6),

    ),
    Activity(id: 100, title: 'Monster Names',       category: 'Reading', emoji: '⚔️', duration: '10 min', points: 80,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFD6F8E8)),
    Activity(id: 101, title: 'Beat Your Score',     category: 'Reading', emoji: '⛓️', duration: '10 min', points: 80,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFD6F8E8)),
    Activity(id: 102, title: 'Word Machine',        category: 'Reading', emoji: '⚙️', duration: '10 min', points: 90,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFD6F8E8)),
    Activity(id: 103, title: 'Sound to Spell',      category: 'Reading', emoji: '🌱', duration: '10 min', points: 90,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFD6F8E8)),
    Activity(id: 104, title: 'Star Catcher',        category: 'Reading', emoji: '⭐', duration: '8 min',  points: 85,  difficulty: Difficulty.medium, isLocked: false, color: Color(0xFFD6F8E8)),

  ];

  static const List<ActivityCategory> _categories = [
    ActivityCategory(name: 'All',     emoji: '🌟', color: Color(0xFFF3F4F6)),
    ActivityCategory(name: 'Writing', emoji: '✏️', color: Color(0xFFD6E9F8)),
    ActivityCategory(name: 'Letters', emoji: '🔤', color: Color(0xFFE8D6F8)),
    ActivityCategory(name: 'Sounds',  emoji: '🎵', color: Color(0xFFF8E6D6)),
    ActivityCategory(name: 'Reading', emoji: '📚', color: Color(0xFFD6F8E8)),
    ActivityCategory(name: 'Games',   emoji: '🎨', color: Color(0xFFF8D6E8)),
  ];

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _activeCategory = widget.initialCategory;
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  List<Activity> get _displayActivities => _activeCategory == 'All'
      ? _activities
      : _activities.where((a) => a.category == _activeCategory).toList();

  Color _difficultyColor(Difficulty d) {
    switch (d) {
      case Difficulty.easy:   return const Color(0xFF10B981);
      case Difficulty.medium: return const Color(0xFFF59E0B);
      case Difficulty.hard:   return const Color(0xFFEF4444);
    }
  }

  String _difficultyLabel(Difficulty d) {
    switch (d) {
      case Difficulty.easy:   return 'Easy';
      case Difficulty.medium: return 'Medium';
      case Difficulty.hard:   return 'Hard';
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF8F9FC),
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Back button
                if (widget.onBack != null) ...[
                  _BackButton(onBack: widget.onBack!),
                  const SizedBox(height: 4),
                ],

                // Header
                _Header(),
                const SizedBox(height: 20),

                // Category filter
                _CategoryFilter(
                  categories: _categories,
                  activeCategory: _activeCategory,
                  onSelect: (name) =>
                      setState(() => _activeCategory = name),
                ),
                const SizedBox(height: 20),

                // Activity cards
                ..._displayActivities.asMap().entries.map((entry) {
                  final index = entry.key;
                  final activity = entry.value;
                  return _ActivityCard(
                    key: ValueKey(activity.id),
                    activity: activity,
                    animationDelay: index * 50,
                    difficultyColor: _difficultyColor(activity.difficulty),
                    difficultyLabel: _difficultyLabel(activity.difficulty),
                    onPlay: () => widget.onSelectActivity(activity),
                  );
                }),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Sub-widgets ─────────────────────────────────────────────────────────────

class _BackButton extends StatelessWidget {
  final VoidCallback onBack;
  const _BackButton({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onBack,
      icon: const Icon(Icons.arrow_back_ios_new_rounded,
          size: 18, color: Color(0xFF6366F1)),
      label: const Text(
        'Back',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: Color(0xFF6366F1),
        ),
      ),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        Text(
          '🎮 All Activities',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: Color(0xFF333333),
          ),
        ),
        SizedBox(height: 8),
        Text(
          'Choose an activity to start learning!',
          style: TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
        ),
      ],
    );
  }
}

class _CategoryFilter extends StatelessWidget {
  final List<ActivityCategory> categories;
  final String activeCategory;
  final void Function(String) onSelect;

  const _CategoryFilter({
    required this.categories,
    required this.activeCategory,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final cat = categories[i];
          final isActive = activeCategory == cat.name;
          return GestureDetector(
            onTap: () => onSelect(cat.name),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isActive ? cat.color : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isActive
                      ? const Color(0xFF6366F1)
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Text(
                '${cat.emoji} ${cat.name}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                  isActive ? FontWeight.w600 : FontWeight.w500,
                  color: const Color(0xFF333333),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ActivityCard extends StatefulWidget {
  final Activity activity;
  final int animationDelay;
  final Color difficultyColor;
  final String difficultyLabel;
  final VoidCallback onPlay;

  const _ActivityCard({
    super.key,
    required this.activity,
    required this.animationDelay,
    required this.difficultyColor,
    required this.difficultyLabel,
    required this.onPlay,
  });

  @override
  State<_ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<_ActivityCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _opacity = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

    Future.delayed(Duration(milliseconds: widget.animationDelay), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activity = widget.activity;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: FadeTransition(
        opacity: _opacity,
        child: SlideTransition(
          position: _slide,
          child: Opacity(
            opacity: activity.isLocked ? 0.6 : 1.0,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5E7EB)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Emoji icon
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: activity.color,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(activity.emoji,
                        style: const TextStyle(fontSize: 30)),
                  ),
                  const SizedBox(width: 16),

                  // Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Title + lock icon
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                activity.title,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF333333),
                                ),
                              ),
                            ),
                            if (activity.isLocked)
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                        color: Color(0x1A000000),
                                        blurRadius: 4)
                                  ],
                                ),
                                child: const Icon(Icons.lock_rounded,
                                    size: 18, color: Color(0xFF9CA3AF)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),

                        // Duration + Points
                        Row(
                          children: [
                            const Icon(Icons.access_time_rounded,
                                size: 16, color: Color(0xFF6B7280)),
                            const SizedBox(width: 4),
                            Text(activity.duration,
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6B7280))),
                            // Reading Time is deliberately unscored (see
                            // Reading Time design doc §5) — hide the points
                            // chip entirely rather than show a misleading
                            // "0 pts".
                            if (activity.points > 0) ...[
                              const SizedBox(width: 12),
                              const Icon(Icons.emoji_events_rounded,
                                  size: 16, color: Color(0xFFF59E0B)),
                              const SizedBox(width: 4),
                              Text('${activity.points} pts',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF6B7280))),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Difficulty + Category badges
                        Row(
                          children: [
                            _Badge(
                              label: widget.difficultyLabel,
                              textColor: widget.difficultyColor,
                              bgColor: widget.difficultyColor
                                  .withOpacity(0.12),
                              fontWeight: FontWeight.w600,
                            ),
                            const SizedBox(width: 8),
                            _Badge(
                              label: activity.category,
                              textColor: const Color(0xFF333333),
                              bgColor: activity.color,
                              fontWeight: FontWeight.w500,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Play button
                  if (!activity.isLocked) ...[
                    const SizedBox(width: 12),
                    _PlayButton(onPlay: widget.onPlay),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color textColor;
  final Color bgColor;
  final FontWeight fontWeight;

  const _Badge({
    required this.label,
    required this.textColor,
    required this.bgColor,
    required this.fontWeight,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: fontWeight,
          color: textColor,
        ),
      ),
    );
  }
}

class _PlayButton extends StatefulWidget {
  final VoidCallback onPlay;
  const _PlayButton({required this.onPlay});

  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.9,
      upperBound: 1.0,
      value: 1.0,
    );
    _scale = _ctrl;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _ctrl.reverse(),
      onTapUp: (_) {
        _ctrl.forward();
        widget.onPlay();
      },
      onTapCancel: () => _ctrl.forward(),
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Icon(Icons.play_arrow_rounded,
              color: Colors.white, size: 26),
        ),
      ),
    );
  }
}