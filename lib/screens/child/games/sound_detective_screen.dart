// lib/screens/child/games/sound_detective_screen.dart
//
// "Sound Detective" — Phonological Awareness & Phonemic Manipulation,
// Activity 2. Implements the v3 design doc end to end:
//   Level 1: counting (items 1-5) + sound isolation (items 6-10)
//   Level 2: scanning (items 1-4) + deletion, final/blend-initial mixed
//            (items 5-10)
//   Level 3: structural scan (1-2) + bridge deletion (3-4) + internal
//            deletion (5-7, with fading pulse scaffold) + substitution
//            (8-10)
// Scoring gates on EVERY category independently clearing its own
// threshold (Section 4) — not overall accuracy. Scaffolding is a
// single gentle retry with an audio hint, never a punishment (Section
// 3). No-repeat-last-session word selection lives in
// SoundDetectiveStorageService.
//
// Self-contained, same shape as SoundSmashScreen: only needs childId;
// handles its own level select, gameplay, and results internally.

import '../../../services/word_audio_service.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:provider/provider.dart';

import '../../../providers/companion_controller.dart';
import '../../../services/activity_progress_service.dart';
import '../../../services/activity_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/sound_detective_storage_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/sound_detective_evidence_board.dart';
import '../../../widgets/sound_detective_tools_widget.dart';
import '../../../widgets/sound_detective_background.dart';
import '../../../widgets/activity_result_report.dart';

// ═══════════════════════════════════════════════════════════════════
// SCORING CONFIG — straight from design doc Section 4
// ═══════════════════════════════════════════════════════════════════

class _CategoryRule {
  final int items;
  final double threshold;
  const _CategoryRule(this.items, this.threshold);
}

const Map<int, Map<String, _CategoryRule>> _kCategoryRules = {
  1: {
    'counting': _CategoryRule(5, 0.8),
    'isolation': _CategoryRule(5, 0.8),
  },
  2: {
    'scanning': _CategoryRule(4, 0.75),
    'deletion': _CategoryRule(6, 0.83),
  },
  3: {
    'scan': _CategoryRule(2, 1.0),
    'deletion': _CategoryRule(5, 0.8),
    'substitution': _CategoryRule(3, 2 / 3),
  },
};

/// Fine-grained skill_tag (stored per attempt, for diagnostics) ->
/// coarse scoring bucket (what the pass-threshold table groups by).
/// Both Level 2's final/blend-initial AND Level 3's bridge/internal
/// deletion sub-types pool into a single "deletion" category, per the
/// design doc's explicit merge decision.
String _scoringCategoryFor(String skillTag) {
  switch (skillTag) {
    case 'counting':
      return 'counting';
    case 'isolation':
      return 'isolation';
    case 'scanning':
      return 'scanning';
    case 'final_deletion':
    case 'blend_initial_deletion':
    case 'bridge_deletion_initial':
    case 'bridge_deletion_final':
    case 'internal_deletion':
      return 'deletion';
    case 'scan':
      return 'scan';
    case 'substitution':
      return 'substitution';
    default:
      return skillTag;
  }
}

const List<String> _kDecoyConsonants = [
  'b', 'd', 'f', 'g', 'h', 'j', 'k', 'l', 'm', 'n', 'p', 'r', 's', 't', 'v', 'w'
];

// ═══════════════════════════════════════════════════════════════════
// ITEM PLAN
// ═══════════════════════════════════════════════════════════════════

class _SdItem {
  final SdWord word;
  final String skillTag;
  final int? deletionTarget; // also doubles as the substitution position
  final bool showPulseScaffold;
  final String? subCorrectGrapheme;
  final List<String> subCandidates;
  final String? subResultAudioUrl;

  _SdItem({
    required this.word,
    required this.skillTag,
    this.deletionTarget,
    this.showPulseScaffold = false,
    this.subCorrectGrapheme,
    this.subCandidates = const [],
    this.subResultAudioUrl,
  });

  String get category => _scoringCategoryFor(skillTag);
}

class _Tally {
  final int total;
  final int correct;
  const _Tally(this.total, this.correct);
}

class _SubBuild {
  final String correctGrapheme;
  final List<String> candidates;
  final String? resultAudioUrl;
  const _SubBuild({required this.correctGrapheme, required this.candidates, this.resultAudioUrl});
}

// ═══════════════════════════════════════════════════════════════════
// SCREEN
// ═══════════════════════════════════════════════════════════════════

class SoundDetectiveScreen extends StatefulWidget {
  final String childId;
  const SoundDetectiveScreen({super.key, required this.childId});

  @override
  State<SoundDetectiveScreen> createState() => _SoundDetectiveScreenState();
}

