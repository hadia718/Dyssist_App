import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../../services/activity_progress_service.dart';
import '../../../services/activity_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_theme.dart' show AppNav;
import '../../../services/activity_run_log.dart';
import '../../../widgets/activity_result_report.dart';

// ============================================================================
// DATA MODELS
// ============================================================================

class WordItem {
  final String id;
  final String label;
  final String emoji;
  final String category;

  const WordItem({
    required this.id,
    required this.label,
    required this.emoji,
    required this.category,
  });

  factory WordItem.fromMap(Map<String, dynamic> map, {String? defaultCategory}) {
    return WordItem(
      id: map['id']?.toString() ?? '',
      label: map['word_text']?.toString() ?? '',
      emoji: map['image_url']?.toString() ?? '🌱',
      category: map['category']?.toString() ?? defaultCategory ?? 'General',
    );
  }
}

class WordWebTarget {
  final String targetWord;
  final String targetEmoji;
  final String category;
  final List<WordItem> options;
  final List<String> correctIds;

  const WordWebTarget({
    required this.targetWord,
    required this.targetEmoji,
    required this.category,
    required this.options,
    required this.correctIds,
  });
}

enum RoundType { sort, web }

class GameRound {
  final RoundType type;
  final List<String> categories;
  final List<WordItem> itemsToSort;
  final WordWebTarget? webTarget;

  GameRound.sort({
    required this.categories,
    required this.itemsToSort,
  })  : type = RoundType.sort,
        webTarget = null;

  GameRound.web({
    required this.webTarget,
  })  : type = RoundType.web,
        categories = const [],
        itemsToSort = const [];
}

// ============================================================================
// MAIN GAME SCREEN
// ============================================================================

class WordVinesScreen extends StatefulWidget {
  final String childId;

  const WordVinesScreen({Key? key, required this.childId}) : super(key: key);

  @override
  State<WordVinesScreen> createState() => _WordVinesScreenState();
}

class _WordVinesScreenState extends State<WordVinesScreen> with TickerProviderStateMixin {
  static const String _activityCode = 'word_vines';
  static const int _totalRounds = 10;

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

  List<GameRound> _rounds = [];
  String? _sessionId;
  DateTime? _levelStartedAt;
  String? _activityUUID;
  final Stopwatch _roundStopwatch = Stopwatch();

  // Round State - Category Sort
  List<WordItem> _remainingItems = [];
  Map<String, List<WordItem>> _binContents = {};

  // Round State - Word Web
  final Set<String> _selectedOptionIds = {};

