// lib/screens/child/games/odd_one_out_screen.dart

import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../../services/activity_progress_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';

// ============================================================================
// DATA MODELS
// ============================================================================

class OddOneOutOption {
  final String wordId;
  final String wordText;
  final String emoji;
  final bool isTarget;
  final String? audioUrl;

  const OddOneOutOption({
    required this.wordId,
    required this.wordText,
    required this.emoji,
    required this.isTarget,
    this.audioUrl,
  });
}

class OddOneOutRound {
  final String slotWordId;
  final String slotWordText;
  final String slotEmoji;
  final String skillTag;
  final List<OddOneOutOption> options;
  final int sentenceIndex; // 0 or 1
  final int slotIndex; // 0 to 4

  const OddOneOutRound({
    required this.slotWordId,
    required this.slotWordText,
    required this.slotEmoji,
    required this.skillTag,
    required this.options,
    required this.sentenceIndex,
    required this.slotIndex,
  });
}

class SentenceTemplateData {
  final String fullText;
  final List<OddOneOutRound> rounds;

  const SentenceTemplateData({
    required this.fullText,
    required this.rounds,
  });
}

// ============================================================================
// MAIN GAME SCREEN
// ============================================================================

class OddOneOutScreen extends StatefulWidget {
  final String childId;

  const OddOneOutScreen({Key? key, required this.childId}) : super(key: key);

  @override
  State<OddOneOutScreen> createState() => _OddOneOutScreenState();
}