class _SoundDetectiveScreenState extends State<SoundDetectiveScreen> {
  static const Color _ink = Color(0xFF223047);
  static const Color _cyan = Color(0xFF5DD8E8);

  final Random _rand = Random();
  final AudioPlayer _player = AudioPlayer();

  // screen: 0 = level select, 1 = play, 2 = results
  int _screen = 0;
  bool _loadingProgress = true;
  String? _activityId;
  int _unlockedLevel = 1;

  int _activeLevel = 1;
  bool _loadingItems = false;
  List<_SdItem> _items = [];
  int _itemIndex = 0;
  int _correctCount = 0;
  String? _sessionId;
  DateTime? _levelStartedAt;
  final Map<String, _Tally> _tallies = {};

  bool _isPlaying = false;

  // Per-item working state
  int _attemptNumber = 0; // 0 = first try, 1 = retry (hint already given)
  bool _hintUsedThisItem = false;
  final Stopwatch _itemStopwatch = Stopwatch();

  int _countedSoFar = 0;
  int? _selectedPosition;
  bool _extracted = false;
  int? _shakePosition;
  String? _filledGrapheme;
  String? _shakeCandidate;
  bool _resolving = false; // guards against double-tap races during the
  // async answer/hint flow — set for the whole _resolveAnswer call, not
  // just the final logging step, so a second tap mid-hint can't stack
  // a second attempt on top of the first.

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════════
  // PROGRESS
  // ═══════════════════════════════════════════════════════════════

