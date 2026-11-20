// lib/screens/child/games/odd_one_out_screen.dart

import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../../services/activity_progress_service.dart';
import '../../../services/activity_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import '../../../services/word_audio_service.dart';
import '../../../theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../services/activity_run_log.dart';
import '../../../widgets/activity_result_report.dart';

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

  // Words that are hard to show as a picture (verbs, adverbs, etc.).
  // They can still be sentence targets, but are never used as distractors.
  static const Set<String> _notPicturable = {
    'drinking', 'barking', 'jumping', 'swimming', 'sliding', 'slowly',
    'eating', 'sleeping', 'singing', 'flying', 'casting', 'guarding',
    'painting', 'high', 'spells',
  };

  // Sounds that are easy to mix up for young children. A distractor pair is
  // never taken from a sound listed as similar to the target's sound.
  static const Map<String, Set<String>> _similarSounds = {
    'b': {'p'}, 'p': {'b'},
    'd': {'t'}, 't': {'d', 'th'},
    'g': {'k'}, 'k': {'g'},
    's': {'z', 'sh'}, 'z': {'s'},
    'f': {'th'}, 'th': {'f', 't'},
    'sh': {'s', 'ch'}, 'ch': {'sh'},
    'm': {'n'}, 'n': {'m'},
  };

  /// Starting SOUND of a word (not just its first letter):
  /// sh/ch/th digraphs, silent k/w (knight, wrist), wh → w, hard/soft c.
  static String _startSound(String word) {
    final w = word.toLowerCase().trim();
    if (w.isEmpty) return '';
    if (w.startsWith('sh')) return 'sh';
    if (w.startsWith('ch')) return 'ch';
    if (w.startsWith('th')) return 'th';
    if (w.startsWith('wh')) return 'w';
    if (w.startsWith('ph')) return 'f';
    if (w.startsWith('kn')) return 'n';
    if (w.startsWith('wr')) return 'r';
    if (w.startsWith('q')) return 'k';
    if (w.startsWith('x')) return 'z';
    if (w.startsWith('c')) {
      final next = w.length > 1 ? w[1] : '';
      return (next == 'e' || next == 'i' || next == 'y') ? 's' : 'k';
    }
    return w[0];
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
          .select('id, word_id, words(id, word_text, content_type, audio_normal_url)')
          .eq('activity_id', _activityUUID!)
          .eq('level_number', level);

      if ((actWordsResponse as List).isEmpty) return [];

      final rows = <Map<String, dynamic>>[];
      for (final raw in actWordsResponse) {
        final item = Map<String, dynamic>.from(raw as Map);
        final wordData = item['words'];
        if (wordData == null) continue;
        rows.add({
          'id': wordData['id'].toString(),
          'text': wordData['word_text']?.toString().trim() ?? '',
          'audio': wordData['audio_normal_url']?.toString(),
        });
      }

      // Sentence rows are stored in the same activity pool as the single-word
      // options. We can derive the five targets directly from each sentence,
      // so fragile sentence/slot tags are no longer required in skill_tag.
      final sentenceRows = rows
          .where((r) => (r['text'] as String).split(RegExp(r'\s+')).length > 5)
          .toList();
      final wordRows = rows
          .where((r) => (r['text'] as String).split(RegExp(r'\s+')).length == 1)
          .toList();

      if (sentenceRows.length < 2) return [];

      String normalizeToken(String value) => value
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z]'), '');

      final lookup = <String, Map<String, dynamic>>{};
      for (final row in wordRows) {
        lookup[normalizeToken(row['text'] as String)] = row;
      }

      final targetsBySentence = <List<Map<String, dynamic>>>[];
      final targetIds = <String>{};

      for (final sentenceRow in sentenceRows.take(2)) {
        final tokens = (sentenceRow['text'] as String)
            .split(RegExp(r'\s+'))
            .map(normalizeToken)
            .where((t) => t.isNotEmpty)
            .toList();

        final targets = <Map<String, dynamic>>[];
        final seen = <String>{};
        for (final token in tokens) {
          final match = lookup[token];
          if (match == null) continue;
          final id = match['id'] as String;
          if (seen.add(id)) {
            targets.add(match);
            targetIds.add(id);
          }
        }

        if (targets.length != 5) {
          debugPrint(
            'OddOneOut data warning: expected 5 target words for '
                '"${sentenceRow['text']}", found ${targets.length}.',
          );
          return [];
        }
        targetsBySentence.add(targets);
      }

      // Distractors: only easy-to-picture words (no verbs/adverbs), no
      // duplicates, and never one of the sentence's own target words.
      final distractorPool = <Map<String, dynamic>>[];
      final seenPoolKeys = <String>{};
      for (final row in wordRows) {
        final key = normalizeToken(row['text'] as String);
        if (targetIds.contains(row['id'])) continue;
        if (_notPicturable.contains(key)) continue;
        if (!_emojiMap.containsKey(key)) continue;
        if (!seenPoolKeys.add(key)) continue;
        distractorPool.add(row);
      }

      // Group by starting sound so two distractors can share one.
      final soundGroups = <String, List<Map<String, dynamic>>>{};
      for (final row in distractorPool) {
        soundGroups
            .putIfAbsent(_startSound(row['text'] as String), () => [])
            .add(row);
      }

      final soundUse = <String, int>{};
      final wordUse = <String, int>{};

      /// Returns two words that start with the SAME sound, and that sound is
      /// clearly different from the target's (no b/p, d/t, g/k, s/z, m/n ...
      /// look-alike sounds), so the odd one is easy to hear.
      List<Map<String, dynamic>> nextDistractorPair(String targetText) {
        final targetSound = _startSound(targetText);
        final tooSimilar = {targetSound, ...?_similarSounds[targetSound]};

        List<MapEntry<String, List<Map<String, dynamic>>>> candidates(
            bool strict) {
          return soundGroups.entries
              .where((e) =>
          e.value.length >= 2 &&
              e.key != targetSound &&
              (!strict || !tooSimilar.contains(e.key)))
              .toList();
        }

        var options = candidates(true);
        if (options.isEmpty) options = candidates(false);
        if (options.isEmpty) return [];

        // Spread variety: least-used sounds first, random among ties.
        options.shuffle();
        options.sort((a, b) =>
            (soundUse[a.key] ?? 0).compareTo(soundUse[b.key] ?? 0));
        final chosen = options.first;
        soundUse[chosen.key] = (soundUse[chosen.key] ?? 0) + 1;

        final words = List<Map<String, dynamic>>.from(chosen.value)..shuffle();
        words.sort((a, b) => (wordUse[a['id']] ?? 0)
            .compareTo(wordUse[b['id']] ?? 0));
        final pair = words.take(2).toList();
        for (final w in pair) {
          wordUse[w['id'] as String] = (wordUse[w['id']] ?? 0) + 1;
        }
        return pair;
      }

      final sentences = <SentenceTemplateData>[];
      for (var sIdx = 0; sIdx < targetsBySentence.length; sIdx++) {
        final rounds = <OddOneOutRound>[];
        final targets = targetsBySentence[sIdx];

        for (var slot = 0; slot < targets.length; slot++) {
          final target = targets[slot];
          final targetId = target['id'] as String;
          final targetText = target['text'] as String;

          final pair = nextDistractorPair(targetText);
          if (pair.length < 2) {
            debugPrint(
              'OddOneOut data warning: no same-sound distractor pair '
                  'available for "$targetText" at level $level.',
            );
            return [];
          }
          final d1 = pair[0];
          final d2 = pair[1];

          final options = <OddOneOutOption>[
            OddOneOutOption(
              wordId: targetId,
              wordText: targetText,
              emoji: _getEmoji(targetText),
              isTarget: true,
              audioUrl: target['audio'] as String?,
            ),
            OddOneOutOption(
              wordId: d1['id'] as String,
              wordText: d1['text'] as String,
              emoji: _getEmoji(d1['text'] as String),
              isTarget: false,
              audioUrl: d1['audio'] as String?,
            ),
            OddOneOutOption(
              wordId: d2['id'] as String,
              wordText: d2['text'] as String,
              emoji: _getEmoji(d2['text'] as String),
              isTarget: false,
              audioUrl: d2['audio'] as String?,
            ),
          ]..shuffle();

          rounds.add(OddOneOutRound(
            slotWordId: targetId,
            slotWordText: targetText,
            slotEmoji: _getEmoji(targetText),
            skillTag: SkillTags.comprehensionOddOneOut,
            options: options,
            sentenceIndex: sIdx,
            slotIndex: slot,
          ));
        }

        sentences.add(SentenceTemplateData(
          fullText: sentenceRows[sIdx]['text'] as String,
          rounds: rounds,
        ));
      }

      return sentences;
    } catch (e) {
      debugPrint('OddOneOut _buildSentences error: $e');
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
          'started_at': DateTime.now().toUtc().toIso8601String(),
          'total_rounds': _roundsPerSession,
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

  int _audioToken = 0;

  /// Says the three words left to right so the child can listen for the
  /// starting sounds. Stops early if the round changes or the screen closes.
  Future<void> _playTargetAudios() async {
    if (_allRounds.isEmpty || _currentRoundIndex >= _allRounds.length) return;
    final token = ++_audioToken;
    final currentRound = _allRounds[_currentRoundIndex];
    for (final opt in currentRound.options) {
      if (!mounted || token != _audioToken) return;
      if (opt.audioUrl == null || opt.audioUrl!.isEmpty) {
        debugPrint('OddOneOut audio notice: Audio not yet batch-generated for "${opt.wordText}".');
        continue;
      }
      await WordAudioService.playAndWait(opt.audioUrl);
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }

  void _onOptionTapped(OddOneOutOption tappedOption, OddOneOutRound round) async {
    if (_isRoundLocked) return;

    final isCorrect = tappedOption.isTarget;

    if (_roundTryCount == 0) {
      _roundStopwatch.stop();

      if (_sessionId != null) {
        try {
          await ActivityService.logAttempt(
            sessionId: _sessionId!,
            wordId: round.slotWordId,
            skillTag: SkillTags.comprehensionOddOneOut,
            targetText: round.slotWordText,
            selectedAnswer: tappedOption.wordText,
            wasCorrect: isCorrect,
            responseTimeMs: _roundStopwatch.elapsedMilliseconds,
          );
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

  Future<void> _handleBack() async {
    // Celebration = session already saved as finished, so leave freely.
    if (!_isPlaying || _showCelebration) {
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
          'Odd One Out',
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
          Flexible(
            child: Text(
              'Sentence ${round.sentenceIndex + 1}/2 • Slot ${round.slotIndex + 1}/5',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF334155)),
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

          // Flexible lets the five slots narrow on small phones.
          return Flexible(
            child: Container(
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
          GestureDetector(
            onTap: _playTargetAudios, // tap to hear the three words again
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: Color(0xFFEEF2FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.volume_up_rounded, color: Color(0xFF6366F1), size: 24),
            ),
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
                // Picture only: the word is NOT written, so the child has to
                // listen for the starting sound (tap the speaker to hear it).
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
          const SizedBox(height: 24),
          ActivityResultReport(
            key: ValueKey(_sessionId),
            sessionId: _sessionId,
            activityName: 'Odd One Out',
            levelNumber: _currentLevel,
            accuracyPercent: accuracy.round(),
            correctCount: _firstTryCorrectCount,
            totalCount: _roundsPerSession,
            startedAt: _levelStartedAt,
          ),
        ],
      ),
    );
  }
}