// lib/screens/child/learning_module_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';
import '../../services/activity_run_log.dart';
import '../../widgets/activity_result_report.dart';


// ─── Data Models ─────────────────────────────────────────────────────────────

class _LearningActivity {
  final String id;
  final String title;
  final String icon;
  final Color color;
  final String description;
  final String difficulty;

  const _LearningActivity({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.description,
    required this.difficulty,
  });
}

class _PhonicsQuestion {
  final String question;
  final List<String> options;
  final String correct;
  final String? audio;
  final String? image;

  const _PhonicsQuestion({
    required this.question,
    required this.options,
    required this.correct,
    this.audio,
    this.image,
  });
}

// ─── LearningModuleScreen ─────────────────────────────────────────────────────

class LearningModuleScreen extends StatefulWidget {
  final VoidCallback onBack;
  final void Function(int points) onPointsEarned;

  const LearningModuleScreen({
    super.key,
    required this.onBack,
    required this.onPointsEarned,
  });

  @override
  State<LearningModuleScreen> createState() => _LearningModuleScreenState();
}

class _LearningModuleScreenState extends State<LearningModuleScreen> {
  String? _selectedActivity;
  int _currentQuestion = 0;
  int _score = 0;
  String? _feedback; // 'correct' | 'incorrect' | null

  /// Local id for this quiz's answers, used by the end-of-quiz report (the
  /// quiz itself isn't saved to the database).
  String? _runId;
  DateTime _questionShownAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateCompanionContext());
  }

  void _updateCompanionContext() {
    if (!mounted) return;
    context.read<CompanionController>().updateScreenContext({
      'screen': 'learning_module',
      'activity': _selectedActivity ?? 'activity_list',
      'description': _selectedActivity == null
          ? 'Child is choosing a learning activity (phonics, reading, spelling, words).'
          : 'Child is doing the "$_selectedActivity" learning activity.',
    });
  }
  // ── Static Data ────────────────────────────────────────────────────────────

  static const List<_LearningActivity> _activities = [
    _LearningActivity(id: 'phonics',  title: 'Phonics Training',   icon: '🔤', color: Color(0xFF3B82F6), description: 'Learn letter sounds',    difficulty: 'Easy'),
    _LearningActivity(id: 'reading',  title: 'Reading Stories',    icon: '📖', color: Color(0xFF10B981), description: 'Interactive stories',     difficulty: 'Medium'),
    _LearningActivity(id: 'spelling', title: 'Spelling Practice',  icon: '✍️', color: Color(0xFF8B5CF6), description: 'Fun spelling games',      difficulty: 'Easy'),
    _LearningActivity(id: 'words',    title: 'Word Recognition',   icon: '👁️', color: Color(0xFFF59E0B), description: 'Sight words practice',    difficulty: 'Medium'),
  ];

  static const List<_PhonicsQuestion> _questions = [
    _PhonicsQuestion(
      question: 'What sound does the letter "B" make?',
      options: ['buh', 'duh', 'puh', 'guh'],
      correct: 'buh',
      audio: '🔊',
    ),
    _PhonicsQuestion(
      question: 'Which letter makes the "sss" sound?',
      options: ['C', 'S', 'Z', 'X'],
      correct: 'S',
      audio: '🔊',
    ),
    _PhonicsQuestion(
      question: 'What word starts with "C"?',
      options: ['Dog', 'Cat', 'Ball', 'Sun'],
      correct: 'Cat',
      image: '🐱',
    ),
  ];

  // ── Handlers ───────────────────────────────────────────────────────────────

  void _handleAnswer(String answer) {
    if (_feedback != null) return; // debounce during feedback
    final q = _questions[_currentQuestion];
    final isCorrect = answer == q.correct;

    setState(() => _feedback = isCorrect ? 'correct' : 'incorrect');
    ActivityRunLog.attempt(
      _runId,
      target: q.question,
      answer: answer,
      correct: isCorrect,
      responseTimeMs: DateTime.now().difference(_questionShownAt).inMilliseconds,
    );

    if (isCorrect) {
      setState(() => _score++);
      widget.onPointsEarned(50);
    }

    Future.delayed(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      if (_currentQuestion < _questions.length - 1) {
        setState(() {
          _feedback = null;
          _currentQuestion++;
        });
        _questionShownAt = DateTime.now();
      } else {
        final finalScore = _score + (isCorrect ? 0 : 0); // already incremented
        setState(() {
          _feedback = null;
          _selectedActivity = null;
          _currentQuestion = 0;
          _score = 0;
        });
        _updateCompanionContext();
        _showResultDialog(finalScore, _runId);
      }
    });
  }

  void _showResultDialog(int finalScore, String? runId) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: const Color(0xFFF8F9FC),
        title: const Text('🎉 Great Job!',
            style: TextStyle(fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'You scored $finalScore / ${_questions.length}!',
                  style: const TextStyle(fontSize: 18),
                ),
                ActivityResultReport(
                  sessionId: runId,
                  activityName: 'Phonics Training',
                  correctCount: finalScore,
                  totalCount: _questions.length,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  void _backToActivityList() {
    setState(() {
      _selectedActivity = null;
      _currentQuestion = 0;
      _score = 0;
      _feedback = null;
    });
    _updateCompanionContext();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedActivity != 'phonics',
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _backToActivityList();
      },
      child: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_selectedActivity == 'phonics') {
      return _PhonicsView(
        questions: _questions,
        currentQuestion: _currentQuestion,
        score: _score,
        feedback: _feedback,
        onAnswer: _handleAnswer,
        onBack: () {
          setState(() {
            _selectedActivity = null;
            _currentQuestion = 0;
            _score = 0;
            _feedback = null;
          });
          _updateCompanionContext();
        },
      );
    }

    return _ActivityListView(
      activities: _activities,
      onBack: widget.onBack,
      onSelect: (id) {
        _runId = 'learning-${DateTime.now().microsecondsSinceEpoch}';
        ActivityRunLog.start(_runId);
        _questionShownAt = DateTime.now();
        setState(() => _selectedActivity = id);
        _updateCompanionContext();
      },
    );
  }
}

