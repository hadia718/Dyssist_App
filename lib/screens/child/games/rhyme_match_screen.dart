// lib/screens/child/games/rhyme_match_screen.dart

import '../../../services/word_audio_service.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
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

class RhymeWord {
  final String id;
  final String wordText;
  final String contentKey;
  final String? audioUrl;

  const RhymeWord({
    required this.id,
    required this.wordText,
    required this.contentKey,
    this.audioUrl,
  });
}

class RhymeRound {
  final RhymeWord target;
  final RhymeWord correctRhyme;
  final List<RhymeWord> options;

  const RhymeRound({
    required this.target,
    required this.correctRhyme,
    required this.options,
  });
}

// ============================================================================
// MAIN GAME SCREEN
// ============================================================================

class RhymeMatchScreen extends StatefulWidget {
  final String childId;

  const RhymeMatchScreen({Key? key, required this.childId}) : super(key: key);

  @override
  State<RhymeMatchScreen> createState() => _RhymeMatchScreenState();
}

class _RhymeMatchScreenState extends State<RhymeMatchScreen>
    with TickerProviderStateMixin {
  static const String _activityCode = 'rhyme_match';
  static const int _roundsPerSession = 10;

  // Visual Styling
  static const Color _bgColor = Color(0xFFE3F0FF);
  static const Color _cardColor = Colors.white;

  // Emoji Lookup Table
  static const Map<String, String> _emojiMap = {
    'cat': '🐱', 'bat': '🦇', 'hat': '🎩', 'mat': '🧘', 'rat': '🐀',
    'dog': '🐶', 'log': '🪵', 'frog': '🐸', 'fog': '🌫️',
    'sun': '☀️', 'run': '🏃', 'fun': '🎉', 'bun': '🍞',
    'lip': '👄', 'ship': '🚢', 'chip': '🍟', 'dip': '🥑',
    'hen': '🐔', 'pen': '🖊️', 'men': '👥', 'ten': '🔟',
    'cake': '🎂', 'snake': '🐍', 'lake': '🏞️', 'rake': '🧹',
    'boat': '⛵', 'goat': '🐐', 'coat': '🧥', 'float': '🛟',
    'king': '👑', 'ring': '💍', 'wing': '🪽', 'string': '🧶',
    'knight': '🛡️', 'light': '💡', 'kite': '🪁', 'night': '🌙',
    'clock': '⏰', 'rock': '🪨', 'sock': '🧦', 'lock': '🔒',
    'flower': '🌸', 'tower': '🗼', 'shower': '🚿', 'power': '⚡',
    'treasure': '🪙', 'measure': '📏', 'pleasure': '😊', 'leisure': '🏖️',
    'sound': '🔊', 'ground': '🌱', 'hound': '🐕', 'mound': '⛰️',
    'dreamer': '💭', 'steamer': '🚂', 'screamer': '📢', 'beamer': '🔦',
    'rocket': '🚀', 'pocket': '👖', 'locket': '📿', 'socket': '🔌',
  };

  // Rotating Jigsaw Theme Images
  static const List<String> _jigsawThemes = ['🌈', '🦁', '🚀', '🏰', '🦋', '🐬'];

  String _resolvedChildId = '';
  int _currentLevel = 1;
  int _unlockedLevel = 1;
  int _bestScore = 0;

  bool _isLoading = true;
  bool _isPlaying = false;
  bool _isFinished = false;
  bool _showPuzzleSuccess = false;

  int _currentRoundIndex = 0;
  int _firstTryCorrectCount = 0;
  int _score = 0;

  List<RhymeRound> _rounds = [];

  // Audio Playback
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlayingAudio = false;

  // Jigsaw Grid State
  String _currentThemeEmoji = '🌈';
  List<bool> _puzzleRevealed = List.filled(10, false);
  List<double> _tileRandomRotations = List.filled(10, 0.0);

  // Key tracking for position cloning
  final List<GlobalKey> _cellKeys = List.generate(10, (_) => GlobalKey());
  final Map<String, GlobalKey> _optionCardKeys = {};
  OverlayEntry? _flyingCloneOverlay;

  String? _sessionId;
  DateTime? _levelStartedAt;
  String? _activityUUID;
  final Stopwatch _roundStopwatch = Stopwatch();

  // Round Interaction States
  int _roundTryCount = 0;
  String? _shakingOptionId;
  String? _selectedOptionId;
  bool _isRoundLocked = false;

  late AnimationController _shakeCtrl;
  late Animation<double> _shakeAnim;
  late AnimationController _flightCtrl;
  late AnimationController _celebrationCtrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CompanionController>().updateScreenContext({
        'screen': 'rhyme_match_level_select',
        'description': 'Child is choosing a level in Rhyme Match, no round started yet.',
      });
    });

    _resolvedChildId = widget.childId;

    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    // ...rest unchanged
    _shakeAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -10.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -10.0, end: 10.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 10.0, end: -6.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -6.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeCtrl, curve: Curves.easeInOut));

    _flightCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );

    _celebrationCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _loadProgress();
  }

  @override
  void dispose() {
    _removeFlyingOverlay();
    _shakeCtrl.dispose();
    _flightCtrl.dispose();
    _celebrationCtrl.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  void _removeFlyingOverlay() {
    _flyingCloneOverlay?.remove();
    _flyingCloneOverlay = null;
  }

  String _getEmoji(String wordText) {
    return _emojiMap[wordText.toLowerCase().trim()] ?? '🔤';
  }

  Future<void> _loadProgress() async {
    setState(() => _isLoading = true);

    try {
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

      _activityUUID = await ActivityProgressService.getActivityId(_activityCode);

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
      debugPrint('RhymeMatch _loadProgress error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- Dynamic Round Generation ---

  Future<List<RhymeRound>> _buildRounds(int level) async {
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
          .select('id, word_id, skill_tag, content_key, words(id, word_text, audio_normal_url)')
          .eq('activity_id', _activityUUID!)
          .eq('level_number', level);

      if (actWordsResponse == null || (actWordsResponse as List).isEmpty) {
        return [];
      }

      List<RhymeWord> allWords = [];
      Map<String, List<RhymeWord>> familyMap = {};

      for (var item in (actWordsResponse as List)) {
        final wordData = item['words'];
        if (wordData == null) continue;

        final rhymeWord = RhymeWord(
          id: wordData['id'].toString(),
          wordText: wordData['word_text']?.toString() ?? '',
          contentKey: (item['content_key']?.toString().isNotEmpty == true)
              ? item['content_key'].toString()
              : 'rhyme_unknown',
          audioUrl: wordData['audio_normal_url']?.toString(),
        );

        allWords.add(rhymeWord);
        familyMap.putIfAbsent(rhymeWord.contentKey, () => []).add(rhymeWord);
      }

      List<RhymeWord> candidateTargets = allWords
          .where((w) => !excludedWordIds.contains(w.id))
          .toList();

      if (candidateTargets.length < _roundsPerSession) {
        candidateTargets = List.from(allWords);
      }
      candidateTargets.shuffle();

      List<RhymeRound> generatedRounds = [];
      final random = Random();

      for (var target in candidateTargets) {
        if (generatedRounds.length >= _roundsPerSession) break;
        final sameFamily = familyMap[target.contentKey]
            ?.where((w) => w.id != target.id)
            .toList() ??
            [];
        // A word with no rhyming partner can't make a fair round.
        if (sameFamily.isEmpty) continue;

        final RhymeWord correctOption =
        sameFamily[random.nextInt(sameFamily.length)];

        final otherFamilyWords = allWords
            .where((w) => w.contentKey != target.contentKey)
            .toList()
          ..shuffle();

        List<RhymeWord> distractors = [];
        Set<String> chosenDistractorFamilies = {};

        for (var distractor in otherFamilyWords) {
          if (!chosenDistractorFamilies.contains(distractor.contentKey)) {
            distractors.add(distractor);
            chosenDistractorFamilies.add(distractor.contentKey);
          }
          if (distractors.length == 2) break;
        }
        if (distractors.length < 2) continue;

        List<RhymeWord> roundOptions = [correctOption, ...distractors]..shuffle();

        generatedRounds.add(RhymeRound(
          target: target,
          correctRhyme: correctOption,
          options: roundOptions,
        ));
      }

      return generatedRounds;
    } catch (e) {
      debugPrint('RhymeMatch _buildRounds error: $e');
      return [];
    }
  }

  Future<void> _startSession(int level) async {
    _levelStartedAt = DateTime.now();
    setState(() => _isLoading = true);
    _currentLevel = level;
    _currentRoundIndex = 0;
    _firstTryCorrectCount = 0;
    _score = 0;
    _isFinished = false;
    _showPuzzleSuccess = false;

    final rand = Random();
    _currentThemeEmoji = _jigsawThemes[rand.nextInt(_jigsawThemes.length)];
    _puzzleRevealed = List.filled(10, false);
    _tileRandomRotations = List.generate(10, (_) => (rand.nextDouble() * 12.0 - 6.0) * (pi / 180.0));

    _rounds = await _buildRounds(level);

    if (_rounds.isEmpty) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No words available for this level in database.')),
        );
      }
      return;
    }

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
      'screen': 'rhyme_match',
      'level': _currentLevel,
      'target': round.target.wordText,
    });

    setState(() {
      _roundTryCount = 0;
      _selectedOptionId = null;
      _shakingOptionId = null;
      _isRoundLocked = false;
    });

    _playWordAudio();
  }

  Future<void> _playWordAudio() async {
    if (_isPlayingAudio || _rounds.isEmpty || _currentRoundIndex >= _rounds.length) return;
    final currentTarget = _rounds[_currentRoundIndex].target;
    if (currentTarget.audioUrl == null || currentTarget.audioUrl!.isEmpty) {
      debugPrint('RhymeMatch audio notice: Audio not yet batch-generated for "${currentTarget.wordText}".');
      return;
    }

    setState(() => _isPlayingAudio = true);
    try {
      await WordAudioService.applySpeed(_audioPlayer);
      await _audioPlayer.play(UrlSource(currentTarget.audioUrl!));
      await WordAudioService.applySpeed(_audioPlayer);
      _audioPlayer.onPlayerComplete.first.then((_) {
        if (mounted) setState(() => _isPlayingAudio = false);
      });
    } catch (e) {
      debugPrint('Error playing audio: $e');
      if (mounted) setState(() => _isPlayingAudio = false);
    }
  }

  void _onOptionTapped(RhymeWord tappedOption, RhymeRound round) async {
    if (_isRoundLocked) return;

    final isCorrect = tappedOption.id == round.correctRhyme.id;

    if (_roundTryCount == 0) {
      _roundStopwatch.stop();

      if (_sessionId != null) {
        try {
          await ActivityService.logAttempt(
            sessionId: _sessionId!,
            wordId: round.target.id,
            skillTag: SkillTags.paRhyme,
            targetText: round.target.wordText,
            selectedAnswer: tappedOption.wordText,
            wasCorrect: isCorrect,
            responseTimeMs: _roundStopwatch.elapsedMilliseconds,
            contentKey: round.target.contentKey,
          );
        } catch (e) {
          debugPrint('Attempt log error: $e');
        }
      }

      if (isCorrect) {
        _firstTryCorrectCount++;
        _score += 10;
        context.read<CompanionController>().reportCorrectAnswer();
        _triggerPiecePlacement(tappedOption);
      } else {
        _roundTryCount++;
        context.read<CompanionController>().reportWrongAnswer();
        _triggerShakeScaffold(tappedOption.id);
      }
    } else {
      if (isCorrect) {
        _score += 5;
        context.read<CompanionController>().reportCorrectAnswer();
        _triggerPiecePlacement(tappedOption);
      } else {
        context.read<CompanionController>().reportWrongAnswer();
        _triggerShakeScaffold(tappedOption.id);
      }
    }
  }

  void _triggerShakeScaffold(String tappedId) {
    setState(() => _shakingOptionId = tappedId);
    _shakeCtrl.forward(from: 0).then((_) {
      if (mounted) setState(() => _shakingOptionId = null);
    });
  }

  // --- Visual Clone Flying Overlay ---

  void _triggerPiecePlacement(RhymeWord tappedOption) {
    setState(() {
      _isRoundLocked = true;
      _selectedOptionId = tappedOption.id;
    });

    final cardKey = _optionCardKeys[tappedOption.id];
    final cellKey = _cellKeys[_currentRoundIndex];

    final RenderBox? cardBox = cardKey?.currentContext?.findRenderObject() as RenderBox?;
    final RenderBox? cellBox = cellKey?.currentContext?.findRenderObject() as RenderBox?;

    if (cardBox == null || cellBox == null) {
      _triggerRoundSuccess();
      return;
    }

    final startOffset = cardBox.localToGlobal(Offset.zero);
    final targetOffset = cellBox.localToGlobal(Offset.zero);
    final startSize = cardBox.size;
    final targetSize = cellBox.size;

    final overlayState = Overlay.of(context);
    _removeFlyingOverlay();

    _flyingCloneOverlay = OverlayEntry(
      builder: (context) {
        return AnimatedBuilder(
          animation: _flightCtrl,
          builder: (context, child) {
            final curvedVal = CurvedAnimation(
              parent: _flightCtrl,
              curve: Curves.easeInOutCubicEmphasized,
            ).value;

            final currentLeft = Tween<double>(begin: startOffset.dx, end: targetOffset.dx).transform(curvedVal);
            final currentTop = Tween<double>(begin: startOffset.dy, end: targetOffset.dy).transform(curvedVal);
            final currentWidth = Tween<double>(begin: startSize.width, end: targetSize.width).transform(curvedVal);
            final currentHeight = Tween<double>(begin: startSize.height, end: targetSize.height).transform(curvedVal);

            final opacity = Tween<double>(begin: 1.0, end: 0.0).transform(
              Interval(0.70, 1.0, curve: Curves.easeOut).transform(_flightCtrl.value),
            );

            return Positioned(
              left: currentLeft,
              top: currentTop,
              width: currentWidth,
              height: currentHeight,
              child: IgnorePointer(
                child: Opacity(
                  opacity: opacity,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(curvedVal > 0.6 ? 8 : 24),
                      border: Border.all(color: const Color(0xFF10B981), width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _getEmoji(tappedOption.wordText),
                      style: TextStyle(
                        fontSize: Tween<double>(begin: 48, end: 24).transform(curvedVal),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    overlayState.insert(_flyingCloneOverlay!);
    _flightCtrl.forward(from: 0).then((_) {
      _removeFlyingOverlay();
      _triggerRoundSuccess();
    });
  }

  void _triggerRoundSuccess() {
    setState(() {
      _puzzleRevealed[_currentRoundIndex] = true;
    });

    Future.delayed(const Duration(milliseconds: 900), _nextRound);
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
    final accuracy = _rounds.isEmpty
        ? 0.0
        : (_firstTryCorrectCount / _rounds.length) * 100.0;
    final passed = accuracy >= 70.0;

    if (_sessionId != null) {
      try {
        await supabase.from('activity_sessions').update({
          'completed_at': DateTime.now().toUtc().toIso8601String(),
          'correct_count': _firstTryCorrectCount,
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

    setState(() => _showPuzzleSuccess = true);
    _celebrationCtrl.forward(from: 0.0);

    Future.delayed(const Duration(milliseconds: 2400), () {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _isFinished = true;
        });
        _loadProgress();
      }
    });
  }

  // ============================================================================
  // UI BUILDERS
  // ============================================================================

  Future<void> _handleBack() async {
    // Puzzle success = session already saved as finished, so leave freely.
    if (!_isPlaying || _showPuzzleSuccess) {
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
      backgroundColor: _bgColor,
      appBar: AppBar(
        title: const Text(
          'Rhyme Match',
          style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2D3748)),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF2D3748)),
          onPressed: _handleBack,
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF6366F1)))
          : _isPlaying
          ? (_showPuzzleSuccess ? _buildPuzzleCompleteView() : _buildPlayScreen())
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
            'Listen & Match Rhymes! 🎵',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
          ),
          const SizedBox(height: 8),
          Text(
            'Best Score: $_bestScore pts',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: Color(0xFF4F46E5), fontWeight: FontWeight.w600),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    color: isUnlocked ? _cardColor : const Color(0xFFF1F5F9),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(18),
                      leading: CircleAvatar(
                        radius: 28,
                        backgroundColor: isUnlocked ? const Color(0xFFEEF2FF) : Colors.grey.shade300,
                        child: Icon(
                          isUnlocked ? Icons.music_note_rounded : Icons.lock,
                          color: isUnlocked ? const Color(0xFF6366F1) : Colors.grey,
                          size: 28,
                        ),
                      ),
                      title: Text(
                        'Rhyme Level $levelNum',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF1E293B)),
                      ),
                      subtitle: Text(
                        levelNum == 1
                            ? 'Ages 5-6 (Simple 3-Sound Rhymes)'
                            : levelNum == 2
                            ? 'Ages 7-8 (Blends & Vowel Patterns)'
                            : 'Ages 9-10 (Complex & Multi-sound Rhymes)',
                      ),
                      trailing: isUnlocked
                          ? const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFF6366F1))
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
        _buildTopBar(),
        const SizedBox(height: 8),
        _buildJigsawPuzzle(),
        const SizedBox(height: 18),
        _buildAudioTargetBanner(round),
        const Spacer(),
        _buildAnswerOptions(round),
        const Spacer(),
      ],
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              'Round ${_currentRoundIndex + 1}/${_rounds.length}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF334155)),
            ),
          ),
          Row(
            children: [
              const Icon(Icons.stars_rounded, color: Colors.amber, size: 24),
              const SizedBox(width: 4),
              Text('$_score', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1E293B))),
            ],
          ),
        ],
      ),
    );
  }

  // --- 2x5 Jigsaw Puzzle Slice System ---

  Widget _buildJigsawPuzzle() {
    const double totalW = 280.0;
    const double totalH = 112.0;
    const double cellW = totalW / 5.0;
    const double cellH = totalH / 2.0;

    return Center(
      child: Container(
        width: totalW + 12,
        height: totalH + 12,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            )
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: totalW,
            height: totalH,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                childAspectRatio: 1.0,
              ),
              itemCount: 10,
              itemBuilder: (context, index) {
                final int row = index ~/ 5;
                final int col = index % 5;
                final bool isRevealed = _puzzleRevealed[index];
                final double rotation = _tileRandomRotations[index];

                return Container(
                  key: _cellKeys[index],
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Underneath: Windowed slice into the large theme emoji
                      ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: totalW,
                          maxWidth: totalW,
                          minHeight: totalH,
                          maxHeight: totalH,
                          child: Transform.translate(
                            offset: Offset(-col * cellW, -row * cellH),
                            child: Container(
                              width: totalW,
                              height: totalH,
                              color: const Color(0xFFF8FAFC),
                              alignment: Alignment.center,
                              child: Text(
                                _currentThemeEmoji,
                                style: const TextStyle(fontSize: 78),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Top Layer: Scattered Unsolved Tile
                      IgnorePointer(
                        ignoring: true,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 400),
                          curve: Curves.easeOut,
                          opacity: isRevealed ? 0.0 : 1.0,
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 400),
                            curve: Curves.easeOutBack,
                            scale: isRevealed ? 1.15 : 1.0,
                            child: AnimatedRotation(
                              duration: const Duration(milliseconds: 400),
                              turns: isRevealed ? 0.0 : (rotation / (2 * pi)),
                              child: Container(
                                margin: const EdgeInsets.all(1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '🧩',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.black.withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAudioTargetBanner(RhymeRound round) {
    return GestureDetector(
      onTap: _playWordAudio,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFC7D2FE), width: 2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6366F1).withValues(alpha: 0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFF6366F1),
                shape: BoxShape.circle,
              ),
              child: _isPlayingAudio
                  ? const SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 3.5,
                ),
              )
                  : const Icon(Icons.volume_up_rounded, color: Colors.white, size: 36),
            ),
            const SizedBox(height: 12),
            Text(
              _isPlayingAudio ? 'Playing...' : 'Tap to Listen to the Word',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _isPlayingAudio ? const Color(0xFFF59E0B) : const Color(0xFF4338CA),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Which picture rhymes with what you hear?',
              style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnswerOptions(RhymeRound round) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: round.options.map((option) {
          final isShaking = _shakingOptionId == option.id;
          final isSelected = _selectedOptionId == option.id;
          final cardKey = _optionCardKeys.putIfAbsent(option.id, () => GlobalKey());

          return AnimatedBuilder(
            animation: _shakeAnim,
            builder: (context, child) {
              return Transform.translate(
                offset: Offset(isShaking ? _shakeAnim.value : 0, 0),
                child: child,
              );
            },
            child: GestureDetector(
              key: cardKey,
              onTap: () => _onOptionTapped(option, round),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 98,
                height: 118,
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFFD1FAE5) : _cardColor,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isSelected ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
                    width: isSelected ? 3 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isSelected
                          ? const Color(0x3310B981)
                          : Colors.black.withValues(alpha: 0.05),
                      blurRadius: isSelected ? 12 : 8,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  _getEmoji(option.wordText),
                  style: const TextStyle(fontSize: 48),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // --- Celebratory Flourish Victory Spin ---

  Widget _buildPuzzleCompleteView() {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(28),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, 6),
            )
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Puzzle Complete! ✨',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
            ),
            const SizedBox(height: 24),
            Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE2E8F0), width: 3),
              ),
              alignment: Alignment.center,
              child: AnimatedBuilder(
                animation: _celebrationCtrl,
                builder: (context, child) {
                  final t = CurvedAnimation(
                    parent: _celebrationCtrl,
                    curve: Curves.easeInOutCubic,
                  ).value;

                  // Dual circular orbit loop
                  final double angle = t * 4 * pi;
                  final double radius = 24.0 * sin(t * pi);
                  final double dx = radius * cos(angle);
                  final double dy = radius * sin(angle);

                  // Festive pulsing scale
                  final double scale = 1.0 + 0.28 * sin(t * pi);
                  final double rotation = sin(t * 2 * pi) * 0.25;

                  return Transform.translate(
                    offset: Offset(dx, dy),
                    child: Transform.rotate(
                      angle: rotation,
                      child: Transform.scale(
                        scale: scale,
                        child: Text(
                          _currentThemeEmoji,
                          style: const TextStyle(fontSize: 72),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultsScreen() {
    final accuracy = _rounds.isEmpty
        ? 0.0
        : (_firstTryCorrectCount / _rounds.length) * 100.0;
    final passed = accuracy >= 70.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            passed ? Icons.emoji_events_rounded : Icons.replay_rounded,
            size: 80,
            color: passed ? Colors.amber : const Color(0xFF6366F1),
          ),
          const SizedBox(height: 16),
          Text(
            passed ? 'Rhyme Master! 🎵✨' : 'Nice Effort!',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
          ),
          const SizedBox(height: 12),
          Text(
            'Score: $_score pts',
            style: const TextStyle(fontSize: 20, color: Color(0xFF4F46E5), fontWeight: FontWeight.bold),
          ),
          Text(
            'Accuracy: ${accuracy.toStringAsFixed(0)}%',
            style: TextStyle(fontSize: 16, color: Colors.black.withValues(alpha: 0.6)),
          ),
          const SizedBox(height: 36),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: () {
              setState(() => _isFinished = false);
              context.read<CompanionController>().updateScreenContext({
                'screen': 'rhyme_match_level_select',
                'description': 'Child just finished a round and is back choosing a level in Rhyme Match.',
              });
            },
            child: const Text('Back to Levels', style: TextStyle(fontSize: 18, color: Colors.white)),
          ),
          const SizedBox(height: 24),
          ActivityResultReport(
            key: ValueKey(_sessionId),
            sessionId: _sessionId,
            activityName: 'Rhyme Match',
            levelNumber: _currentLevel,
            accuracyPercent: accuracy.round(),
            correctCount: _firstTryCorrectCount,
            totalCount: _rounds.length,
            startedAt: _levelStartedAt,
          ),
        ],
      ),
    );
  }
}