  Future<void> _loadProgress() async {
    final activityId = await SoundDetectiveStorageService.getActivityId();
    final unlocked = await ActivityProgressService.getUnlockedLevel(
      childId: widget.childId,
      activityCode: SoundDetectiveStorageService.activityCode,
    );
    if (!mounted) return;
    setState(() {
      _activityId = activityId;
      _unlockedLevel = unlocked;
      _loadingProgress = false;
    });
    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_detective_level_select',
      'description': 'Child is choosing a level, no round started yet.',
    });
  }

  // ═══════════════════════════════════════════════════════════════
  // LEVEL LIFECYCLE
  // ═══════════════════════════════════════════════════════════════
  void _backToLevelSelect() {
    setState(() => _screen = 0);
    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_detective_level_select',
      'description': 'Child is choosing a level, no round started yet.',
    });
  }

  Future<void> _startLevel(int level) async {
    _levelStartedAt = DateTime.now();
    setState(() {
      _activeLevel = level;
      _loadingItems = true;
      _screen = 1;
    });

    final activityId = _activityId ?? await SoundDetectiveStorageService.getActivityId();
    if (activityId == null) {
      if (!mounted) return;
      setState(() {
        _loadingItems = false;
        _items = [];
      });
      return;
    }

    final words = await SoundDetectiveStorageService.fetchLevelWords(
      childId: widget.childId,
      activityId: activityId,
      levelNumber: level,
    );

    if (!mounted) return;

    if (words.length < 10) {
      setState(() {
        _loadingItems = false;
        _items = [];
      });
      return;
    }

    final items = _buildItemPlan(level, words);

    final sessionId = await SoundDetectiveStorageService.startSession(
      childId: widget.childId,
      activityId: activityId,
      levelNumber: level,
      totalRounds: items.length,
    );

    if (!mounted) return;

    _tallies.clear();
    for (final entry in (_kCategoryRules[level] ?? {}).entries) {
      _tallies[entry.key] = const _Tally(0, 0);
    }

    setState(() {
      _activityId = activityId;
      _items = items;
      _sessionId = sessionId;
      _itemIndex = 0;
      _correctCount = 0;
      _loadingItems = false;
    });

    _loadItem(0);
  }

  List<_SdItem> _buildItemPlan(int level, List<SdWord> words) {
    if (level == 1) {
      final items = <_SdItem>[];
      for (int i = 0; i < 5; i++) {
        items.add(_SdItem(word: words[i], skillTag: 'counting'));
      }
      for (int i = 5; i < 10; i++) {
        items.add(_SdItem(word: words[i], skillTag: 'isolation'));
      }
      return items;
    }

    if (level == 2) {
      final items = <_SdItem>[];
      for (int i = 0; i < 4; i++) {
        items.add(_SdItem(word: words[i], skillTag: 'scanning'));
      }
      final subtypes = <String>[
        'final_deletion', 'final_deletion', 'final_deletion',
        'blend_initial_deletion', 'blend_initial_deletion', 'blend_initial_deletion',
      ]..shuffle(_rand);
      for (int i = 0; i < 6; i++) {
        final word = words[4 + i];
        final subtype = subtypes[i];
        final target = subtype == 'blend_initial_deletion'
            ? word.phonemes.first.position
            : word.phonemes.last.position;
        items.add(_SdItem(word: word, skillTag: subtype, deletionTarget: target));
      }
      return items;
    }

    // Level 3
    final items = <_SdItem>[];

    // Structural scan — words[0..1] (untimed counting, harder words).
    for (int i = 0; i < 2; i++) {
      items.add(_SdItem(word: words[i], skillTag: 'scan'));
    }

    // Bridge deletion — words[2..3]: re-applies the already-mastered
    // initial/final rule to complex-cluster vocabulary.
    final bridgeTypes = <String>['bridge_deletion_initial', 'bridge_deletion_final']
      ..shuffle(_rand);
    for (int i = 0; i < 2; i++) {
      final word = words[2 + i];
      final type = bridgeTypes[i];
      final target =
      type == 'bridge_deletion_initial' ? word.phonemes.first.position : word.phonemes.last.position;
      items.add(_SdItem(word: word, skillTag: type, deletionTarget: target));
    }

    // Internal deletion — words[4..6]: DB-provided target_position,
    // pulse scaffold on the first two encounters, fading by the 3rd.
    for (int i = 0; i < 3; i++) {
      final word = words[4 + i];
      items.add(_SdItem(
        word: word,
        skillTag: 'internal_deletion',
        deletionTarget: word.targetPosition,
        showPulseScaffold: i < 2,
      ));
    }

    // Substitution — words[7..9]: deliberately simple CVC vocabulary.
    for (int i = 0; i < 3; i++) {
      final word = words[7 + i];
      final built = _buildSubstitution(word);
      items.add(_SdItem(
        word: word,
        skillTag: 'substitution',
        deletionTarget: word.targetPosition,
        subCorrectGrapheme: built.correctGrapheme,
        subCandidates: built.candidates,
        subResultAudioUrl: built.resultAudioUrl,
      ));
    }

    return items;
  }

  /// Picks one of the word's valid substitution results as THIS round's
  /// answer, derives the single replacement letter from it, and builds
  /// 2-3 candidate tiles (the correct letter + 1-2 decoys) for the Swap
  /// tool. Decoys are preferentially drawn from the word's other valid
  /// results (still real, relevant letters) before falling back to a
  /// generic consonant pool.
  _SubBuild _buildSubstitution(SdWord word) {
    final options = word.substitutionOptions;
    if (options.isEmpty) {
      return const _SubBuild(correctGrapheme: '', candidates: []);
    }

    final targetPos = word.targetPosition ?? 1;
    final chosen = options[_rand.nextInt(options.length)];

    String correctGrapheme = '';
    if (chosen.optionWordText.length >= targetPos && targetPos >= 1) {
      correctGrapheme = chosen.optionWordText[targetPos - 1];
    } else if (chosen.optionWordText.isNotEmpty) {
      correctGrapheme = chosen.optionWordText[0];
    }

    final siblingLetters = options
        .where((o) => o.optionWordId != chosen.optionWordId)
        .map((o) => (o.optionWordText.length >= targetPos && targetPos >= 1)
        ? o.optionWordText[targetPos - 1]
        : (o.optionWordText.isNotEmpty ? o.optionWordText[0] : ''))
        .where((g) => g.isNotEmpty && g.toLowerCase() != correctGrapheme.toLowerCase())
        .toSet()
        .toList()
      ..shuffle(_rand);

    final decoys = <String>[...siblingLetters.take(2)];
    if (decoys.length < 2) {
      final pool = List<String>.from(_kDecoyConsonants)
        ..removeWhere(
                (c) => c.toLowerCase() == correctGrapheme.toLowerCase() || decoys.contains(c))
        ..shuffle(_rand);
      decoys.addAll(pool.take(2 - decoys.length));
    }

    final candidates = <String>[correctGrapheme, ...decoys]..shuffle(_rand);

    return _SubBuild(
      correctGrapheme: correctGrapheme,
      candidates: candidates,
      resultAudioUrl: chosen.audioNormalUrl,
    );
  }

  void _loadItem(int index) {
    _itemStopwatch
      ..reset()
      ..start();
    setState(() {
      _attemptNumber = 0;
      _hintUsedThisItem = false;
      _countedSoFar = 0;
      _selectedPosition = null;
      _extracted = false;
      _shakePosition = null;
      _filledGrapheme = null;
      _shakeCandidate = null;
    });
    _resolving = false;

    final item = _items[index];
    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_detective',
      'level': _activeLevel,
      'word': item.word.wordText,
      'category': item.category,
      'roundNumber': index + 1,
      'totalRounds': _items.length,
      'description': 'Child is playing Sound Detective, working on the '
          '"${item.category}" skill with the word "${item.word.wordText}".',
    });

    // Auto-play the prompt once the tiles have rendered.
    Future.delayed(const Duration(milliseconds: 350), () {
      if (!mounted || _itemIndex != index) return;
      _playAndWait(_items[index].word.audioNormalUrl);
    });
  }

  // ═══════════════════════════════════════════════════════════════
  // AUDIO — graceful no-op-with-a-beat when a URL isn't populated yet
  // (audio is generated centrally in a batch per the developer
  // instructions doc, so many words may not have it yet).
  // ═══════════════════════════════════════════════════════════════

  Future<void> _playAndWait(String? url, {double rate = 1.0}) async {
    if (!mounted) return;
    setState(() => _isPlaying = true);
    if (url == null || url.isEmpty) {
      await Future.delayed(const Duration(milliseconds: 450));
    } else {
      try {
        await _player.stop();
        await WordAudioService.applySpeed(_player, rate);
        await _player.play(UrlSource(url));
        await WordAudioService.applySpeed(_player, rate);
        await _player.onPlayerComplete.first.timeout(
          const Duration(seconds: 5),
          onTimeout: () {},
        );
      } catch (e) {
        debugPrint('Sound Detective audio error: $e');
        await Future.delayed(const Duration(milliseconds: 450));
      }
    }
    if (mounted) setState(() => _isPlaying = false);
  }

  /// Counting recovery: replays each sound slowly, lighting the tiles
  /// in sequence exactly as the child is meant to tap — a direct
  /// demonstration of the segmentation, not just the word repeated.
  Future<void> _playCountingHint(SdWord word) async {
    for (final p in word.phonemes) {
      if (!mounted) return;
      setState(() => _countedSoFar = p.position);
      final url =
      (p.isElongatable && (p.audioHeldUrl ?? '').isNotEmpty) ? p.audioHeldUrl : p.audioIsolatedUrl;
      await _playAndWait(url, rate: 0.7);
      await Future.delayed(const Duration(milliseconds: 200));
    }
    if (!mounted) return;
    setState(() => _countedSoFar = 0);
  }

  /// Deletion recovery: the design doc calls for "automatic slow
  /// isolated-audio replay of the specific target sound".
  Future<void> _playDeletionHint(SdWord word, int? targetPos) async {
    final matches = word.phonemes.where((p) => p.position == targetPos).toList();
    if (matches.isEmpty) {
      await _playAndWait(word.audioNormalUrl, rate: 0.7);
      return;
    }
    final p = matches.first;
    final url = (p.isElongatable && (p.audioHeldUrl ?? '').isNotEmpty) ? p.audioHeldUrl : p.audioIsolatedUrl;
    await _playAndWait(url, rate: 0.7);
  }

  // ═══════════════════════════════════════════════════════════════
  // ANSWER HANDLING — one shared, no-punishment flow for every task
  // type: one free retry with a hint, then the true outcome is logged
  // (no red X, no buzzer, no lockout — but a real signal is still kept
  // so the category thresholds mean something).
  // ═══════════════════════════════════════════════════════════════

  void _tally(String category, bool correct) {
    final t = _tallies[category] ?? const _Tally(0, 0);
    _tallies[category] = _Tally(t.total + 1, t.correct + (correct ? 1 : 0));
  }

