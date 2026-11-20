// lib/screens/child/games/fill_the_blank_screen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import '../../../services/activity_progress_service.dart';
import '../../../services/activity_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import '../../../theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../services/activity_run_log.dart';
import '../../../widgets/activity_result_report.dart';

// ============================================================================
// DATA MODELS
// ============================================================================

class ClozeOption {
  final String text;
  final bool isCorrect;

  const ClozeOption({
    required this.text,
    required this.isCorrect,
  });
}

class ClozeRound {
  final String sentenceId;
  final String fullSentence;
  final String blankWord;
  final String? imageUrl;
  final String skillTag;
  final List<ClozeOption> options;

  const ClozeRound({
    required this.sentenceId,
    required this.fullSentence,
    required this.blankWord,
    required this.imageUrl,
    required this.skillTag,
    required this.options,
  });

  String get sentenceWithBlank {
    if (blankWord.isEmpty) return fullSentence;
    final pattern = RegExp(r'\b' + RegExp.escape(blankWord) + r'\b', caseSensitive: false);
    if (fullSentence.contains(pattern)) {
      return fullSentence.replaceFirst(pattern, '_____');
    }
    return fullSentence.replaceFirst(blankWord, '_____');
  }
}

// ============================================================================
// MAIN GAME SCREEN
// ============================================================================

class FillTheBlankScreen extends StatefulWidget {
  final String childId;

  const FillTheBlankScreen({Key? key, required this.childId}) : super(key: key);

  @override
  State<FillTheBlankScreen> createState() => _FillTheBlankScreenState();
}

