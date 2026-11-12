// lib/screens/child/child_activities_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../widgets/learn_tab.dart';
import '../../app_router.dart';
import 'games/word_vines_screen.dart';
import '../../services/child_service.dart';
import 'games/rhyme_match_screen.dart';
import 'games/odd_one_out_screen.dart';
import '../../providers/companion_controller.dart';

import '../../theme/themed_colors.dart';
class ChildActivitiesScreen extends StatefulWidget {
  final VoidCallback onBack;
  final Function(Activity) onSelectActivity;
  final String? selectedCategory;

  const ChildActivitiesScreen({
    super.key,
    required this.onBack,
    required this.onSelectActivity,
    this.selectedCategory,
  });

  @override
  State<ChildActivitiesScreen> createState() => _ChildActivitiesScreenState();
}

class _ChildActivitiesScreenState extends State<ChildActivitiesScreen> {
  late String _activeCategory;

  @override
  void initState() {
    super.initState();
    _activeCategory = widget.selectedCategory ?? 'All';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CompanionController>().updateScreenContext({
          'screen': 'child_activities',
          'category': _activeCategory,
          'description':
          'Child is browsing the activities list, category: $_activeCategory.',
        });
      }
    });
  }

  // A getter so the colours follow the current theme.
  List<Activity> get _activities => [
    Activity(id: 1,   title: 'Letter Trace',    category: 'Writing', emoji: '✏️', duration: '8 min',  points: 80,  difficulty: Difficulty.easy,   isLocked: false, color: ThemedColors.bg(const Color(0xFFD6E9F8))),
    Activity(id: 7,   title: 'Rhyme Match',      category: 'Sounds',  emoji: '🎵', duration: '5 min',  points: 55,  difficulty: Difficulty.easy,   isLocked: false, color: ThemedColors.bg(const Color(0xFFF8E6D6))),
    Activity(id: 8,   title: 'Odd One Out',      category: 'Sounds',  emoji: '🦁', duration: '9 min',  points: 70,  difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFF8E6D6))),
    Activity(id: 16,  title: 'Pattern Detective',category: 'Sounds',  emoji: '🔎', duration: '8 min',  points: 80,  difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFF8E6D6))),
    Activity(id: 22,  title: 'Sound Smash',      category: 'Sounds',  emoji: '🔐', duration: '8 min',  points: 80,  difficulty: Difficulty.easy,   isLocked: false, color: ThemedColors.bg(const Color(0xFFF8E6D6))),
    Activity(id: 24,  title: 'Sound Detective',  category: 'Sounds',  emoji: '🕵️', duration: '8 min',  points: 80,  difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFF8E6D6))),
    Activity(id: 17,  title: 'Word Vines',       category: 'Reading', emoji: '🌿', duration: '10 min', points: 100, difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFD6F8E8))),
    Activity(id: 21,  title: 'Fill the Blank',   category: 'Reading', emoji: '📝', duration: '8 min',  points: 100, difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFFFE8D6))),
    Activity(id: 23,  title: 'Reading Time',     category: 'Reading', emoji: '📖', duration: 'Free read', points: 0, difficulty: Difficulty.easy,   isLocked: false, color: ThemedColors.bg(const Color(0xFFD6F8E8))),
    Activity(id: 100, title: 'Monster Names',    category: 'Reading', emoji: '⚔️', duration: '10 min', points: 80,  difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFD6F8E8))),
    Activity(id: 101, title: 'Beat Your Score',  category: 'Reading', emoji: '⛓️', duration: '10 min', points: 80,  difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFD6F8E8))),
    Activity(id: 102, title: 'Word Machine',     category: 'Reading', emoji: '⚙️', duration: '10 min', points: 90,  difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFD6F8E8))),
    Activity(id: 103, title: 'Sound to Spell',   category: 'Reading', emoji: '🌱', duration: '10 min', points: 90,  difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFD6F8E8))),
    Activity(id: 104, title: 'Star Catcher',     category: 'Reading', emoji: '⭐', duration: '8 min',  points: 85,  difficulty: Difficulty.medium, isLocked: false, color: ThemedColors.bg(const Color(0xFFD6F8E8))),
  ];

  final List<Map<String, String>> _categories = const [
    {'name': 'All',     'emoji': '🌟'},
    {'name': 'Writing', 'emoji': '✏️'},
    {'name': 'Letters', 'emoji': '🔤'},
    {'name': 'Sounds',  'emoji': '🎵'},
    {'name': 'Reading', 'emoji': '📚'},
    {'name': 'Games',   'emoji': '🎨'},
  ];


  List<Activity> get _displayActivities {
    if (_activeCategory == 'All') return _activities;
    return _activities.where((a) => a.category == _activeCategory).toList();
  }

  Color _difficultyBg(Difficulty diff) {
    switch (diff) {
      case Difficulty.easy:   return ThemedColors.bg(const Color(0xFFD1FAE5));
      case Difficulty.medium: return ThemedColors.bg(const Color(0xFFFEF3C7));
      case Difficulty.hard:   return ThemedColors.bg(const Color(0xFFFEE2E2));
    }
  }

  Color _difficultyColor(Difficulty diff) {
    switch (diff) {
      case Difficulty.easy:   return ThemedColors.bg(const Color(0xFF059669));
      case Difficulty.medium: return ThemedColors.bg(const Color(0xFFD97706));
      case Difficulty.hard:   return ThemedColors.bg(const Color(0xFFDC2626));
    }
  }

  String _difficultyLabel(Difficulty diff) {
    switch (diff) {
      case Difficulty.easy:   return 'Easy';
      case Difficulty.medium: return 'Medium';
      case Difficulty.hard:   return 'Hard';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF8F9FC)),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildCategoryFilter(),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                itemCount: _displayActivities.length,
                itemBuilder: (context, index) {
                  return _buildActivityCard(_displayActivities[index], index);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: widget.onBack,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(Icons.arrow_back,
                  color: ThemedColors.fg(const Color(0xFF6366F1)), size: 24),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '🎮 Activities Library',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: ThemedColors.fg(const Color(0xFF333333))),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryFilter() {
    return Container(
      color: ThemedColors.bg(Colors.white),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _categories.map((cat) {
            final isActive = _activeCategory == cat['name'];
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () {
                  setState(() => _activeCategory = cat['name']!);
                  context.read<CompanionController>().updateScreenContext({
                    'screen': 'child_activities',
                    'category': _activeCategory,
                    'description':
                    'Child is browsing the activities list, category: $_activeCategory.',
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isActive
                        ? ThemedColors.bg(const Color(0xFFEEF2FF))
                        : ThemedColors.bg(Colors.white),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isActive
                          ? ThemedColors.line(const Color(0xFF6366F1))
                          : ThemedColors.line(const Color(0xFFE5E7EB)),
                      width: isActive ? 2 : 1,
                    ),
                  ),
                  child: Text(
                    '${cat['emoji']} ${cat['name']}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isActive
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: ThemedColors.fg(const Color(0xFF333333)),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildActivityCard(Activity activity, int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () {
          if (activity.isLocked) return;

          if (activity.id == 16 || activity.title == 'Pattern Detective') {
            Navigator.pushNamed(context, AppRoutes.patternDetective);
          } else if (activity.id == 22 || activity.title == 'Sound Smash') {
            final childId = childService.currentChild?['id']?.toString() ?? '';
            Navigator.pushNamed(
              context,
              AppRoutes.soundSmash,
              arguments: {'childId': childId},
            );
          } else if (activity.id == 24 || activity.title == 'Sound Detective') {
            final childId = childService.currentChild?['id']?.toString() ?? '';
            Navigator.pushNamed(
              context,
              AppRoutes.soundDetective,
              arguments: {'childId': childId},
            );
          } else if (activity.id == 23 || activity.title == 'Reading Time') {
            final childId = childService.currentChild?['id']?.toString() ?? '';
            Navigator.pushNamed(
              context,
              AppRoutes.readingTime,
              arguments: {'childId': childId},
            );
          } else if (activity.id == 17 || activity.title == 'Word Vines') {
            final childId = childService.currentChild?['id']?.toString() ?? '';
            Navigator.pushNamed(
              context,
              AppRoutes.wordVines,
              arguments: {'childId': childId},
            );
          } else if (activity.id == 21 || activity.title == 'Fill the Blank') {
            final childId = childService.currentChild?['id']?.toString() ?? '';
            Navigator.pushNamed(
              context,
              AppRoutes.fillTheBlank,
              arguments: {'childId': childId},
            );
          } else if (activity.id == 7 || activity.title == 'Rhyme Match') {
            final childId = childService.currentChild?['id']?.toString() ?? '';
            Navigator.pushNamed(
              context,
              AppRoutes.rhymeMatch,
              arguments: {'childId': childId},
            );
          } else if (activity.id == 8 || activity.title == 'Odd One Out') {
            final childId = childService.currentChild?['id']?.toString() ?? '';
            Navigator.pushNamed(
              context,
              AppRoutes.oddOneOut,
              arguments: {'childId': childId},
            );
          } else {
            widget.onSelectActivity(activity);
          }
        },
        child: Opacity(
          opacity: activity.isLocked ? 0.6 : 1.0,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: ThemedColors.bg(Colors.black).withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: activity.color,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(activity.emoji,
                      style: const TextStyle(fontSize: 28)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(activity.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF333333)),
                          )),
                      const SizedBox(height: 2),
                      Text(activity.category,
                          style: TextStyle(
                              fontSize: 13,
                              color: ThemedColors.fg(const Color(0xFF6B7280)))),
                      const SizedBox(height: 6),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(Icons.access_time,
                              size: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
                          const SizedBox(width: 4),
                          Text(activity.duration,
                              style: TextStyle(
                                  fontSize: 11,
                                  color: ThemedColors.fg(const Color(0xFF6B7280)))),
                          const SizedBox(width: 12),
                          Icon(Icons.star,
                              size: 14, color: ThemedColors.fg(const Color(0xFFF2C94C))),
                          const SizedBox(width: 4),
                          Text('${activity.points}',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFFF2C94C)))),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _difficultyBg(activity.difficulty),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _difficultyLabel(activity.difficulty),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _difficultyColor(activity.difficulty),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    activity.isLocked
                        ? Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: ThemedColors.bg(const Color(0xFFE5E7EB)),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(Icons.lock,
                          size: 16,
                          color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                    )
                        : Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            ThemedColors.bg(const Color(0xFF6366F1)),
                            ThemedColors.bg(const Color(0xFF8B5CF6))
                          ],
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: ThemedColors.bg(const Color(0xFF6366F1))
                                .withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Icon(Icons.play_arrow,
                          color: ThemedColors.fg(Colors.white), size: 20),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}