String _mapSdSkillTag(String tag) {
  switch (tag) {
    case 'counting':
      return SkillTags.paSoundCounting;
    case 'isolation':
      return SkillTags.paSoundIsolation;
    case 'scanning':
    case 'scan':
      return SkillTags.paSegmentation;
    case 'deletion':
    case 'final_deletion':
    case 'blend_initial_deletion':
    case 'bridge_deletion_initial':
    case 'bridge_deletion_final':
    case 'internal_deletion':
      return SkillTags.paSoundDeletion;
    case 'substitution':
      return SkillTags.paSoundSubstitution;
    default:
      return SkillTags.paSoundIsolation;
  }
}

  Future<void> _resolveAnswer({
    required bool isCorrect,
    required String selectedAnswer,
    required Future<void> Function() onHintPlay,
    required VoidCallback onRetryReset,
  }) async {
    _resolving = true;
    final item = _items[_itemIndex];

    if (isCorrect) {
      _tally(item.category, true);
      _correctCount++;
      _itemStopwatch.stop();
      context.read<CompanionController>().reportCorrectAnswer();
      await SoundDetectiveStorageService.logAttempt(
        sessionId: _sessionId,
        wordId: item.word.wordId,
        skillTag: _mapSdSkillTag(item.skillTag),
        targetText: item.word.wordText,
        wasCorrect: !_hintUsedThisItem,
        usedHint: _hintUsedThisItem,
        selectedAnswer: selectedAnswer,
        responseTimeMs: _itemStopwatch.elapsedMilliseconds,
      );
      if (!mounted) return;
      // Counting/scanning items get a longer pause here — that's the
      // window where the Build Area plays its "blocks become the
      // picture" reward reveal, and it shouldn't get cut off early.
      final isRevealCategory = item.category == 'counting' || item.category == 'scanning' || item.category == 'scan';
      await Future.delayed(Duration(milliseconds: isRevealCategory ? 1500 : 550));
      _advance();
      return;
    }

    if (_attemptNumber == 0) {
      // First miss: gentle recovery — never logged, never punished.
      setState(() {
        _attemptNumber = 1;
        _hintUsedThisItem = true;
      });
      await onHintPlay();
      if (!mounted) return;
      onRetryReset();
      _resolving = false; // retry is now interactive again
      return;
    }

    // Second miss: still no red X or buzzer shown, but the real
    // outcome is recorded — this is what the category thresholds
    // (and therefore level-unlock) are built on.
    _tally(item.category, false);
    _itemStopwatch.stop();
    context.read<CompanionController>().reportWrongAnswer();
    await SoundDetectiveStorageService.logAttempt(
      sessionId: _sessionId,
      wordId: item.word.wordId,
      skillTag: _mapSdSkillTag(item.skillTag),
      targetText: item.word.wordText,
      wasCorrect: false,
      usedHint: true,
      selectedAnswer: selectedAnswer,
      responseTimeMs: _itemStopwatch.elapsedMilliseconds,
    );
    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 700));
    _advance();
  }

  void _advance() {
    if (!mounted) return;
    _resolving = false;
    if (_itemIndex >= _items.length - 1) {
      _finishSession();
      return;
    }
    setState(() => _itemIndex++);
    _loadItem(_itemIndex);
  }

  Future<void> _finishSession() async {
    final rules = _kCategoryRules[_activeLevel] ?? {};
    bool allPassed = rules.isNotEmpty;
    for (final entry in rules.entries) {
      final tally = _tallies[entry.key] ?? const _Tally(0, 0);
      if (tally.total == 0 || (tally.correct / tally.total) < entry.value.threshold) {
        allPassed = false;
      }
    }

    await SoundDetectiveStorageService.completeSession(
      sessionId: _sessionId,
      correctCount: _correctCount,
      totalRounds: _items.length,
      passed: allPassed,
    );

    final activityId = await ActivityProgressService.getActivityId(
      SoundDetectiveStorageService.activityCode,
    );
    if (activityId != null) {
      await ActivityService.finishSession(
        childId: widget.childId,
        activityId: activityId,
        levelNumber: _activeLevel,
        passed: allPassed,
      );
      final unlocked = await ActivityProgressService.getUnlockedLevel(
        childId: widget.childId,
        activityCode: SoundDetectiveStorageService.activityCode,
      );
      if (mounted) setState(() => _unlockedLevel = unlocked);
    }

    if (!mounted) return;
    setState(() => _screen = 2);
    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_detective_results',
      'level': _activeLevel,
      'correctCount': _correctCount,
      'totalRounds': _items.length,
      'passed': allPassed,
      'description': 'Child just finished a Sound Detective round and is '
          'looking at their results.',
    });
  }

  // ═══════════════════════════════════════════════════════════════
  // PER-MODE INTERACTION HANDLERS
  // ═══════════════════════════════════════════════════════════════

  /// Fires once per block the child drags onto the Build Line — each
  /// call is "one more sound counted". Capped at a generous fixed
  /// number, NOT the word's real phoneme count — the child gets to
  /// decide when they're done, overshooting included, since that's
  /// the actual thing this task is testing. Only "Check My Count"
  /// reveals whether the total was right. This cap must match
  /// SoundDetectiveToolsWidget's identical `_kMaxBlocksPerRound`, or
  /// the widget's local block count and this real count drift apart.
  static const int _kMaxBlocksPerRound = 10;

  void _onCountingTileTap() {
    if (_resolving) return;
    if (_countedSoFar >= _kMaxBlocksPerRound) return;
    setState(() => _countedSoFar++);
  }

  void _onCountingCheck() {
    if (_resolving) return;
    final item = _items[_itemIndex];
    final correct = _countedSoFar == item.word.phonemes.length;
    _resolveAnswer(
      isCorrect: correct,
      selectedAnswer: '$_countedSoFar',
      onHintPlay: () => _playCountingHint(item.word),
      onRetryReset: () => setState(() => _countedSoFar = 0),
    );
  }

  void _onIsolationTileTap(int position) {
    if (_resolving) return;
    final item = _items[_itemIndex];
    setState(() => _selectedPosition = position);
    final correct = position == item.word.phonemes.first.position;
    final grapheme = item.word.phonemes.firstWhere((p) => p.position == position).graphemeText;
    _resolveAnswer(
      isCorrect: correct,
      selectedAnswer: grapheme,
      onHintPlay: () => _playAndWait(item.word.audioNormalUrl, rate: 0.7),
      onRetryReset: () => setState(() => _selectedPosition = null),
    );
  }

  void _onDeletionTileTap(int position) {
    if (_resolving || _extracted) return;
    final item = _items[_itemIndex];
    final correct = position == item.deletionTarget;
    final grapheme = item.word.phonemes.firstWhere((p) => p.position == position).graphemeText;

    if (correct) {
      setState(() => _extracted = true);
    } else {
      setState(() => _shakePosition = position);
      Future.delayed(const Duration(milliseconds: 420), () {
        if (mounted) setState(() => _shakePosition = null);
      });
    }

    _resolveAnswer(
      isCorrect: correct,
      selectedAnswer: grapheme,
      onHintPlay: () => _playDeletionHint(item.word, item.deletionTarget),
      onRetryReset: () {}, // a wrong tap never removed the tile, nothing to reset
    );
  }

  void _onSubstitutionCandidateTap(String grapheme) {
    if (_resolving || _filledGrapheme != null) return;
    final item = _items[_itemIndex];
    final correct = grapheme.toLowerCase() == (item.subCorrectGrapheme ?? '').toLowerCase();

    if (correct) {
      setState(() => _filledGrapheme = grapheme);
      _playAndWait(item.subResultAudioUrl); // fire-and-forget: hear the new word blend
    } else {
      setState(() => _shakeCandidate = grapheme);
      Future.delayed(const Duration(milliseconds: 420), () {
        if (mounted) setState(() => _shakeCandidate = null);
      });
    }

    _resolveAnswer(
      isCorrect: correct,
      selectedAnswer: grapheme,
      onHintPlay: () async {
        // No isolated phoneme audio exists for substitution results in
        // the current schema (activity_word_options stores whole
        // result words, not per-phoneme audio) — the closest available
        // cue is a slow replay of the original word.
        await _playAndWait(item.word.audioNormalUrl, rate: 0.7);
      },
      onRetryReset: () {},
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // MODE HELPERS
  // ═══════════════════════════════════════════════════════════════

  void Function(int position)? _onTileTapFor(String skillTag) {
    final category = _scoringCategoryFor(skillTag);
    // Counting/scanning/scan interaction now lives entirely in the
    // Build Line + Blocks Tray below (drag, or tap the tray as a
    // fallback) — the Evidence Board itself is display-only there, so
    // the given letters stay untouched while the child counts.
    if (category == 'isolation') return _onIsolationTileTap;
    if (category == 'deletion') return _onDeletionTileTap;
    return null; // counting handled by the tray; substitution by drag/tap on candidates
  }

  SdToolMode _toolModeFor(String skillTag) {
    switch (_scoringCategoryFor(skillTag)) {
      case 'counting':
      case 'scanning':
      case 'scan':
        return SdToolMode.counting;
      case 'isolation':
        return SdToolMode.isolation;
      case 'deletion':
        return SdToolMode.deletion;
      case 'substitution':
        return SdToolMode.substitution;
      default:
        return SdToolMode.counting;
    }
  }

  SdBoardMode _boardModeFor(String skillTag) {
    switch (_scoringCategoryFor(skillTag)) {
      case 'counting':
      case 'scanning':
      case 'scan':
        return SdBoardMode.counting;
      case 'isolation':
        return SdBoardMode.isolation;
      case 'deletion':
        return SdBoardMode.deletion;
      case 'substitution':
        return SdBoardMode.substitution;
      default:
        return SdBoardMode.counting;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════

  bool get _roundInProgress =>
      _screen == 1 && !_loadingItems && _items.isNotEmpty;

  Future<void> _handleBack() async {
    if (_screen == 0 || _loadingProgress || _loadingItems) {
      Navigator.of(context).pop();
      return;
    }
    if (!_roundInProgress) {
      _backToLevelSelect();
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave game?',
      message: 'Your progress in this round will be lost.',
      confirmLabel: 'Leave',
      cancelLabel: 'Keep playing',
    );
    if (leave && mounted) _backToLevelSelect();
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
      backgroundColor: AppColors.background,
      body: SoundDetectiveBackground(
        child: SafeArea(
          child: _loadingProgress
              ? const Center(child: CircularProgressIndicator(color: _cyan))
              : _screen == 0
              ? _buildLevelSelect()
              : _screen == 1
              ? _buildPlay()
              : _buildResults(),
        ),
      ),
    );
  }

  // ── Level select ──────────────────────────────────────────────

  Widget _buildLevelSelect() {
    final levels = [
      {'level': 1, 'title': 'Level 1', 'subtitle': 'Ages 5-6 · Counting & Isolation', 'emoji': '🔎'},
      {'level': 2, 'title': 'Level 2', 'subtitle': 'Ages 7-8 · Scanning & Deletion', 'emoji': '🧩'},
      {'level': 3, 'title': 'Level 3', 'subtitle': 'Ages 9-10 · Deletion & Substitution', 'emoji': '🕵️'},
    ];

    return Column(
      children: [
        _topBar('Sound Detective', onBack: () => Navigator.of(context).pop()),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Crack the case!', style: AppTextStyles.h2),
              const SizedBox(height: 6),
              Text('Pick a case file to investigate.', style: AppTextStyles.bodySmall),
              const SizedBox(height: 20),
              ...levels.map((l) {
                final level = l['level'] as int;
                final unlocked = level <= _unlockedLevel;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _LevelCard(
                    title: l['title'] as String,
                    subtitle: l['subtitle'] as String,
                    emoji: l['emoji'] as String,
                    unlocked: unlocked,
                    onTap: unlocked ? () => _startLevel(level) : null,
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  // ── Play ──────────────────────────────────────────────────────

  Widget _buildPlay() {
    if (_loadingItems) {
      return const Center(child: CircularProgressIndicator(color: _cyan));
    }
    if (_items.isEmpty) {
      return Column(
        children: [
          _topBar('Sound Detective', onBack: () => _backToLevelSelect()),
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  "This case file isn't ready yet — check back once its word list has been linked.",
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final item = _items[_itemIndex];
    final toolMode = _toolModeFor(item.skillTag);
    final boardMode = _boardModeFor(item.skillTag);

    return Column(
      children: [
        _topBar('Sound Detective', onBack: _handleBack),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Level $_activeLevel', style: AppTextStyles.h4),
                    Text('${_itemIndex + 1} / ${_items.length}', style: AppTextStyles.bodySmall),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: _itemIndex / _items.length,
                  backgroundColor: AppColors.muted,
                  valueColor: const AlwaysStoppedAnimation<Color>(_cyan),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 18),
                _instructionText(item),
                const SizedBox(height: 10),
                Text(item.word.wordText.toUpperCase(), style: AppTextStyles.h1.copyWith(letterSpacing: 3)),
                if (item.word.ipaTranscription.isNotEmpty)
                  Text(item.word.ipaTranscription, style: AppTextStyles.caption),
                const SizedBox(height: 20),
                SoundDetectiveEvidenceBoard(
                  phonemes: item.word.phonemes,
                  mode: boardMode,
                  countedSoFar: _countedSoFar,
                  selectedPosition: _selectedPosition,
                  deletionTargetPosition: item.deletionTarget,
                  extracted: _extracted,
                  showPulseScaffold: item.showPulseScaffold && _attemptNumber == 0,
                  substitutionTargetPosition: item.deletionTarget,
                  substitutionNewGrapheme: _filledGrapheme,
                  shakePosition: _shakePosition,
                  onTileTap: _onTileTapFor(item.skillTag),
                  onSubstitutionDrop: _onSubstitutionCandidateTap,
                ),
                const SizedBox(height: 24),
                SoundDetectiveToolsWidget(
                  mode: toolMode,
                  isPlaying: _isPlaying,
                  onPlayPressed: () => _playAndWait(item.word.audioNormalUrl),
                  countedSoFar: _countedSoFar,
                  totalSounds: item.word.phonemes.length,
                  onCheckPressed: _onCountingCheck,
                  onResetCount: () => setState(() => _countedSoFar = 0),
                  onAddBlock: _onCountingTileTap,
                  targetWordText: item.word.wordText,
                  targetImageUrl: item.word.imageUrl,
                  candidateGraphemes: item.subCandidates,
                  onCandidateTap: _onSubstitutionCandidateTap,
                  disabledCandidate: _shakeCandidate,
                ),
                if (_attemptNumber == 1) ...[
                  const SizedBox(height: 16),
                  _retryBanner(),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _instructionText(_SdItem item) {
    late final String text;
    switch (item.category) {
      case 'counting':
      case 'scanning':
      case 'scan':
        text = 'Listen, then tap once for every sound you hear.';
        break;
      case 'isolation':
        text = 'Which sound do you hear first?';
        break;
      case 'deletion':
        if (item.skillTag == 'blend_initial_deletion' || item.skillTag == 'bridge_deletion_initial') {
          text = 'Say the word without its FIRST sound. Tap that tile.';
        } else if (item.skillTag == 'internal_deletion') {
          text = 'Find the hidden sound in the middle. Tap that tile to remove it.';
        } else {
          text = 'Say the word without its LAST sound. Tap that tile.';
        }
        break;
      case 'substitution':
        final letter = (item.subCorrectGrapheme ?? '').toUpperCase();
        text = letter.isEmpty
            ? 'Swap the first tile for a new sound!'
            : "Detective, this word needs new evidence — swap the first tile for '$letter'.";
        break;
      default:
        text = 'Solve the Sound Detective challenge.';
    }
    return Text(text, textAlign: TextAlign.center, style: AppTextStyles.body);
  }

  Widget _retryBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: AppColors.dyslexicYellow, borderRadius: AppRadius.chipRadius),
      child: const Text(
        'No worries — listen again and give it another go!',
        style: TextStyle(color: _ink, fontWeight: FontWeight.w700, fontFamily: 'OpenDyslexic'),
      ),
    );
  }

  // ── Results ───────────────────────────────────────────────────

  Widget _buildResults() {
    final rules = _kCategoryRules[_activeLevel] ?? {};
    final passed = rules.entries.every((entry) {
      final t = _tallies[entry.key] ?? const _Tally(0, 0);
      return t.total > 0 && (t.correct / t.total) >= entry.value.threshold;
    });

    return Column(
      children: [
        _topBar('Sound Detective', onBack: () => _backToLevelSelect()),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(child: Text(passed ? '🎉' : '🔍', style: const TextStyle(fontSize: 56))),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  passed ? 'Case Solved!' : 'Good Detective Work!',
                  style: AppTextStyles.h2,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text(
                  'You got $_correctCount out of ${_items.length} correct.',
                  style: AppTextStyles.body,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 24),
              ...rules.entries.map((entry) {
                final t = _tallies[entry.key] ?? const _Tally(0, 0);
                final categoryPassed = t.total > 0 && (t.correct / t.total) >= entry.value.threshold;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: AppRadius.cardRadius,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        categoryPassed ? Icons.check_circle_rounded : Icons.circle_outlined,
                        color: categoryPassed ? AppColors.accent : AppColors.mutedForeground,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_categoryDisplayName(entry.key), style: AppTextStyles.label)),
                      Text('${t.correct}/${t.total}', style: AppTextStyles.bodySmall),
                    ],
                  ),
                );
              }),
              if (!passed)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    "Every category needs to hit its mark to unlock the next case — let's try this one again!",
                    style: AppTextStyles.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _backToLevelSelect(),
                      child: const Text('Choose Level'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _startLevel(passed && _activeLevel < 3 ? _activeLevel + 1 : _activeLevel),
                      child: Text(passed && _activeLevel < 3 ? 'Next Case' : 'Play Again'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              ActivityResultReport(
                key: ValueKey(_sessionId),
                sessionId: _sessionId,
                activityName: 'Sound Detective',
                levelNumber: _activeLevel,
                correctCount: _correctCount,
                totalCount: _items.length,
                startedAt: _levelStartedAt,
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _categoryDisplayName(String key) {
    switch (key) {
      case 'counting':
        return 'Counting';
      case 'isolation':
        return 'Sound Isolation';
      case 'scanning':
        return 'Scanning';
      case 'deletion':
        return 'Deletion';
      case 'scan':
        return 'Structural Scan';
      case 'substitution':
        return 'Substitution';
      default:
        return key;
    }
  }

  Widget _topBar(String title, {required VoidCallback onBack}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
      child: Row(
        children: [
          IconButton(onPressed: onBack, icon: const Icon(Icons.arrow_back_ios_new_rounded)),
          Expanded(child: Text(title, style: AppTextStyles.h3, textAlign: TextAlign.center)),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String emoji;
  final bool unlocked;
  final VoidCallback? onTap;

  const _LevelCard({
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.unlocked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: unlocked ? 1.0 : 0.55,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: AppRadius.cardRadius,
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 4))],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: AppColors.dyslexicBlue, borderRadius: BorderRadius.circular(14)),
                alignment: Alignment.center,
                child: Text(emoji, style: const TextStyle(fontSize: 24)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTextStyles.h4),
                    Text(unlocked ? subtitle : 'Locked', style: AppTextStyles.bodySmall),
                  ],
                ),
              ),
              Icon(unlocked ? Icons.chevron_right_rounded : Icons.lock_outline_rounded),
            ],
          ),
        ),
      ),
    );
  }
}