  // Visual/Animation Feedback States
  bool _showCorrectAnimation = false;
  String? _highlightedCorrectTarget;

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    setState(() => _isLoading = true);
    try {
      _activityUUID = await ActivityProgressService.getActivityId(_activityCode);

      final unlocked = await ActivityProgressService.getUnlockedLevel(
        childId: widget.childId,
        activityCode: _activityCode,
      );

      final best = await ActivityProgressService.getBestScore(
        childId: widget.childId,
        activityCode: _activityCode,
        levelNumber: _currentLevel,
      );

      setState(() {
        _unlockedLevel = unlocked;
        _bestScore = best;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading progress: $e');
      setState(() => _isLoading = false);
    }
  }

  // --- DYNAMIC DATABASE ROUND GENERATION ---

  Future<List<GameRound>> _fetchAndBuildRounds(int level) async {
    if (_activityUUID == null) return [];

    // 1. Find recent session attempts to exclude (No-repeat logic)
    List<String> excludedWordIds = [];
    try {
      final lastSession = await supabase
          .from('activity_sessions')
          .select('id')
          .eq('child_id', widget.childId)
          .eq('activity_id', _activityUUID!)
          .eq('level_number', level)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (lastSession != null && lastSession['id'] != null) {
        final previousAttempts = await supabase
            .from('activity_attempts')
            .select('word_id')
            .eq('session_id', lastSession['id'] as String);

        excludedWordIds = (previousAttempts as List)
            .map((a) => a['word_id']?.toString())
            .whereType<String>()
            .toList();
      }
    } catch (e) {
      debugPrint('Error finding recent attempts: $e');
    }

    // 2. Fetch words linked to this activity and level
    final response = await supabase
        .from('activity_words')
        .select('skill_tag, content_key, words!inner(id, word_text, image_url)')
        .eq('activity_id', _activityUUID!)
        .eq('level_number', level);

    List<WordItem> allLevelWords = [];
    for (var row in (response as List)) {
      final wordMap = row['words'] as Map<String, dynamic>;
      final contentKey = row['content_key']?.toString() ?? 'General';
      allLevelWords.add(WordItem.fromMap(wordMap, defaultCategory: contentKey));
    }

    // Filter out words from the most recent session if enough remain
    List<WordItem> eligibleWords = allLevelWords
        .where((w) => !excludedWordIds.contains(w.id))
        .toList();

    if (eligibleWords.length < 10) {
      eligibleWords = List.from(allLevelWords);
    }
    eligibleWords.shuffle();

    // Group items by category/content_key. skill_tag is reserved for learner skills.
    Map<String, List<WordItem>> itemsByCategory = {};
    for (var item in eligibleWords) {
      itemsByCategory.putIfAbsent(item.category, () => []).add(item);
    }

    final rand = Random();
    List<GameRound> generated = [];
    List<String> categories = itemsByCategory.keys.toList();

    if (categories.isEmpty) return [];

    for (int i = 0; i < _totalRounds; i++) {
      bool isSortRound = i % 2 == 0;

      if (isSortRound && categories.length >= 2) {
        categories.shuffle();
        List<String> selectedCats = categories.take(level == 1 ? 2 : 3).toList();
        List<WordItem> roundPool = [];

        for (var cat in selectedCats) {
          var pool = List<WordItem>.from(itemsByCategory[cat] ?? [])..shuffle();
          roundPool.addAll(pool.take(2));
        }
        roundPool.shuffle();

        generated.add(GameRound.sort(
          categories: selectedCats,
          itemsToSort: roundPool.take(4).toList(),
        ));
      } else {
        String mainCat = categories[rand.nextInt(categories.length)];
        var correctPool = List<WordItem>.from(itemsByCategory[mainCat] ?? [])..shuffle();

        if (correctPool.isEmpty) continue;
        var targetItem = correctPool.removeAt(0);

        List<WordItem> options = [targetItem];
        if (correctPool.isNotEmpty) {
          options.add(correctPool.removeAt(0));
        }

        // Add distractors from other categories
        for (var otherCat in categories) {
          if (otherCat != mainCat && options.length < 4) {
            var distractorPool = List<WordItem>.from(itemsByCategory[otherCat] ?? [])..shuffle();
            if (distractorPool.isNotEmpty) {
              options.add(distractorPool.first);
            }
          }
        }
        options.shuffle();

        final webTarget = WordWebTarget(
          targetWord: targetItem.label,
          targetEmoji: targetItem.emoji,
          category: mainCat,
          options: options,
          correctIds: options.where((o) => o.category == mainCat).map((o) => o.id).toList(),
        );

        generated.add(GameRound.web(webTarget: webTarget));
      }
    }
    return generated;
  }

  Future<void> _startSession(int level) async {
    _levelStartedAt = DateTime.now();
    setState(() => _isLoading = true);
    _currentLevel = level;
    _currentRoundIndex = 0;
    _correctCount = 0;
    _totalPossibleCount = 0;
    _score = 0;
    _isFinished = false;

    _rounds = await _fetchAndBuildRounds(level);

    if (_rounds.isEmpty) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No activity words available for this level.')),
      );
      return;
    }
    for (var round in _rounds) {
      if (round.type == RoundType.sort) {
        _totalPossibleCount += round.itemsToSort.length;
      } else {
        _totalPossibleCount += (round.webTarget?.correctIds.length ?? 2);
      }
    }