class _FillTheBlankScreenState extends State<FillTheBlankScreen>
    with TickerProviderStateMixin {
  static const String _activityCode = 'fill_the_blank';
  static const int _roundsPerSession = 10;

  String _resolvedChildId = '';
  int _currentLevel = 1;
  int _unlockedLevel = 1;
  int _bestScore = 0;

  bool _isLoading = true;
  bool _isPlaying = false;
  bool _isFinished = false;

  int _currentRoundIndex = 0;
  int _correctCount = 0;
  int _totalPossibleCount = 0;
  int _score = 0;
  int _attemptCounter = 0;

  List<ClozeRound> _rounds = [];
  String? _sessionId;
  DateTime? _levelStartedAt;
  String? _activityUUID;
  final Stopwatch _roundStopwatch = Stopwatch();

  // Round State
  int _roundRetries = 0; // 0 = 1st try, 1 = retry, 2 = revealed
  bool _isSceneColored = false;
  String? _selectedOptionText;
  String? _shakingOptionText;
  bool _isLocked = false;

  late AnimationController _shakeCtrl;
  late Animation<double> _shakeAnim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CompanionController>().updateScreenContext({
        'screen': 'fill_the_blank_level_select',
        'description': 'Child is choosing a level in Fill the Blank, no round started yet.',
      });
    });

    _resolvedChildId = widget.childId;
    // ...rest unchanged

    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _shakeAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -8.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -8.0, end: 8.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8.0, end: -4.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -4.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeCtrl, curve: Curves.easeInOut));

    _loadProgress();
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProgress() async {
    setState(() => _isLoading = true);

    try {
      // 1. Resolve Child ID if empty
      if (_resolvedChildId.isEmpty) {
        final user = authService.currentUser;
        if (user != null) {
          final data = await supabase
              .from('children')
              .select('id')
              .eq('parent_id', user.id)
              .maybeSingle();
          if (data != null && data['id'] != null) {
            _resolvedChildId = data['id'].toString();
          }
        }
      }

      // 2. Fetch Activity ID
      _activityUUID = await ActivityProgressService.getActivityId(_activityCode);

      // 3. Fetch Unlocked Level & Best Score
      if (_resolvedChildId.isNotEmpty) {
        _unlockedLevel = await ActivityProgressService.getUnlockedLevel(
          childId: _resolvedChildId,
          activityCode: _activityCode,
        );

        _bestScore = await ActivityProgressService.getBestScore(
          childId: _resolvedChildId,
          activityCode: _activityCode,
          levelNumber: _currentLevel,
        );
      }
    } catch (e) {
      debugPrint('FillTheBlank _loadProgress error: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // --- Dynamic Database Fetching with No-Repeat Logic ---

  Future<List<ClozeRound>> _fetchAndBuildRounds(int level) async {
    if (_activityUUID == null) return [];

    List<String> excludedWordIds = [];
    try {
      if (_resolvedChildId.isNotEmpty) {
        final lastSession = await supabase
            .from('activity_sessions')
            .select('id')
            .eq('child_id', _resolvedChildId)
            .eq('activity_id', _activityUUID!)
            .eq('level_number', level)
            .not('completed_at', 'is', null)
            .order('completed_at', ascending: false)
            .limit(1)
            .maybeSingle();

        if (lastSession != null && lastSession['id'] != null) {
          final prevAttempts = await supabase
              .from('activity_attempts')
              .select('word_id')
              .eq('session_id', lastSession['id'] as String);

          excludedWordIds = (prevAttempts as List)
              .map((a) => a['word_id']?.toString())
              .whereType<String>()
              .toList();
        }
      }
    } catch (e) {
      debugPrint('Error finding recent attempts: $e');
    }

    try {
      final actWordsResponse = await supabase
          .from('activity_words')
          .select('id, word_id, skill_tag')
          .eq('activity_id', _activityUUID!)
          .eq('level_number', level);

      if (actWordsResponse == null || (actWordsResponse as List).isEmpty) {
        return [];
      }

      List<ClozeRound> allRounds = [];

      for (var actWord in (actWordsResponse as List)) {
        final actWordId = actWord['id'].toString();
        final sentenceWordId = actWord['word_id'].toString();
        final rawTag = actWord['skill_tag']?.toString();
        final skillTag = (rawTag != null && rawTag.isNotEmpty) ? rawTag : SkillTags.clozeContext;

        // Fetch sentence row
        final sentenceRow = await supabase
            .from('words')
            .select('id, word_text, image_url, blank_word_id')
            .eq('id', sentenceWordId)
            .maybeSingle();

        if (sentenceRow == null) continue;

        final fullSentence = sentenceRow['word_text']?.toString() ?? '';
        final blankWordId = sentenceRow['blank_word_id']?.toString();
        final imageUrl = sentenceRow['image_url']?.toString();

        // Fetch blank word text
        String blankWord = '';
        if (blankWordId != null && blankWordId.isNotEmpty) {
          final blankRow = await supabase
              .from('words')
              .select('word_text')
              .eq('id', blankWordId)
              .maybeSingle();
          blankWord = blankRow?['word_text']?.toString() ?? '';
        }

        // Fetch options from activity_word_options
        final optionsResponse = await supabase
            .from('activity_word_options')
            .select('is_correct, option_text, words(word_text)')
            .eq('activity_word_id', actWordId);

        List<ClozeOption> options = [];
        for (var opt in (optionsResponse as List? ?? [])) {
          String optText = opt['option_text']?.toString() ?? '';
          if (optText.isEmpty && opt['words'] != null) {
            optText = opt['words']['word_text']?.toString() ?? '';
          }
          if (optText.isNotEmpty) {
            options.add(ClozeOption(
              text: optText,
              isCorrect: opt['is_correct'] == true,
            ));
          }
        }

        options.shuffle();

        allRounds.add(ClozeRound(
          sentenceId: sentenceWordId,
          fullSentence: fullSentence,
          blankWord: blankWord,
          imageUrl: imageUrl,
          skillTag: skillTag,
          options: options,
        ));
      }

      List<ClozeRound> pool = allRounds
          .where((r) => !excludedWordIds.contains(r.sentenceId))
          .toList();

      if (pool.length < _roundsPerSession) {
        pool = List.from(allRounds);
      }
      pool.shuffle();

      return pool.take(_roundsPerSession).toList();
    } catch (e) {
      debugPrint('FillTheBlank _fetchAndBuildRounds error: $e');
      return [];
    }
  }

  Future<void> _startSession(int level) async {
    _levelStartedAt = DateTime.now();
    setState(() => _isLoading = true);
    _currentLevel = level;
    _currentRoundIndex = 0;
    _correctCount = 0;
    _score = 0;
    _attemptCounter = 0;
    _isFinished = false;

    _rounds = await _fetchAndBuildRounds(level);

    if (_rounds.isEmpty) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No sentences available for this level in database.')),
        );
      }
      return;
    }

    _totalPossibleCount = _rounds.length;

    try {
      if (_activityUUID != null && _resolvedChildId.isNotEmpty) {
        final res = await supabase.from('activity_sessions').insert({
          'child_id': _resolvedChildId,
          'activity_id': _activityUUID,
          'level_number': _currentLevel,
          'started_at': DateTime.now().toUtc().toIso8601String(),
          'total_rounds': _rounds.length,
        }).select('id').maybeSingle();

        _sessionId = res?['id'] as String?;
        ActivityRunLog.start(_sessionId);
      }
    } catch (e) {
      debugPrint('Error starting session: $e');
      _sessionId = null;
    }

    setState(() {
      _isLoading = false;
      _isPlaying = true;
    });

    _setupRound();
  }

  void _setupRound() {
    _roundStopwatch.reset();
    _roundStopwatch.start();

    final round = _rounds[_currentRoundIndex];
    context.read<CompanionController>().updateScreenContext({
      'screen': 'fill_the_blank',
      'level': _currentLevel,
      'sentence': round.sentenceWithBlank,
    });

    setState(() {
      _roundRetries = 0;
      _isSceneColored = false;
      _selectedOptionText = null;
      _shakingOptionText = null;
      _isLocked = false;
    });
  }

  // --- Interaction & Scaffolding ---

  void _onOptionSelected(ClozeOption option, ClozeRound round) async {
    if (_isLocked) return;

    if (_roundRetries == 0) {
      _roundStopwatch.stop();

      final wasCorrectFirstTry = option.isCorrect;

      if (_sessionId != null) {
        try {
          await ActivityService.logAttempt(
            sessionId: _sessionId!,
            wordId: round.sentenceId,
            skillTag: round.skillTag.isNotEmpty
                ? round.skillTag
                : SkillTags.comprehensionCloze,
            targetText: round.fullSentence,
            selectedAnswer: option.text,
            wasCorrect: wasCorrectFirstTry,
            responseTimeMs: _roundStopwatch.elapsedMilliseconds,
          );
        } catch (e) {
          debugPrint('Error logging attempt: $e');
        }
      }

      if (wasCorrectFirstTry) {
        _correctCount++;
        _score += 10;
        context.read<CompanionController>().reportCorrectAnswer();
        _triggerSuccessTransition(option.text);
      } else {
        context.read<CompanionController>().reportWrongAnswer();
        _triggerRetryScaffold(option.text);
      }
    } else if (_roundRetries == 1) {
      if (option.isCorrect) {
        _score += 5;
        context.read<CompanionController>().reportCorrectAnswer();
        _triggerSuccessTransition(option.text);
      } else {
        context.read<CompanionController>().reportWrongAnswer();
        _triggerRevealTransition(round.blankWord);
      }
    }
  }

  void _triggerSuccessTransition(String selectedText) {
    setState(() {
      _isLocked = true;
      _selectedOptionText = selectedText;
      _isSceneColored = true;
    });

    Future.delayed(const Duration(milliseconds: 1400), _nextRound);
  }

  void _triggerRetryScaffold(String wrongText) {
    setState(() {
      _roundRetries = 1;
      _shakingOptionText = wrongText;
    });
    _shakeCtrl.forward(from: 0).then((_) {
      if (mounted) setState(() => _shakingOptionText = null);
    });
  }

  void _triggerRevealTransition(String correctWord) {
    setState(() {
      _isLocked = true;
      _roundRetries = 2;
      _selectedOptionText = correctWord;
      _isSceneColored = true;
    });

    Future.delayed(const Duration(milliseconds: 1800), _nextRound);
  }

  void _nextRound() {
    if (_currentRoundIndex + 1 < _rounds.length) {
      setState(() => _currentRoundIndex++);
      _setupRound();
    } else {
      _finishGame();
    }
  }

  Future<void> _finishGame() async {
    double accuracy = _totalPossibleCount > 0
        ? (_correctCount / _totalPossibleCount) * 100.0
        : 0.0;
    if (accuracy > 100) accuracy = 100;
    bool passed = accuracy >= 70.0;

    if (_sessionId != null) {
      try {
        await supabase.from('activity_sessions').update({
          'completed_at': DateTime.now().toUtc().toIso8601String(),
          'correct_count': _correctCount,
          'score': _score,
          'accuracy_percent': accuracy,
          'passed': passed,
        }).eq('id', _sessionId!);
      } catch (e) {
        debugPrint('Error completing session: $e');
      }
    }

    if (_resolvedChildId.isNotEmpty && _activityUUID != null) {
      await ActivityService.finishSession(
        childId: _resolvedChildId,
        activityId: _activityUUID!,
        levelNumber: _currentLevel,
        passed: passed,
      );
    }

    setState(() {
      _isPlaying = false;
      _isFinished = true;
    });
    _loadProgress();
  }

  // ============================================================================
  // UI BUILDERS
  // ============================================================================

  Future<void> _handleBack() async {
    if (!_isPlaying) {
      Navigator.of(context).pop();
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave game?',
      message: 'Your progress in this round will be lost.',
      confirmLabel: 'Leave',
      cancelLabel: 'Keep playing',
    );
    if (leave && mounted) Navigator.of(context).pop();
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
      backgroundColor: const Color(0xFFFFF9F5),
      appBar: AppBar(
        title: const Text(
          'Fill the Blank',
          style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF5D4037)),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF5D4037)),
          onPressed: _handleBack,
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFE65100)))
          : _isPlaying
          ? _buildPlayScreen()
          : _isFinished
          ? _buildResultsScreen()
          : _buildLevelSelectScreen(),
    );
  }

  Widget _buildLevelSelectScreen() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Complete the Scene! 🎨',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF4E342E)),
          ),
          const SizedBox(height: 8),
          Text(
            'Best Score: $_bestScore pts',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: Color(0xFFE65100), fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 32),
          Expanded(
            child: ListView.builder(
              itemCount: 3,
              itemBuilder: (context, index) {
                final levelNum = index + 1;
                final isUnlocked = levelNum <= _unlockedLevel;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Card(
                    elevation: isUnlocked ? 3 : 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    color: isUnlocked ? Colors.white : const Color(0xFFEEEEEE),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: CircleAvatar(
                        radius: 28,
                        backgroundColor: isUnlocked ? const Color(0xFFFFE0B2) : Colors.grey.shade300,
                        child: Icon(
                          isUnlocked ? Icons.auto_awesome : Icons.lock,
                          color: isUnlocked ? const Color(0xFFE65100) : Colors.grey,
                          size: 28,
                        ),
                      ),
                      title: Text(
                        'Story Level $levelNum',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                      ),
                      subtitle: Text(
                        levelNum == 1
                            ? 'Ages 5-6 (Clear Vocabulary)'
                            : levelNum == 2
                            ? 'Ages 7-8 (Grammar & Tenses)'
                            : 'Ages 9-10 (Context Clues)',
                      ),
                      trailing: isUnlocked
                          ? const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFFE65100))
                          : null,
                      onTap: isUnlocked ? () => _startSession(levelNum) : null,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayScreen() {
    if (_rounds.isEmpty || _currentRoundIndex >= _rounds.length) {
      return const SizedBox.shrink();
    }
    final round = _rounds[_currentRoundIndex];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Story ${_currentRoundIndex + 1}/${_rounds.length}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF5D4037)),
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.stars_rounded, color: Colors.amber, size: 24),
                  const SizedBox(width: 4),
                  Text('$_score', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
            ],
          ),
        ),
        LinearProgressIndicator(
          value: (_currentRoundIndex + 1) / _rounds.length,
          backgroundColor: const Color(0xFFFFE0B2),
          color: const Color(0xFFE65100),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _buildSceneIllustration(round),
                const SizedBox(height: 24),
                _buildSentenceCard(round),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: round.options.map((option) {
                    return _buildOptionButton(option, round);
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSceneIllustration(ClozeRound round) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 700),
      height: 210,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: ColorFiltered(
          colorFilter: _isSceneColored
              ? const ColorFilter.mode(Colors.transparent, BlendMode.multiply)
              : const ColorFilter.mode(Colors.grey, BlendMode.saturation),
          child: round.imageUrl != null && round.imageUrl!.isNotEmpty
              ? Image.network(
            round.imageUrl!,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _buildScenePlaceholder(),
          )
              : _buildScenePlaceholder(),
        ),
      ),
    );
  }

  Widget _buildScenePlaceholder() {
    return Container(
      color: const Color(0xFFFFF3E0),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _isSceneColored ? Icons.palette : Icons.palette_outlined,
              size: 56,
              color: _isSceneColored ? const Color(0xFFE65100) : Colors.grey.shade400,
            ),
            const SizedBox(height: 8),
            Text(
              _isSceneColored ? '✨ Scene Revealed in Full Color! ✨' : 'Complete the sentence to color the scene!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: _isSceneColored ? const Color(0xFFE65100) : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSentenceCard(ClozeRound round) {
    final displayText = _selectedOptionText != null
        ? round.fullSentence
        : round.sentenceWithBlank;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFCC80), width: 1.5),
      ),
      child: Text(
        displayText,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          height: 1.4,
          color: Color(0xFF3E2723),
        ),
      ),
    );
  }

  Widget _buildOptionButton(ClozeOption option, ClozeRound round) {
    final isShaking = _shakingOptionText == option.text;
    final isChosen = _selectedOptionText == option.text;

    return AnimatedBuilder(
      animation: _shakeAnim,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(isShaking ? _shakeAnim.value : 0, 0),
          child: child,
        );
      },
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: isChosen
              ? (option.isCorrect ? Colors.green : const Color(0xFFE65100))
              : Colors.white,
          foregroundColor: isChosen ? Colors.white : const Color(0xFF4E342E),
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isChosen
                  ? Colors.transparent
                  : const Color(0xFFFFB74D),
              width: 2,
            ),
          ),
        ),
        onPressed: () => _onOptionSelected(option, round),
        child: Text(
          option.text,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildResultsScreen() {
    double accuracy = _totalPossibleCount > 0
        ? (_correctCount / _totalPossibleCount) * 100.0
        : 0.0;
    if (accuracy > 100) accuracy = 100;
    bool passed = accuracy >= 70.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            passed ? Icons.emoji_events_rounded : Icons.replay_rounded,
            size: 80,
            color: passed ? Colors.amber : const Color(0xFFE65100),
          ),
          const SizedBox(height: 16),
          Text(
            passed ? 'Storybook Complete! 📖✨' : 'Great Practice!',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF3E2723)),
          ),
          const SizedBox(height: 12),
          Text(
            'Score: $_score pts',
            style: const TextStyle(fontSize: 20, color: Color(0xFFE65100), fontWeight: FontWeight.bold),
          ),
          Text(
            'Accuracy: ${accuracy.toStringAsFixed(0)}%',
            style: TextStyle(fontSize: 16, color: Colors.black.withOpacity(0.6)),
          ),
          const SizedBox(height: 36),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE65100),
              padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: () {
              setState(() => _isFinished = false);
              context.read<CompanionController>().updateScreenContext({
                'screen': 'fill_the_blank_level_select',
                'description': 'Child just finished a round and is back choosing a level in Fill the Blank.',
              });
            },
            child: const Text('Back to Levels', style: TextStyle(fontSize: 18, color: Colors.white)),
          ),
          const SizedBox(height: 24),
          ActivityResultReport(
            key: ValueKey(_sessionId),
            sessionId: _sessionId,
            activityName: 'Fill the Blank',
            levelNumber: _currentLevel,
            accuracyPercent: accuracy.round(),
            correctCount: _correctCount,
            totalCount: _totalPossibleCount,
            startedAt: _levelStartedAt,
          ),
        ],
      ),
    );
  }
}