import '../../services/word_audio_service.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../services/phonological_assessment_service.dart';
import '../../services/assessment_models.dart';
import '../../app_router.dart';
import '../../services/auth_service.dart'; // if needed
import '../../services/notification_service.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';
import '../../theme/app_theme.dart' show AppNav;
import '../../widgets/shrink_to_fit.dart';

class SoundGamesScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const SoundGamesScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<SoundGamesScreen> createState() => _SoundGamesScreenState();
}

class _SoundGamesScreenState extends State<SoundGamesScreen>
    with TickerProviderStateMixin {

  // ── Backend state ──────────────────────────────────────────
  List<AssessmentQuestion> _questions = [];
  final List<AssessmentResult> _results = [];
  String? _sessionId;
  bool _isLoadingData = true;
  String? _loadError;
  String? _childId;
  String? _childName;   // ← keep
  int? _childAge;


  // ── Question state ─────────────────────────────────────────
  int _currentIndex = 0;
  int? _selectedAnswer;   // index into options list
  DateTime? _questionStartTime;

  // ── Audio ──────────────────────────────────────────────────
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _playing = false;

  // ── Animations ─────────────────────────────────────────────
  late AnimationController _charCtrl;
  late Animation<double> _charOpacity;
  late Animation<Offset> _charSlide;

  late AnimationController _btnEntryCtrl;
  late Animation<double> _btnScale;

  late AnimationController _btnPulseCtrl;
  late Animation<double> _btnPulse;

  late AnimationController _progressCtrl;
  late Animation<double> _progressAnim;

  // ── Card entrance controller ───────────────────────────────
  late AnimationController _cardCtrl;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _loadSession();
  }

  void _initAnimations() {
    _charCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _charOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _charCtrl, curve: Curves.easeOut));
    _charSlide =
        Tween<Offset>(begin: const Offset(0, -0.2), end: Offset.zero)
            .animate(CurvedAnimation(parent: _charCtrl, curve: Curves.easeOut));
    _charCtrl.forward();

    _btnEntryCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _btnScale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _btnEntryCtrl, curve: Curves.elasticOut));
    _btnEntryCtrl.forward();

    _btnPulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500))
      ..repeat(reverse: true);
    _btnPulse = Tween<double>(begin: 1.0, end: 1.2).animate(
        CurvedAnimation(parent: _btnPulseCtrl, curve: Curves.easeInOut));

    _progressCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _progressAnim = Tween<double>(begin: 0, end: 0)
        .animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));

    _cardCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));
  }

  @override
  void dispose() {
    _charCtrl.dispose();
    _btnEntryCtrl.dispose();
    _btnPulseCtrl.dispose();
    _progressCtrl.dispose();
    _cardCtrl.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  // ── Data loading ───────────────────────────────────────────

  Future<void> _loadSession() async {
    try {
      final questions = await phonologicalAssessmentService.fetchSessionQuestions();
      final sessionId = await phonologicalAssessmentService.startSession();
      final child = await phonologicalAssessmentService.getCurrentChild();

      if (mounted) {
        setState(() {
          _questions = questions;
          _sessionId = sessionId;
          _childId = child?['id'] as String?;
          _childName = child?['name'] as String?;
          _childAge = (child?['age'] as num?)?.toInt();
          _isLoadingData = false;
        });
        context.read<CompanionController>().updateScreenContext({
          'screen': 'sound_games',
          'category': _questions.isNotEmpty ? _questions[_currentIndex].taskCategory : null,
          'itemNumber': _currentIndex + 1,
          'totalItems': _questions.length,
        });
        _updateProgress();
        _questionStartTime = DateTime.now();
        _cardCtrl.forward(from: 0);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString();
          _isLoadingData = false;
        });
      }
    }
  }

  // ── Audio ──────────────────────────────────────────────────

  Future<void> _handlePlayAudio() async {
    if (_playing || _questions.isEmpty) return;
    final url = phonologicalAssessmentService.getAudioUrl(
        _questions[_currentIndex].audioFilename);
    if (url == null) return;

    setState(() => _playing = true);
    try {
      await WordAudioService.applySpeed(_audioPlayer);
      await _audioPlayer.play(UrlSource(url));
      await WordAudioService.applySpeed(_audioPlayer);
      _audioPlayer.onPlayerComplete.first.then((_) {
        if (mounted) setState(() => _playing = false);
      });
    } catch (_) {
      if (mounted) setState(() => _playing = false);
    }
  }

  // ── Answer selection ───────────────────────────────────────

  Future<void> _handleSelectAnswer(int optionIndex) async {
    if (_selectedAnswer != null || _sessionId == null) return;

    final question = _questions[_currentIndex];
    final selectedText = question.options[optionIndex];
    final isCorrect = selectedText.toLowerCase() ==
        question.correctAnswer.toLowerCase();
    final responseMs = _questionStartTime != null
        ? DateTime.now().difference(_questionStartTime!).inMilliseconds
        : 3000;

    setState(() => _selectedAnswer = optionIndex);

    // Save result to Supabase
    final result = AssessmentResult(
      questionId: question.id,
      taskCategory: question.taskCategory,
      isCorrect: isCorrect,
      responseTimeMs: responseMs,
      childAnswer: selectedText,
    );
    _results.add(result);

    await phonologicalAssessmentService.saveResult(
      sessionId: _sessionId!,
      result: result,
    );

    // Wait then advance
    await Future.delayed(const Duration(milliseconds: 1200));
    if (mounted) _advanceQuestion();
  }

  Future<void> _advanceQuestion() async {
    if (_currentIndex < _questions.length - 1) {
      setState(() {
        _currentIndex++;
        _selectedAnswer = null;
        _questionStartTime = DateTime.now();
      });
      context.read<CompanionController>().updateScreenContext({
        'screen': 'sound_games',
        'category': _questions[_currentIndex].taskCategory,
        'itemNumber': _currentIndex + 1,
        'totalItems': _questions.length,
      });
      _updateProgress();
      await _audioPlayer.stop();
      setState(() => _playing = false);
      _cardCtrl.forward(from: 0);
    } else {
      // All questions done — score and complete
      await _finishSession();
    }
  }

  // In sound_games_screen.dart, update _finishSession:
  Future<void> _finishSession() async {
    if (_sessionId == null) return;
    final score = await phonologicalAssessmentService.completeSession(
      sessionId: _sessionId!,
      results: _results,
    );

    // Notify parent + linked teachers (non-blocking)
    NotificationService.sendAssessmentNotification(
      childId:        _childId,
      assessmentType: 'Sound Games',
      score:          score.totalScore.round(),
      riskLevel:      score.riskLabel,
    );

    if (mounted) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.assessmentComplete,
            (r) => false,
        arguments: {
          'score': score,
          'results': _results,
          'questions': _questions,
          'childName': _childName ?? 'Child',
          'childAge': _childAge,
        },
      );
    }
  }

  void _updateProgress() {
    if (_questions.isEmpty) return;
    final progress = (_currentIndex + 1) / _questions.length;
    _progressAnim = Tween<double>(
      begin: _progressAnim.value,
      end: progress,
    ).animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));
    _progressCtrl.forward(from: 0);
  }

  // ── Build ──────────────────────────────────────────────────

  Future<void> _handleBack() async {
    final active =
        !_isLoadingData && _loadError == null && _questions.isNotEmpty;
    if (!active) {
      widget.onBack();
      return;
    }
    // Last question answered, session is being saved: ignore for a moment.
    if (_selectedAnswer != null && _currentIndex >= _questions.length - 1) {
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave activity?',
      message: 'You will need to start this activity again.',
      confirmLabel: 'Leave',
      cancelLabel: 'Keep going',
    );
    if (leave && mounted) widget.onBack();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: Column(
        children: [
          _StickyHeader(
            onBack: _handleBack,
            progressAnim: _progressAnim,
            progressCtrl: _progressCtrl,
            currentIndex: _currentIndex,
            total: _questions.length,
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoadingData) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Color(0xFF6366F1)),
            SizedBox(height: 16),
            Text('Loading questions...',
                style: TextStyle(color: Color(0xFF6B7280))),
          ],
        ),
      );
    }

    if (_loadError != null) {
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('😕', style: TextStyle(fontSize: 48)),
                    const SizedBox(height: 16),
                    const Text('Could not load questions.',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF333333))),
                    const SizedBox(height: 8),
                    Text(_loadError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF6B7280))),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () {
                        setState(() { _isLoadingData = true; _loadError = null; });
                        _loadSession();
                      },
                      child: const Text('Try Again'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_questions.isEmpty) return const SizedBox();

    final question = _questions[_currentIndex];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      child: Column(
        children: [
          // Replace the Column children inside SingleChildScrollView in _buildBody:

// Category badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _categoryColor(question.taskCategory).withOpacity(0.15),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _categoryLabel(question.taskCategory),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _categoryColor(question.taskCategory),
              ),
            ),
          ),
          const SizedBox(height: 24),