    try {
      if (_activityUUID != null) {
        final sessionResponse = await supabase
            .from('activity_sessions')
            .insert({
          'child_id': widget.childId,
          'activity_id': _activityUUID,
          'level_number': _currentLevel,
          'started_at': DateTime.now().toUtc().toIso8601String(),
          'total_rounds': _rounds.length,
        })
            .select('id')
            .maybeSingle();

        if (sessionResponse != null) {
          _sessionId = sessionResponse['id'] as String?;
          ActivityRunLog.start(_sessionId);
        }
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

    _showCorrectAnimation = false;
    _highlightedCorrectTarget = null;

    final round = _rounds[_currentRoundIndex];
    context.read<CompanionController>().updateScreenContext({
      'screen': 'word_vines',
      'level': _currentLevel,
      'roundType': round.type == RoundType.sort ? 'sort' : 'web',
    });

    if (round.type == RoundType.sort) {
      _remainingItems = List.from(round.itemsToSort);
      _binContents = {for (var cat in round.categories) cat: []};
    } else {
      _selectedOptionIds.clear();
    }
    setState(() {});
  }

  // --- INTERACTION HANDLERS ---

  void _onItemDropped(WordItem item, String targetCategory) async {
    _roundStopwatch.stop();
    bool isCorrect = item.category == targetCategory;

    if (_sessionId != null) {
      try {
        await ActivityService.logAttempt(
          sessionId: _sessionId!,
          wordId: item.id,
          skillTag: SkillTags.vocabCategorySort,
          targetText: item.category,
          selectedAnswer: targetCategory,
          wasCorrect: isCorrect,
          responseTimeMs: _roundStopwatch.elapsedMilliseconds,
          contentKey: item.category,
        );
      } catch (e) {
        debugPrint('Error logging attempt: $e');
      }
    }

    if (isCorrect) {
      context.read<CompanionController>().reportCorrectAnswer();
      setState(() {
        _remainingItems.removeWhere((i) => i.id == item.id);
        _binContents[targetCategory]!.add(item);
        _correctCount++;
        _score += 10;
        _showCorrectAnimation = true;
      });

      if (_remainingItems.isEmpty) {
        Future.delayed(const Duration(milliseconds: 900), _nextRound);
      }
    } else {
      context.read<CompanionController>().reportWrongAnswer();
      // Gentle reveal without stopping game progression
      setState(() {
        _highlightedCorrectTarget = item.category;
        _remainingItems.removeWhere((i) => i.id == item.id);
        _binContents[item.category]!.add(item);
      });

      Future.delayed(const Duration(milliseconds: 1400), () {
        if (!mounted) return;
        setState(() {
          _highlightedCorrectTarget = null;
        });
        if (_remainingItems.isEmpty) {
          _nextRound();
        }
      });
    }
  }

  void _onOptionTapped(WordItem item, WordWebTarget webTarget) async {
    if (_selectedOptionIds.contains(item.id)) return;

    _roundStopwatch.stop();
    bool isCorrect = webTarget.correctIds.contains(item.id);

    if (_sessionId != null) {
      try {
        await ActivityService.logAttempt(
          sessionId: _sessionId!,
          wordId: item.id,
          skillTag: SkillTags.vocabWordWeb,
          targetText: webTarget.targetWord,
          selectedAnswer: item.label,
          wasCorrect: isCorrect,
          responseTimeMs: _roundStopwatch.elapsedMilliseconds,
          contentKey: webTarget.category,
        );
      } catch (e) {
        debugPrint('Error logging attempt: $e');
      }
    }

    setState(() {
      _selectedOptionIds.add(item.id);
    });

    if (isCorrect) {
      context.read<CompanionController>().reportCorrectAnswer();
      setState(() {
        _correctCount++;
        _score += 10;
        _showCorrectAnimation = true;
      });

      if (_selectedOptionIds.intersection(webTarget.correctIds.toSet()).length ==
          webTarget.correctIds.length) {
        Future.delayed(const Duration(milliseconds: 1000), _nextRound);
      }
    } else {
      context.read<CompanionController>().reportWrongAnswer();
      // Reveal correct option gently and progress
      setState(() {
        _highlightedCorrectTarget = webTarget.category;
      });

      Future.delayed(const Duration(milliseconds: 1400), () {
        if (!mounted) return;
        setState(() {
          _highlightedCorrectTarget = null;
        });
        _nextRound();
      });
    }
  }

  void _nextRound() {
    if (_currentRoundIndex + 1 < _rounds.length) {
      setState(() {
        _currentRoundIndex++;
      });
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

    if (_activityUUID != null) {
      await ActivityService.finishSession(
        childId: widget.childId,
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
  // UI BUILD METHODS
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
      backgroundColor: const Color(0xFFF3F8F2),
      appBar: AppBar(
        title: const Text('Word Vines', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2E5A27))),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF2E5A27)),
          onPressed: _handleBack,
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.green))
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
            'Connect & Sort Words!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF254D20)),
          ),
          const SizedBox(height: 8),
          Text(
            'Best Score: $_bestScore pts',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: Colors.green),
          ),
          const SizedBox(height: 32),
          Expanded(
            child: ListView.builder(
              itemCount: 3,
              itemBuilder: (context, index) {
                int levelNum = index + 1;
                bool isUnlocked = levelNum <= _unlockedLevel;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Card(
                    elevation: isUnlocked ? 4 : 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    color: isUnlocked ? Colors.white : Colors.grey.shade200,
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: CircleAvatar(
                        radius: 28,
                        backgroundColor: isUnlocked ? Colors.green.shade100 : Colors.grey.shade300,
                        child: Icon(
                          isUnlocked ? Icons.park : Icons.lock,
                          color: isUnlocked ? Colors.green.shade800 : Colors.grey,
                          size: 28,
                        ),
                      ),
                      title: Text('Garden Level $levelNum', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                      subtitle: Text(
                        levelNum == 1 ? 'Ages 5-6 (2 Categories)' : levelNum == 2 ? 'Ages 7-8 (3 Categories)' : 'Ages 9-10 (4 Categories)',
                      ),
                      trailing: isUnlocked ? const Icon(Icons.arrow_forward_ios, color: Colors.green) : null,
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
                child: Text('Round ${_currentRoundIndex + 1}/${_rounds.length}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              Row(
                children: [
                  const Icon(Icons.stars, color: Colors.amber),
                  const SizedBox(width: 4),
                  Text('$_score', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
            ],
          ),
        ),
        LinearProgressIndicator(
          value: (_currentRoundIndex + 1) / _rounds.length,
          backgroundColor: Colors.green.shade100,
          color: Colors.green,
        ),
        const SizedBox(height: 12),
        if (_showCorrectAnimation)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(color: Colors.green.shade100, borderRadius: BorderRadius.circular(20)),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.stars_rounded, color: Colors.green, size: 20),
                SizedBox(width: 6),
                Text('Awesome job! 🌱✨', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        Expanded(
          child: round.type == RoundType.sort ? _buildSortRound(round) : _buildWebRound(round),
        ),
      ],
    );
  }

  Widget _buildSortRound(GameRound round) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: Text('Drag each item into its correct garden bed!',
              style: TextStyle(fontSize: 16, color: Colors.black.withOpacity(0.7))),
        ),
        Container(
          height: 110,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: _remainingItems.map((item) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Draggable<WordItem>(
                    data: item,
                    feedback: Material(
                      color: Colors.transparent,
                      child: _buildItemCard(item, isDragging: true),
                    ),
                    childWhenDragging: Opacity(opacity: 0.3, child: _buildItemCard(item)),
                    child: _buildItemCard(item),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            alignment: WrapAlignment.center,
            children: round.categories.map((cat) {
              bool isHighlighted = _highlightedCorrectTarget == cat;

              return DragTarget<WordItem>(
                onWillAcceptWithDetails: (details) => true,
                onAcceptWithDetails: (details) => _onItemDropped(details.data, cat),
                builder: (context, candidateData, rejectedData) {
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 140,
                    height: 150,
                    decoration: BoxDecoration(
                      color: isHighlighted ? Colors.green.shade200 : Colors.white,
                      border: Border.all(
                        color: isHighlighted ? Colors.green : Colors.green.shade300,
                        width: isHighlighted ? 3.0 : 1.5,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 4))
                      ],
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.green.shade100,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                          ),
                          child: Text(cat,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade900)),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Wrap(
                              spacing: 4,
                              children: (_binContents[cat] ?? [])
                                  .map((i) => Text(i.emoji, style: const TextStyle(fontSize: 20)))
                                  .toList(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            }).toList(),
          ),
        ),
        const Spacer(),
      ],
    );
  }

  Widget _buildWebRound(GameRound round) {
    final web = round.webTarget!;

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          Text('Tap all words that belong with:', style: TextStyle(fontSize: 16, color: Colors.black.withOpacity(0.7))),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.green.shade600,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [BoxShadow(color: Colors.green.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(web.targetEmoji, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 8),
                Text(web.targetWord,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Expanded(
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              alignment: WrapAlignment.center,
              children: web.options.map((option) {
                bool isSelected = _selectedOptionIds.contains(option.id);
                bool isCorrect = web.correctIds.contains(option.id);
                bool isHighlighted = _highlightedCorrectTarget == option.category;

                Color cardColor = Colors.white;
                if (isSelected) {
                  cardColor = isCorrect ? Colors.green.shade100 : Colors.blue.shade50;
                } else if (isHighlighted && isCorrect) {
                  cardColor = Colors.green.shade100;
                }

                return GestureDetector(
                  onTap: () => _onOptionTapped(option, web),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: cardColor,
                      border: Border.all(
                        color: isSelected
                            ? (isCorrect ? Colors.green : Colors.blue)
                            : (isHighlighted && isCorrect ? Colors.green : Colors.grey.shade300),
                        width: isSelected || (isHighlighted && isCorrect) ? 2.5 : 1.0,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6, offset: const Offset(0, 3))
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(option.emoji, style: const TextStyle(fontSize: 24)),
                        const SizedBox(width: 8),
                        Text(option.label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard(WordItem item, {bool isDragging = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.shade300, width: 1.5),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(isDragging ? 0.2 : 0.05), blurRadius: 6, offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(item.emoji, style: const TextStyle(fontSize: 28)),
          const SizedBox(height: 2),
          Text(item.label,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black.withOpacity(0.8))),
        ],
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
          Icon(passed ? Icons.emoji_events : Icons.refresh, size: 80, color: passed ? Colors.amber : Colors.orange),
          const SizedBox(height: 16),
          Text(
            passed ? 'Garden Complete!' : 'Keep Practicing!',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text('Score: $_score pts',
              style: const TextStyle(fontSize: 20, color: Colors.green, fontWeight: FontWeight.w600)),
          Text('Accuracy: ${accuracy.toStringAsFixed(0)}%',
              style: TextStyle(fontSize: 16, color: Colors.black.withOpacity(0.6))),
          const SizedBox(height: 36),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: () => setState(() => _isFinished = false),
            child: const Text('Back to Levels', style: TextStyle(fontSize: 18, color: Colors.white)),
          ),
          const SizedBox(height: 24),
          ActivityResultReport(
            key: ValueKey(_sessionId),
            sessionId: _sessionId,
            activityName: 'Word Vines',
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