// ─── _ActivityListView ────────────────────────────────────────────────────────

class _ActivityListView extends StatefulWidget {
  final List<_LearningActivity> activities;
  final VoidCallback onBack;
  final void Function(String id) onSelect;

  const _ActivityListView({
    required this.activities,
    required this.onBack,
    required this.onSelect,
  });

  @override
  State<_ActivityListView> createState() => _ActivityListViewState();
}

class _ActivityListViewState extends State<_ActivityListView>
    with SingleTickerProviderStateMixin {
  late AnimationController _headerCtrl;
  late Animation<double> _headerOpacity;
  late Animation<Offset> _headerSlide;

  @override
  void initState() {
    super.initState();
    _headerCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _headerOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOut));
    _headerSlide =
        Tween<Offset>(begin: const Offset(0, -0.2), end: Offset.zero)
            .animate(CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOut));
    _headerCtrl.forward();
  }

  @override
  void dispose() {
    _headerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFEFF6FF), Color(0xFFF5F3FF), Color(0xFFFDF2F8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              FadeTransition(
                opacity: _headerOpacity,
                child: SlideTransition(
                  position: _headerSlide,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OutlinedButton.icon(
                        onPressed: widget.onBack,
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            size: 18),
                        label: const Text('Back to Dashboard'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text('📚 Learning Activities',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF333333),
                          )),
                      const SizedBox(height: 8),
                      const Text('Choose an activity to start learning!',
                          style: TextStyle(
                              fontSize: 16, color: Color(0xFF6B7280))),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Activity cards
              ...widget.activities.asMap().entries.map((entry) =>
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _ActivityCard(
                      activity: entry.value,
                      index: entry.key,
                      onTap: () => widget.onSelect(entry.value.id),
                    ),
                  )),
              const SizedBox(height: 16),

              // Daily challenge banner
              _DailyChallengeBanner(),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── _ActivityCard ────────────────────────────────────────────────────────────

class _ActivityCard extends StatefulWidget {
  final _LearningActivity activity;
  final int index;
  final VoidCallback onTap;

  const _ActivityCard({
    required this.activity,
    required this.index,
    required this.onTap,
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
        vsync: this, duration: const Duration(milliseconds: 350));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(-0.15, 0), end: Offset.zero)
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
    final a = widget.activity;
    final isEasy = a.difficulty == 'Easy';

    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0F000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Icon
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: a.color,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: Text(a.icon,
                      style: const TextStyle(fontSize: 30)),
                ),
                const SizedBox(width: 16),

                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF333333),
                          )),
                      const SizedBox(height: 4),
                      Text(a.description,
                          style: const TextStyle(
                              fontSize: 14, color: Color(0xFF6B7280))),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isEasy
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFFF7ED),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          a.difficulty,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isEasy
                                ? const Color(0xFF166534)
                                : const Color(0xFF9A3412),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Play button
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6),
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x4D8B5CF6),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 26),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── _DailyChallengeBanner ────────────────────────────────────────────────────

class _DailyChallengeBanner extends StatefulWidget {
  @override
  State<_DailyChallengeBanner> createState() => _DailyChallengeBannerState();
}