class _OddOneOutScreenState extends State<OddOneOutScreen>
    with TickerProviderStateMixin {
  static const String _activityCode = 'odd_one_out';
  static const int _roundsPerSession = 10;

  // Visual Palette
  static const Color _bgColor = Color(0xFFE3F0FF);
  static const Color _cardColor = Colors.white;

// Static Emoji Lookup Table
  static const Map<String, String> _emojiMap = {
    // Level 1: Sentence 01 & Distractors
    'cat': '🐱',
    'sun': '☀️',
    'sock': '🧦',
    'drinking': '🥤',
    'ball': '⚽',
    'bat': '🦇',
    'milk': '🥛',
    'pen': '🖊️',
    'pig': '🐷',
    'dog': '🐶',
    'tree': '🌳',
    'train': '🚂',
    'barking': '🗣️',
    'fish': '🐟',
    'fox': '🦊',

    // Level 1: Sentence 02 & Distractors
    'frog': '🐸',
    'jumping': '🦘',
    'moon': '🌙',
    'mat': '🧘',
    'ring': '💍',
    'rock': '🪨',
    'high': '⛰️',
    'cup': '☕',
    'cake': '🎂',
    'duck': '🦆',
    'star': '⭐',
    'spoon': '🥄',
    'swimming': '🏊',
    'lion': '🦁',
    'leaf': '🍃',

    // Level 2: Sentence 01 & Distractors
    'snake': '🐍',
    'bell': '🔔',
    'boat': '⛵',
    'sliding': '🛝',
    'drum': '🥁',
    'slowly': '🐢',
    'nest': '🪺',
    'nut': '🥜',
    'bird': '🐦',
    'cloud': '☁️',
    'car': '🚗',
    'singing': '🎤',
    'heart': '❤️',
    'hand': '✋',

    // Level 2: Sentence 02 & Distractors
    'monkey': '🐵',
    'pear': '🍐',
    'pot': '🍲',
    'eating': '🍽️',
    'wall': '🧱',
    'watch': '⌚',
    'bananas': '🍌',
    'gift': '🎁',
    'gate': '🚪',
    'tiger': '🐯',
    'ship': '🚢',
    'shoe': '👟',
    'sleeping': '😴',
    'key': '🔑',
    'kite': '🪁',

    // Level 3: Sentence 01 & Distractors
    'wizard': '🧙',
    'flag': '🚩',
    'feather': '🪶',
    'casting': '✨',
    'road': '🛣️',
    'rose': '🌹',
    'spells': '📜',
    'lock': '🔒',
    'lamp': '💡',
    'dragon': '🐉',
    'whale': '🐋',
    'window': '🪟',
    'flying': '🦅',
    'tent': '⛺',
    'table': '🪑',

    // Level 3: Sentence 02 & Distractors
    'knight': '🛡️',
    'gold': '🪙',
    'glove': '🧤',
    'guarding': '⚔️',
    'zip': '🤐',
    'zebra': '🦓',
    'treasure': '💎',
    'king': '👑',
    'princess': '👸',
    'box': '📦',
    'bone': '🦴',
    'painting': '🎨',
    'doll': '🪆',
  };

  String _resolvedChildId = '';
  int _currentLevel = 1;
  int _unlockedLevel = 1;
  int _bestScore = 0;

  bool _isLoading = true;
  bool _isPlaying = false;
  bool _isFinished = false;
  bool _showSentenceComplete = false;
  bool _showCelebration = false;

  int _currentRoundIndex = 0; // 0 to 9
  int _firstTryCorrectCount = 0;
  int _score = 0;

  List<SentenceTemplateData> _sentenceSets = [];
  List<OddOneOutRound> _allRounds = [];

  // Sentence Builder Slot State (Slots 0..4 for current sentence)
  List<OddOneOutOption?> _assembledSlots = List.filled(5, null);

  // Key tracking for flying clone overlay
  final List<GlobalKey> _slotKeys = List.generate(5, (_) => GlobalKey());
  final Map<String, GlobalKey> _optionCardKeys = {};
  OverlayEntry? _flyingCloneOverlay;

  String? _sessionId;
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
        'screen': 'odd_one_out_level_select',
        'description': 'Child is choosing a level in Odd One Out, no round started yet.',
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
      debugPrint('OddOneOut _loadProgress error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- Dynamic Round Generation ---

  Future<List<SentenceTemplateData>> _buildSentences(int level) async {
    if (_activityUUID == null) return [];

    try {
      final actWordsResponse = await supabase
          .from('activity_words')
          .select('id, word_id, skill_tag, words(id, word_text, content_type, audio_normal_url)')
          .eq('activity_id', _activityUUID!)
          .eq('level_number', level);

      if (actWordsResponse == null || (actWordsResponse as List).isEmpty) {
        return [];
      }

      Map<String, Map<String, dynamic>> tagToWordMap = {};
      Map<String, List<Map<String, dynamic>>> distractorsMap = {};
      Map<String, String> fullSentenceMap = {};

      for (var item in (actWordsResponse as List)) {
        final wordData = item['words'];
        if (wordData == null) continue;

        final String skillTag = item['skill_tag']?.toString() ?? '';
        final String wordText = wordData['word_text']?.toString() ?? '';
        final String wordId = wordData['id'].toString();
        final String? audioUrl = wordData['audio_normal_url']?.toString();

        if (skillTag.endsWith('_full')) {
          final sKey = skillTag.replaceAll('_full', '');
          fullSentenceMap[sKey] = wordText;
        } else if (skillTag.contains('_distractor')) {
          final baseSlotTag = skillTag.replaceAll('_distractor', '');
          distractorsMap.putIfAbsent(baseSlotTag, () => []).add({
            'id': wordId,
            'text': wordText,
            'audio': audioUrl,
          });
        } else {
          tagToWordMap[skillTag] = {
            'id': wordId,
            'text': wordText,
            'audio': audioUrl,
          };
        }
      }

      List<SentenceTemplateData> sentences = [];
      final sentencePrefixes = ['sentence_01', 'sentence_02'];

      for (int sIdx = 0; sIdx < sentencePrefixes.length; sIdx++) {
        final prefix = sentencePrefixes[sIdx];
        final fullSentence = fullSentenceMap[prefix] ?? 'Completed Sentence!';
        List<OddOneOutRound> roundsForSentence = [];

        for (int slot = 1; slot <= 5; slot++) {
          final slotTag = '${prefix}_slot_0$slot';
          final targetData = tagToWordMap[slotTag];

          if (targetData == null) continue;

          final targetOpt = OddOneOutOption(
            wordId: targetData['id'],
            wordText: targetData['text'],
            emoji: _getEmoji(targetData['text']),
            isTarget: true,
            audioUrl: targetData['audio'],
          );

          final dList = distractorsMap[slotTag] ?? [];
          List<OddOneOutOption> options = [targetOpt];

          for (var d in dList.take(2)) {
            options.add(OddOneOutOption(
              wordId: d['id'],
              wordText: d['text'],
              emoji: _getEmoji(d['text']),
              isTarget: false,
              audioUrl: d['audio'],
            ));
          }

          options.shuffle();

          roundsForSentence.add(OddOneOutRound(
            slotWordId: targetOpt.wordId,
            slotWordText: targetOpt.wordText,
            slotEmoji: targetOpt.emoji,
            skillTag: slotTag,
            options: options,
            sentenceIndex: sIdx,
            slotIndex: slot - 1,
          ));
        }

        if (roundsForSentence.length == 5) {
          sentences.add(SentenceTemplateData(
            fullText: fullSentence,
            rounds: roundsForSentence,
          ));
        }
      }

      return sentences;
    } catch (e) {
      debugPrint('OddOneOut _buildSentences error: $e');
      return [];
    }
  }

  Future<void> _startSession(int level) async {
    setState(() => _isLoading = true);
    _currentLevel = level;
    _currentRoundIndex = 0;
    _firstTryCorrectCount = 0;
    _score = 0;
    _isFinished = false;
    _showSentenceComplete = false;
    _showCelebration = false;
    _assembledSlots = List.filled(5, null);

    _sentenceSets = await _buildSentences(level);
    _allRounds = _sentenceSets.expand((s) => s.rounds).toList();

    if (_allRounds.length < _roundsPerSession) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load 10 complete rounds for this level.')),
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
          'started_at': DateTime.now().toIso8601String(),
          'total_rounds': _roundsPerSession,
        }).select('id').maybeSingle();

        _sessionId = res?['id'] as String?;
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

    final round = _allRounds[_currentRoundIndex];
    context.read<CompanionController>().updateScreenContext({
      'screen': 'odd_one_out',
      'level': _currentLevel,
      'target': round.slotWordText,
    });

    setState(() {
      _roundTryCount = 0;
      _selectedOptionId = null;
      _shakingOptionId = null;
      _isRoundLocked = false;
    });

    _playTargetAudios();
  }

  void _playTargetAudios() {
    if (_allRounds.isEmpty || _currentRoundIndex >= _allRounds.length) return;
    final currentRound = _allRounds[_currentRoundIndex];
    for (var opt in currentRound.options) {
      if (opt.audioUrl == null || opt.audioUrl!.isEmpty) {
        debugPrint('OddOneOut audio notice: Audio not yet batch-generated for "${opt.wordText}".');
      }
    }
  }

  void _onOptionTapped(OddOneOutOption tappedOption, OddOneOutRound round) async {
    if (_isRoundLocked) return;

    final isCorrect = tappedOption.isTarget;

    if (_roundTryCount == 0) {
      _roundStopwatch.stop();

      if (_sessionId != null) {
        try {
          await supabase.from('activity_attempts').insert({
            'session_id': _sessionId,
            'word_id': round.slotWordId,
            'skill_tag': round.skillTag.isNotEmpty ? round.skillTag : SkillTags.phonemeIsolation,
            'target_text': round.slotWordText,
            'selected_answer': tappedOption.wordText,
            'was_correct': isCorrect,
            'response_time_ms': _roundStopwatch.elapsedMilliseconds,
            'attempted_at': DateTime.now().toIso8601String(),
          });
        } catch (e) {
          debugPrint('Attempt log error: $e');
        }
      }

      if (isCorrect) {
        _firstTryCorrectCount++;
        _score += 10;
        context.read<CompanionController>().reportCorrectAnswer();
        _triggerSlotPlacement(tappedOption, round);
      } else {
        _roundTryCount++;
        context.read<CompanionController>().reportWrongAnswer();
        _triggerShakeScaffold(tappedOption.wordId);
      }
    } else {
      if (isCorrect) {
        _score += 5;
        context.read<CompanionController>().reportCorrectAnswer();
        _triggerSlotPlacement(tappedOption, round);
      } else {
        context.read<CompanionController>().reportWrongAnswer();
        _triggerShakeScaffold(tappedOption.wordId);
      }
    }
  }

  void _triggerShakeScaffold(String tappedId) {
    setState(() => _shakingOptionId = tappedId);
    _shakeCtrl.forward(from: 0).then((_) {
      if (mounted) setState(() => _shakingOptionId = null);
    });
  }

  // --- Flying Clone Animation (Card Cloned into Sentence Bar) ---

  void _triggerSlotPlacement(OddOneOutOption tappedOption, OddOneOutRound round) {
    setState(() {
      _isRoundLocked = true;
      _selectedOptionId = tappedOption.wordId;
    });

    final cardKey = _optionCardKeys[tappedOption.wordId];
    final slotKey = _slotKeys[round.slotIndex];

    final RenderBox? cardBox = cardKey?.currentContext?.findRenderObject() as RenderBox?;
    final RenderBox? slotBox = slotKey?.currentContext?.findRenderObject() as RenderBox?;

    if (cardBox == null || slotBox == null) {
      _triggerRoundSuccess(tappedOption, round);
      return;
    }

    final startOffset = cardBox.localToGlobal(Offset.zero);
    final targetOffset = slotBox.localToGlobal(Offset.zero);
    final startSize = cardBox.size;
    final targetSize = slotBox.size;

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
              Interval(0.75, 1.0, curve: Curves.easeOut).transform(_flightCtrl.value),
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
                      borderRadius: BorderRadius.circular(curvedVal > 0.6 ? 12 : 24),
                      border: Border.all(color: const Color(0xFF10B981), width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      tappedOption.emoji,
                      style: TextStyle(
                        fontSize: Tween<double>(begin: 48, end: 22).transform(curvedVal),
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
      _triggerRoundSuccess(tappedOption, round);
    });
  }

  void _triggerRoundSuccess(OddOneOutOption tappedOption, OddOneOutRound round) {
    setState(() {
      _assembledSlots[round.slotIndex] = tappedOption;
    });

    // Check if Sentence 1 (round 5) or Sentence 2 (round 10) completed
    if (round.slotIndex == 4) {
      setState(() => _showSentenceComplete = true);

      Future.delayed(const Duration(milliseconds: 2200), () {
        if (!mounted) return;
        setState(() => _showSentenceComplete = false);

        if (_currentRoundIndex + 1 < _allRounds.length) {
          // Reset slot bar for Sentence 2
          setState(() {
            _assembledSlots = List.filled(5, null);
            _currentRoundIndex++;
          });
          _setupRound();
        } else {
          _finishGame();
        }
      });
    } else {
      Future.delayed(const Duration(milliseconds: 800), _nextRound);
    }
  }

  void _nextRound() {
    if (_currentRoundIndex + 1 < _allRounds.length) {
      setState(() => _currentRoundIndex++);
      _setupRound();
    } else {
      _finishGame();
    }
  }

  Future<void> _finishGame() async {
    final accuracy = (_firstTryCorrectCount / _roundsPerSession) * 100.0;
    final passed = accuracy >= 70.0;

    if (_sessionId != null) {
      try {
        await supabase.from('activity_sessions').update({
          'completed_at': DateTime.now().toIso8601String(),
          'correct_count': _firstTryCorrectCount,
          'score': _score,
          'accuracy_percent': accuracy,
          'passed': passed,
        }).eq('id', _sessionId!);
      } catch (e) {
        debugPrint('Error completing session: $e');
      }
    }

    if (passed && _resolvedChildId.isNotEmpty) {
      await ActivityProgressService.unlockLevel(
        childId: _resolvedChildId,
        activityCode: _activityCode,
        level: _currentLevel + 1,
      );
    }

    setState(() => _showCelebration = true);
    _celebrationCtrl.forward(from: 0.0);

    Future.delayed(const Duration(milliseconds: 2200), () {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        title: const Text(
          'Odd One Out',
          style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2D3748)),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF2D3748)),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF6366F1)))
          : _isPlaying
          ? (_showCelebration
          ? _buildCelebrationView()
          : (_showSentenceComplete ? _buildSentenceRevealBanner() : _buildPlayScreen()))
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
            'Find the Odd Sound & Build! 🧩',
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
                          isUnlocked ? Icons.extension_rounded : Icons.lock,
                          color: isUnlocked ? const Color(0xFF6366F1) : Colors.grey,
                          size: 28,
                        ),
                      ),
                      title: Text(
                        'Sound Level $levelNum',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF1E293B)),
                      ),
                      subtitle: Text(
                        levelNum == 1
                            ? 'Ages 5-6 (Simple 5-Slot Sentences)'
                            : levelNum == 2
                            ? 'Ages 7-8 (Blends & Actions)'
                            : 'Ages 9-10 (Complex Story Sentences)',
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
    if (_allRounds.isEmpty || _currentRoundIndex >= _allRounds.length) {
      return const SizedBox.shrink();
    }
    final round = _allRounds[_currentRoundIndex];

    return Column(
      children: [
        _buildTopBar(round),
        const SizedBox(height: 8),
        _buildSentenceBuilderBar(),
        const SizedBox(height: 16),
        _buildInstructionCard(),
        const Spacer(),
        _buildAnswerOptions(round),
        const Spacer(),
      ],
    );
  }

  Widget _buildTopBar(OddOneOutRound round) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Sentence ${round.sentenceIndex + 1}/2 • Slot ${round.slotIndex + 1}/5',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF334155)),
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

  // --- Sentence Builder Bar ---

  Widget _buildSentenceBuilderBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(5, (index) {
          final slotFilled = _assembledSlots[index];

          return Container(
            key: _slotKeys[index],
            width: 58,
            height: 64,
            decoration: BoxDecoration(
              color: slotFilled != null ? const Color(0xFFD1FAE5) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: slotFilled != null ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
                width: slotFilled != null ? 2 : 1,
              ),
            ),
            alignment: Alignment.center,
            child: slotFilled != null
                ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(slotFilled.emoji, style: const TextStyle(fontSize: 22)),
                const SizedBox(height: 2),
                Text(
                  slotFilled.wordText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                ),
              ],
            )
                : Text(
              '${index + 1}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildInstructionCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFC7D2FE), width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              color: Color(0xFFEEF2FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.hearing_rounded, color: Color(0xFF6366F1), size: 24),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tap the Odd One Out!',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF312E81)),
                ),
                Text(
                  'Two share a starting sound. One is different!',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnswerOptions(OddOneOutRound round) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: round.options.map((option) {
          final isShaking = _shakingOptionId == option.wordId;
          final isSelected = _selectedOptionId == option.wordId;
          final cardKey = _optionCardKeys.putIfAbsent(option.wordId, () => GlobalKey());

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
                height: 120,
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
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  option.emoji,
                  style: const TextStyle(fontSize: 48),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSentenceRevealBanner() {
    final currentSentenceIdx = _currentRoundIndex < 5 ? 0 : 1;
    final sentenceData = _sentenceSets[currentSentenceIdx];

    return Center(
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '🎉 Sentence Complete! 🎉',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
            ),
            const SizedBox(height: 16),
            Text(
              '"${sentenceData.fullText}"',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFF4F46E5), height: 1.4),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: _assembledSlots
                  .whereType<OddOneOutOption>()
                  .map((opt) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(opt.emoji, style: const TextStyle(fontSize: 28)),
              ))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCelebrationView() {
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
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'All Sentences Built! ✨',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
            ),
            const SizedBox(height: 24),
            AnimatedBuilder(
              animation: _celebrationCtrl,
              builder: (context, child) {
                final t = CurvedAnimation(
                  parent: _celebrationCtrl,
                  curve: Curves.easeInOutCubic,
                ).value;

                final double angle = t * 4 * pi;
                final double radius = 24.0 * sin(t * pi);
                final double dx = radius * cos(angle);
                final double dy = radius * sin(angle);
                final double scale = 1.0 + 0.25 * sin(t * pi);

                return Transform.translate(
                  offset: Offset(dx, dy),
                  child: Transform.scale(
                    scale: scale,
                    child: const Text('🌟', style: TextStyle(fontSize: 72)),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultsScreen() {
    final accuracy = (_firstTryCorrectCount / _roundsPerSession) * 100.0;
    final passed = accuracy >= 70.0;

    return Padding(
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
            passed ? 'Sentence Master! 🧩✨' : 'Nice Effort!',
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
                'screen': 'odd_one_out_level_select',
                'description': 'Child just finished a round and is back choosing a level in Odd One Out.',
              });
            },
            child: const Text('Back to Levels', style: TextStyle(fontSize: 18, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}