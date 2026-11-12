// lib/screens/assessment/assessment_hub_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';
import '../../widgets/shrink_to_fit.dart';

// ─── Quest Type ───────────────────────────────────────────────────────────────

enum QuestType { writing, sound, reading, naming }

// ─── Data Model ───────────────────────────────────────────────────────────────

class _Quest {
  final QuestType type;
  final String title;
  final String description;
  final String emoji;
  final List<Color> gradientColors;
  final Color shadowColor;

  const _Quest({
    required this.type,
    required this.title,
    required this.description,
    required this.emoji,
    required this.gradientColors,
    required this.shadowColor,
  });
}

// ─── AssessmentHubScreen ──────────────────────────────────────────────────────

class AssessmentHubScreen extends StatefulWidget {
  final VoidCallback onBack;
  final void Function(QuestType questType) onSelectQuest;

  const AssessmentHubScreen({
    super.key,
    required this.onBack,
    required this.onSelectQuest,
  });

  @override
  State<AssessmentHubScreen> createState() => _AssessmentHubScreenState();
}

class _AssessmentHubScreenState extends State<AssessmentHubScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _headerCtrl;
  late Animation<double> _headerOpacity;
  late Animation<Offset> _headerSlide;

  static const List<_Quest> _quests = [
    _Quest(
      type: QuestType.writing,
      title: 'Writing Quest',
      description: 'Show us your amazing writing!',
      emoji: '✏️',
      gradientColors: [Color(0xFFFF6B9D), Color(0xFFC06FD9)],
      shadowColor: Color(0x66FF6B9D),
    ),
    _Quest(
      type: QuestType.sound,
      title: 'Sound Games',
      description: 'Listen and match the sounds',
      emoji: '🎧',
      gradientColors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
      shadowColor: Color(0x666366F1),
    ),
    _Quest(
      type: QuestType.reading,
      title: 'Letter & Word Fun',
      description: 'Read and say the words!',
      emoji: '📖',
      gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
      shadowColor: Color(0x6610B981),
    ),
    _Quest(
      type: QuestType.naming,
      title: 'Quick Naming',
      description: 'Name things as fast as you can!',
      emoji: '⚡',
      gradientColors: [Color(0xFFF59E0B), Color(0xFFD97706)],
      shadowColor: Color(0x66F59E0B),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _headerCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _headerOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOut));
    _headerSlide =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
            .animate(CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOut));
    _headerCtrl.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CompanionController>().updateScreenContext({
          'screen': 'assessment_hub',
          'description': 'Child is on the assessment hub, choosing between '
              'Writing Quest, Sound Games, Letter & Word Fun, and Quick Naming.',
        });
      }
    });
  }

  @override
  void dispose() {
    _headerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1E1B4B), Color(0xFF4C1D95), Color(0xFF5B21B6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Back button
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back_ios_new_rounded,
                        size: 18, color: Colors.white),
                    label: const Text('Back',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        )),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      overlayColor: Colors.white,
                    ),
                  ),
                ),
              ),

              // Scrollable content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                  child: Column(
                    children: [
                      // Title block
                      FadeTransition(
                        opacity: _headerOpacity,
                        child: SlideTransition(
                          position: _headerSlide,
                          child: const Column(
                            children: [
                              Text(
                                'Special Quests!',
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Choose a quest to unlock your superpowers!',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: Color(0xCCFFFFFF),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),

                      // 2-column quest grid
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.85,
                        children: _quests.asMap().entries.map((entry) {
                          return _QuestCard(
                            quest: entry.value,
                            index: entry.key,
                            onTap: () =>
                                widget.onSelectQuest(entry.value.type),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 28),

                      // Encouragement footer
                      _EncouragementText(),
                    ],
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

// ─── _QuestCard ───────────────────────────────────────────────────────────────

class _QuestCard extends StatefulWidget {
  final _Quest quest;
  final int index;
  final VoidCallback onTap;

  const _QuestCard({
    required this.quest,
    required this.index,
    required this.onTap,
  });

  @override
  State<_QuestCard> createState() => _QuestCardState();
}

class _QuestCardState extends State<_QuestCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<double> _scale;
  late Animation<Offset> _slide;

  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 450));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _scale = Tween<double>(begin: 0.9, end: 1).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut));
    _slide = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

    Future.delayed(Duration(milliseconds: widget.index * 100),
            () { if (mounted) _ctrl.forward(); });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quest;

    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(
          scale: _scale,
          child: GestureDetector(
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) {
              setState(() => _pressed = false);
              widget.onTap();
            },
            onTapCancel: () => setState(() => _pressed = false),
            child: AnimatedScale(
              scale: _pressed ? 0.95 : 1.0,
              duration: const Duration(milliseconds: 100),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: q.gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                    width: 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: q.shadowColor,
                      blurRadius: 32,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(17),
                  child: Stack(
                    children: [
                      // Radial glow at top
                      Positioned(
                        top: -30,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 120,
                          decoration: const BoxDecoration(
                            gradient: RadialGradient(
                              colors: [
                                Color(0x4DFFFFFF),
                                Colors.transparent,
                              ],
                              radius: 0.8,
                            ),
                          ),
                        ),
                      ),

                      // Card content
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        child: ShrinkToFit(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Emoji circle
                              Container(
                                width: 58,
                                height: 58,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Text(q.emoji,
                                    style: const TextStyle(fontSize: 28)),
                              ),
                              const SizedBox(height: 8),
  
                              // Title
                              Text(
                                q.title,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 3),
  
                              // Description
                              Text(
                                q.description,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xE6FFFFFF),
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── _EncouragementText ───────────────────────────────────────────────────────

class _EncouragementText extends StatefulWidget {
  @override
  State<_EncouragementText> createState() => _EncouragementTextState();
}

class _EncouragementTextState extends State<_EncouragementText>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _opacity = Tween<double>(begin: 0, end: 1)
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
      child: const Text(
        '💪 Each quest helps us learn more about you!',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14,
          color: Color(0xB3FFFFFF),
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}