// Question card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                // Audio button
                ScaleTransition(
                  scale: _btnScale,
                  child: _AudioButton(
                    playing: _playing,
                    pulseAnim: _btnPulse,
                    onTap: _handlePlayAudio,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _playing ? 'Playing...' : 'Tap to listen',
                  style: TextStyle(
                    fontSize: 13,
                    color: _playing
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF9CA3AF),
                  ),
                ),
                const SizedBox(height: 20),
                const Divider(color: Color(0xFFE5E7EB)),
                const SizedBox(height: 20),
                // Question text
                Text(
                  question.instructionText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

// Question counter
          Text(
            'Question ${_currentIndex + 1} of ${_questions.length}',
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF9CA3AF),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),

          // Answer options
          _buildAnswerGrid(question),
        ],
      ),
    );
  }

  Widget _buildAnswerGrid(AssessmentQuestion question) {
    // Determine layout: 2 options = full-width rows, 4 options = 2x2 grid
    final isTwoOptions = question.options.length == 2;

    if (isTwoOptions) {
      return Column(
        children: question.options.asMap().entries.map((e) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildAnswerCard(
              optionIndex: e.key,
              text: e.value,
              question: question,
              fullWidth: true,
            ),
          );
        }).toList(),
      );
    }

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.2,
      children: question.options.asMap().entries.map((e) {
        return _buildAnswerCard(
          optionIndex: e.key,
          text: e.value,
          question: question,
          fullWidth: false,
        );
      }).toList(),
    );
  }

  Widget _buildAnswerCard({
    required int optionIndex,
    required String text,
    required AssessmentQuestion question,
    required bool fullWidth,
  }) {
    final isSelected = _selectedAnswer == optionIndex;
    final isCorrect = text.toLowerCase() == question.correctAnswer.toLowerCase();
    final hasAnswered = _selectedAnswer != null;

    Color bgColor = Colors.white;
    Color borderColor = const Color(0xFFE5E7EB);
    Color textColor = const Color(0xFF333333);

    if (isSelected) {
      bgColor = isCorrect ? const Color(0xFF10B981) : const Color(0xFFEF4444);
      borderColor = Colors.transparent;
      textColor = Colors.white;
    } else if (hasAnswered && isCorrect) {
      // Show correct answer in green even if not selected
      bgColor = const Color(0xFF10B981).withOpacity(0.15);
      borderColor = const Color(0xFF10B981);
    }

    return GestureDetector(
      onTap: hasAnswered ? null : () => _handleSelectAnswer(optionIndex),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: fullWidth ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 2),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? (isCorrect
                  ? const Color(0x6610B981)
                  : const Color(0x66EF4444))
                  : const Color(0x14000000),
              blurRadius: isSelected ? 20 : 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ShrinkToFit(
          child: Row(
            mainAxisAlignment: fullWidth
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  text.toUpperCase() == text ? text : _capitalize(text),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              if (isSelected)
                Icon(
                  isCorrect ? Icons.check_circle : Icons.cancel,
                  color: Colors.white,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _categoryLabel(String cat) {
    const labels = {
      'rhyme_detection': '🎵 Rhyme Detection',
      'initial_sound': '🔤 Initial Sound',
      'blending': '🔗 Phoneme Blending',
      'segmentation': '✂️ Segmentation',
      'deletion': '🗑️ Phoneme Deletion',
    };
    return labels[cat] ?? cat;
  }

  Color _categoryColor(String cat) {
    const colors = {
      'rhyme_detection': Color(0xFF6366F1),
      'initial_sound': Color(0xFF10B981),
      'blending': Color(0xFFF59E0B),
      'segmentation': Color(0xFFEF4444),
      'deletion': Color(0xFF8B5CF6),
    };
    return colors[cat] ?? const Color(0xFF6366F1);
  }
}

// ─── Reused widgets from original (unchanged) ─────────────────────────────────

class _StickyHeader extends StatelessWidget {
  final VoidCallback onBack;
  final Animation<double> progressAnim;
  final AnimationController progressCtrl;
  final int currentIndex;
  final int total;

  const _StickyHeader({
    required this.onBack,
    required this.progressAnim,
    required this.progressCtrl,
    required this.currentIndex,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        color: Colors.white,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: onBack,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.arrow_back_ios_new_rounded,
                          size: 22, color: Color(0xFF6366F1)),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Sound Games 🎧',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333),
                      ),
                    ),
                  ),
                  const SizedBox(width: 40),
                ],
              ),
            ),
            AnimatedBuilder(
              animation: progressAnim,
              builder: (_, __) => LinearProgressIndicator(
                value: progressAnim.value,
                minHeight: 4,
                backgroundColor: const Color(0xFFE5E7EB),
                valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF6366F1)),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE5E7EB)),
          ],
        ),
      ),
    );
  }
}

class _CharacterBlock extends StatelessWidget {
  const _CharacterBlock();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text('🦜', style: TextStyle(fontSize: 72)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Text(
            'Listen closely!',
            style: TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
          ),
        ),
      ],
    );
  }
}

class _AudioButton extends StatefulWidget {
  final bool playing;
  final Animation<double> pulseAnim;
  final VoidCallback onTap;

  const _AudioButton({
    required this.playing,
    required this.pulseAnim,
    required this.onTap,
  });

  @override
  State<_AudioButton> createState() => _AudioButtonState();
}

class _AudioButtonState extends State<_AudioButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: widget.playing
                  ? [const Color(0xFFF59E0B), const Color(0xFFD97706)]
                  : [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.playing
                    ? const Color(0x99F59E0B)
                    : const Color(0x666366F1),
                blurRadius: widget.playing ? 40 : 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: widget.playing
              ? AnimatedBuilder(
            animation: widget.pulseAnim,
            builder: (_, __) => Transform.scale(
              scale: widget.pulseAnim.value,
              child: const Icon(Icons.volume_up_rounded,
                  size: 52, color: Colors.white),
            ),
          )
              : const Icon(Icons.volume_up_rounded,
              size: 52, color: Colors.white),
        ),
      ),
    );
  }
}