class _DailyChallengeBannerState extends State<_DailyChallengeBanner>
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
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: const [
            Text('✨', style: TextStyle(fontSize: 48)),
            SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Daily Challenge!',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      )),
                  SizedBox(height: 4),
                  Text(
                    'Complete 3 activities today to earn a special bonus! 🎁',
                    style: TextStyle(
                      fontSize: 15,
                      color: Color(0xE6FFFFFF),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── _PhonicsView ─────────────────────────────────────────────────────────────

class _PhonicsView extends StatefulWidget {
  final List<_PhonicsQuestion> questions;
  final int currentQuestion;
  final int score;
  final String? feedback;
  final void Function(String) onAnswer;
  final VoidCallback onBack;

  const _PhonicsView({
    required this.questions,
    required this.currentQuestion,
    required this.score,
    required this.feedback,
    required this.onAnswer,
    required this.onBack,
  });

  @override
  State<_PhonicsView> createState() => _PhonicsViewState();
}

class _PhonicsViewState extends State<_PhonicsView>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  late Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));
    _scale = Tween<double>(begin: 0.9, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(_PhonicsView old) {
    super.didUpdateWidget(old);
    if (old.currentQuestion != widget.currentQuestion) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.questions[widget.currentQuestion];

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFEFF6FF), Color(0xFFF5F3FF), Color(0xFFFDF2F8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      OutlinedButton.icon(
                        onPressed: widget.onBack,
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            size: 18),
                        label: const Text('Back to Activities'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      // Score chip
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFBBF24),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.star_rounded,
                                color: Colors.white, size: 22),
                            const SizedBox(width: 6),
                            Text('${widget.score * 50} pts',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                )),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Title + progress
                  const Text('🔤 Phonics Training',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF333333),
                      )),
                  const SizedBox(height: 4),
                  Text(
                    'Question ${widget.currentQuestion + 1} of ${widget.questions.length}',
                    style: const TextStyle(
                        fontSize: 15, color: Color(0xFF6B7280)),
                  ),
                  const SizedBox(height: 24),

                  // Question card (animates per question)
                  ScaleTransition(
                    scale: _scale,
                    child: FadeTransition(
                      opacity: _opacity,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 16,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Play sound button
                            if (q.audio != null) ...[
                              OutlinedButton.icon(
                                onPressed: () {},
                                icon: const Icon(Icons.volume_up_rounded,
                                    size: 22),
                                label: const Text('Play Sound'),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 24, vertical: 14),
                                  shape: RoundedRectangleBorder(
                                      borderRadius:
                                      BorderRadius.circular(12)),
                                ),
                              ),
                              const SizedBox(height: 20),
                            ],

                            // Question
                            Text(
                              q.question,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF333333),
                                height: 1.4,
                              ),
                            ),

                            // Image hint
                            if (q.image != null) ...[
                              const SizedBox(height: 16),
                              Text(q.image!,
                                  style: const TextStyle(fontSize: 72)),
                            ],
                            const SizedBox(height: 28),

                            // Answer options
                            ...q.options.asMap().entries.map((entry) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _OptionButton(
                                  label: entry.value,
                                  index: entry.key,
                                  onTap: () =>
                                      widget.onAnswer(entry.value),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Feedback overlay
            if (widget.feedback != null) _FeedbackOverlay(feedback: widget.feedback!),
          ],
        ),
      ),
    );
  }
}

// ─── _OptionButton ────────────────────────────────────────────────────────────

class _OptionButton extends StatefulWidget {
  final String label;
  final int index;
  final VoidCallback onTap;

  const _OptionButton({
    required this.label,
    required this.index,
    required this.onTap,
  });

  @override
  State<_OptionButton> createState() => _OptionButtonState();
}

class _OptionButtonState extends State<_OptionButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(-0.1, 0), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    Future.delayed(Duration(milliseconds: widget.index * 80),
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
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: const Color(0xFFE5E7EB), width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              widget.label,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: Color(0xFF333333),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── _FeedbackOverlay ─────────────────────────────────────────────────────────

class _FeedbackOverlay extends StatefulWidget {
  final String feedback; // 'correct' | 'incorrect'
  const _FeedbackOverlay({required this.feedback});

  @override
  State<_FeedbackOverlay> createState() => _FeedbackOverlayState();
}

class _FeedbackOverlayState extends State<_FeedbackOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _bgOpacity;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));
    _bgOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _scale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCorrect = widget.feedback == 'correct';

    return FadeTransition(
      opacity: _bgOpacity,
      child: Container(
        color: Colors.black54,
        alignment: Alignment.center,
        child: ScaleTransition(
          scale: _scale,
          child: Container(
            padding: const EdgeInsets.all(48),
            decoration: BoxDecoration(
              color: isCorrect
                  ? const Color(0xFF22C55E)
                  : const Color(0xFFEF4444),
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isCorrect ? Icons.check_rounded : Icons.close_rounded,
                  color: Colors.white,
                  size: 80,
                ),
                const SizedBox(height: 16),
                Text(
                  isCorrect ? 'Excellent! 🎉' : 'Try Again!',
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isCorrect ? '+50 points' : 'Keep practicing!',
                  style: const TextStyle(
                      fontSize: 20, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}