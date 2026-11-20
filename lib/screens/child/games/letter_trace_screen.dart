// lib/screens/child/games/letter_trace_screen.dart
//
// "Letter Trace" — Handwriting/Writing activity (see Letter Trace Final
// Design Document v1 for the full design). Core mechanic across all three
// levels: the child traces a letter, word, or sentence on a sand-textured
// surface with their finger while a phoneme sound plays, building the shape
// through repetition until it's "mastered."
//
// GAMEPLAY WALKTHROUGHS (filling the design doc's flagged gaps — these are
// MY concrete proposals, not previously specified; review before shipping):
//
// • Single letter (capitals L1 / lowercase L2 / harder letters+joins L3):
//     App shows the dotted guide + plays the letter's sound once. Child
//     traces it while saying the sound aloud (the app doesn't verify
//     speech — it models the sound and trusts the child to say it, per the
//     doc's "hearing, saying, feeling" description). A correct trace clears
//     the sand along that path, chimes softly, and fills one of 3 mastery
//     dots. It takes 3 CONSECUTIVE correct traces of that same letter to
//     "master" it and move on — a miss resets the streak to 0 and dims all
//     3 dots, but does not erase overall session progress.
//
// • Word-writing (L2) / word-bridge (L1): the whole word appears as a row
//     of faint letter slots above the canvas (e.g. "f _ _ _" for frog).
//     Each grapheme's sound plays once, the corresponding slot becomes the
//     active trace target, and once traced successfully (ONE good trace is
//     enough per letter here — see rationale below) that slot fills in and
//     the next grapheme's sound plays. When the last slot fills, the whole
//     word plays back naturally and the word is scored as one item.
//     Rationale for not requiring 3-in-a-row per letter here: the design
//     doc's mastery-gate language ("a letter, word, or sentence...") reads
//     naturally for single letters, but applying literal 3x-per-letter
//     repetition inside every word would make a 10-item session enormous.
//     I've kept the per-letter mastery gate for single-letter items (where
//     the doc's example is clearest) and treated word/sentence completion
//     as "trace every letter successfully once, with the same gentle
//     retry/recovery support," scored as a single pass/fail unit. Flag this
//     for review if a different balance is wanted.
//
// • Sentence-writing (L3): same as word-writing, chained word by word with
//     a visible gap between words, dictated one word at a time. Each word
//     in the sentence is its OWN scored unit (so a 2-sentence, ~6-word
//     session scores per word, matching the doc's "scored per word" note).
//
// • Tricky pairs (L2): the correct letter (e.g. 'b') is the only traceable
//     target; its mirror ('d') sits static and greyed-out beside it, never
//     tappable/traceable — purely a "here's the one that's easy to
//     confuse this with" visual, never framed as a test or a trap.
//
// • Error/recovery flow (the doc's other flagged gap): going off the guide
//     just means the sand doesn't clear there — no red X, no buzzer, ever.
//     On a full miss (coverage too low): 1st & 2nd miss in a row -> guide
//     pulses back to full opacity for one retry, soft "let's try again"
//     tone. 3rd miss in a row -> a short slow-motion "watch me trace it"
//     dot animation plays along the guide before the next retry (logged as
//     `usedHint`, same convention as Sound Smash). After several attempts
//     with no success (8 for single letters, 4 for one letter inside a
//     word/sentence) the app moves on anyway rather than trapping the
//     child — that item just doesn't count toward the category's score.
//
// • Quest scaffold fade (added): across a level's ~10 scored units, support
//     now genuinely fades — Full trace for the first ~40% of items, Dots
//     for the next ~30%, Blank (real recall check) for the final ~30% —
//     rather than just dimming the Full guide's opacity. A child who
//     struggles on a Dots/Blank item automatically gets bumped back up a
//     support tier for their retry (never the reverse — a struggling child
//     is never pushed to a harder tier), and can also tap "I need more
//     help" any time to drop down a tier themselves. Practice Mode (the
//     free A-Z/a-z browser) is unaffected — the child picks Full/Dots/Blank
//     by hand there, same as before.
//
// Stroke-path geometry: real data lives in `letterforms` (owned centrally,
// per the design doc) — this screen always prefers that. Until it's
// populated, capital A-Z fall back to a small built-in placeholder so
// Level 1 is testable; anything else without real data is simply left out
// of that level's pool (see LetterTraceStorageService).

import '../../../services/word_audio_service.dart';
import 'dart:async';
import 'dart:ui' show PointMode;
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:provider/provider.dart';

import '../../../providers/companion_controller.dart';
import '../../../services/activity_progress_service.dart';
import '../../../services/activity_service.dart';
import '../../../services/letter_trace_storage_service.dart';
import '../../../theme/app_theme.dart';
import '../../../providers/accessibility_provider.dart';
import '../../../widgets/activity_result_report.dart';
import '../../../services/activity_run_log.dart';

const Color _ink = Color(0xFF3E3226);

enum TraceScaffoldMode { full, dots, blank }

// ═══════════════════════════════════════════════════════════════════════
// LOCAL PLAY MODELS — flatten storage-service content into a trace queue
// ═══════════════════════════════════════════════════════════════════════

class _Cell {
  final String char;
  final List<LetterStroke> strokes;
  final String? audioUrl;
  final String? heldAudioUrl;
  final bool isElongatable;
  final bool playAudio; // sound plays once per grapheme, at its first letter

  const _Cell({
    required this.char,
    required this.strokes,
    required this.audioUrl,
    required this.heldAudioUrl,
    required this.isElongatable,
    required this.playAudio,
  });
}

class _ScoreUnit {
  final String logWordId;
  final String skillTagForLog;
  final String scoreCategory;
  final String displayLabel;
  final String parentSentenceLabel; // non-empty only for sentence sub-words
  final List<_Cell> cells;
  final LetterTraceContent? mirrorDistractor;

  const _ScoreUnit({
    required this.logWordId,
    required this.skillTagForLog,
    required this.scoreCategory,
    required this.displayLabel,
    required this.parentSentenceLabel,
    required this.cells,
    this.mirrorDistractor,
  });

  bool get requiresMasteryGate => cells.length == 1;
}

/// Fixed, near-never-changing tricky-pair reference — kept as a Flutter
/// constant rather than a DB table, exactly per the design doc's Section 6
/// decision (same precedent as Pattern Detective's hardcoded distractors).
/// Not required at runtime (the DB's activity_word_options already carries
/// the real pairing per item) — kept here for content-authoring reference.
const List<List<String>> kTrickyPairReference = [
  ['b', 'd'],
  ['p', 'q'],
  ['m', 'w'],
  ['n', 'u'],
];

class _PracticeFlashcard {
  final String word;
  final String emoji;
  const _PracticeFlashcard(this.word, this.emoji);
}

const Map<String, List<_PracticeFlashcard>> _kPracticeFlashcards = {
  'A': [
    _PracticeFlashcard('Apple', '🍎'),
    _PracticeFlashcard('Ant', '🐜'),
    _PracticeFlashcard('Airplane', '✈️'),
  ],
  'a': [
    _PracticeFlashcard('apple', '🍎'),
    _PracticeFlashcard('ant', '🐜'),
    _PracticeFlashcard('airplane', '✈️'),
  ],
  'B': [
    _PracticeFlashcard('Ball', '⚽'),
    _PracticeFlashcard('Bear', '🐻'),
    _PracticeFlashcard('Banana', '🍌'),
  ],
  'b': [
    _PracticeFlashcard('ball', '⚽'),
    _PracticeFlashcard('bear', '🐻'),
    _PracticeFlashcard('banana', '🍌'),
  ],
  'C': [
    _PracticeFlashcard('Cat', '🐱'),
    _PracticeFlashcard('Car', '🚗'),
    _PracticeFlashcard('Cake', '🎂'),
  ],
  'c': [
    _PracticeFlashcard('cat', '🐱'),
    _PracticeFlashcard('car', '🚗'),
    _PracticeFlashcard('cake', '🎂'),
  ],
  'D': [
    _PracticeFlashcard('Dog', '🐶'),
    _PracticeFlashcard('Duck', '🦆'),
    _PracticeFlashcard('Door', '🚪'),
  ],
  'd': [
    _PracticeFlashcard('dog', '🐶'),
    _PracticeFlashcard('duck', '🦆'),
    _PracticeFlashcard('door', '🚪'),
  ],
  'E': [
    _PracticeFlashcard('Egg', '🥚'),
    _PracticeFlashcard('Elephant', '🐘'),
    _PracticeFlashcard('Eagle', '🦅'),
  ],
  'e': [
    _PracticeFlashcard('egg', '🥚'),
    _PracticeFlashcard('elephant', '🐘'),
    _PracticeFlashcard('eagle', '🦅'),
  ],
  'F': [
    _PracticeFlashcard('Fish', '🐟'),
    _PracticeFlashcard('Frog', '🐸'),
    _PracticeFlashcard('Flower', '🌸'),
  ],
  'f': [
    _PracticeFlashcard('fish', '🐟'),
    _PracticeFlashcard('frog', '🐸'),
    _PracticeFlashcard('flower', '🌸'),
  ],
  'G': [
    _PracticeFlashcard('Goat', '🐐'),
    _PracticeFlashcard('Guitar', '🎸'),
    _PracticeFlashcard('Grape', '🍇'),
  ],
  'g': [
    _PracticeFlashcard('goat', '🐐'),
    _PracticeFlashcard('guitar', '🎸'),
    _PracticeFlashcard('grape', '🍇'),
  ],
  'H': [
    _PracticeFlashcard('Hat', '🎩'),
    _PracticeFlashcard('House', '🏠'),
    _PracticeFlashcard('Horse', '🐴'),
  ],
  'h': [
    _PracticeFlashcard('hat', '🎩'),
    _PracticeFlashcard('house', '🏠'),
    _PracticeFlashcard('horse', '🐴'),
  ],
  'I': [
    _PracticeFlashcard('Ice', '🧊'),
    _PracticeFlashcard('Igloo', '🧊'),
    _PracticeFlashcard('Island', '🏝️'),
  ],
  'i': [
    _PracticeFlashcard('ice', '🧊'),
    _PracticeFlashcard('igloo', '🧊'),
    _PracticeFlashcard('island', '🏝️'),
  ],
  'J': [
    _PracticeFlashcard('Juice', '🧃'),
    _PracticeFlashcard('Jet', '✈️'),
    _PracticeFlashcard('Jam', '🏺'),
  ],
  'j': [
    _PracticeFlashcard('juice', '🧃'),
    _PracticeFlashcard('jet', '✈️'),
    _PracticeFlashcard('jam', '🏺'),
  ],
  'K': [
    _PracticeFlashcard('Kite', '🪁'),
    _PracticeFlashcard('Kangaroo', '🦘'),
    _PracticeFlashcard('Key', '🔑'),
  ],
  'k': [
    _PracticeFlashcard('kite', '🪁'),
    _PracticeFlashcard('kangaroo', '🦘'),
    _PracticeFlashcard('key', '🔑'),
  ],
  'L': [
    _PracticeFlashcard('Lion', '🦁'),
    _PracticeFlashcard('Leaf', '🍃'),
    _PracticeFlashcard('Lemon', '🍋'),
  ],
  'l': [
    _PracticeFlashcard('lion', '🦁'),
    _PracticeFlashcard('leaf', '🍃'),
    _PracticeFlashcard('lemon', '🍋'),
  ],
  'M': [
    _PracticeFlashcard('Monkey', '🐒'),
    _PracticeFlashcard('Moon', '🌙'),
    _PracticeFlashcard('Milk', '🥛'),
  ],
  'm': [
    _PracticeFlashcard('monkey', '🐒'),
    _PracticeFlashcard('moon', '🌙'),
    _PracticeFlashcard('milk', '🥛'),
  ],
  'N': [
    _PracticeFlashcard('Nest', '🪹'),
    _PracticeFlashcard('Nut', '🥜'),
    _PracticeFlashcard('Night', '🌃'),
  ],
  'n': [
    _PracticeFlashcard('nest', '🪹'),
    _PracticeFlashcard('nut', '🥜'),
    _PracticeFlashcard('night', '🌃'),
  ],
  'O': [
    _PracticeFlashcard('Owl', '🦉'),
    _PracticeFlashcard('Orange', '🍊'),
    _PracticeFlashcard('Octopus', '🐙'),
  ],
  'o': [
    _PracticeFlashcard('owl', '🦉'),
    _PracticeFlashcard('orange', '🍊'),
    _PracticeFlashcard('octopus', '🐙'),
  ],
  'P': [
    _PracticeFlashcard('Penguin', '🐧'),
    _PracticeFlashcard('Pizza', '🍕'),
    _PracticeFlashcard('Pear', '🍐'),
  ],
  'p': [
    _PracticeFlashcard('penguin', '🐧'),
    _PracticeFlashcard('pizza', '🍕'),
    _PracticeFlashcard('pear', '🍐'),
  ],
  'Q': [
    _PracticeFlashcard('Queen', '👑'),
    _PracticeFlashcard('Quail', '🐦'),
    _PracticeFlashcard('Quartz', '💎'),
  ],
  'q': [
    _PracticeFlashcard('queen', '👑'),
    _PracticeFlashcard('quail', '🐦'),
    _PracticeFlashcard('quartz', '💎'),
  ],
  'R': [
    _PracticeFlashcard('Rabbit', '🐇'),
    _PracticeFlashcard('Ring', '💍'),
    _PracticeFlashcard('Robot', '🤖'),
  ],
  'r': [
    _PracticeFlashcard('rabbit', '🐇'),
    _PracticeFlashcard('ring', '💍'),
    _PracticeFlashcard('robot', '🤖'),
  ],
  'S': [
    _PracticeFlashcard('Sun', '☀️'),
    _PracticeFlashcard('Star', '⭐️'),
    _PracticeFlashcard('Snake', '🐍'),
  ],
  's': [
    _PracticeFlashcard('sun', '☀️'),
    _PracticeFlashcard('star', '⭐️'),
    _PracticeFlashcard('snake', '🐍'),
  ],
  'T': [
    _PracticeFlashcard('Tree', '🌳'),
    _PracticeFlashcard('Tiger', '🐅'),
    _PracticeFlashcard('Tomato', '🍅'),
  ],
  't': [
    _PracticeFlashcard('tree', '🌳'),
    _PracticeFlashcard('tiger', '🐅'),
    _PracticeFlashcard('tomato', '🍅'),
  ],
  'U': [
    _PracticeFlashcard('Umbrella', '☂️'),
    _PracticeFlashcard('Unicorn', '🦄'),
    _PracticeFlashcard('UFO', '🛸'),
  ],
  'u': [
    _PracticeFlashcard('umbrella', '☂️'),
    _PracticeFlashcard('unicorn', '🦄'),
    _PracticeFlashcard('ufo', '🛸'),
  ],
  'V': [
    _PracticeFlashcard('Van', '🚐'),
    _PracticeFlashcard('Violin', '🎻'),
    _PracticeFlashcard('Volcano', '🌋'),
  ],
  'v': [
    _PracticeFlashcard('van', '🚐'),
    _PracticeFlashcard('violin', '🎻'),
    _PracticeFlashcard('volcano', '🌋'),
  ],
  'W': [
    _PracticeFlashcard('Whale', '🐳'),
    _PracticeFlashcard('Watermelon', '🍉'),
    _PracticeFlashcard('Watch', '⌚'),
  ],
  'w': [
    _PracticeFlashcard('whale', '🐳'),
    _PracticeFlashcard('watermelon', '🍉'),
    _PracticeFlashcard('watch', '⌚'),
  ],
  'X': [
    _PracticeFlashcard('Xylophone', '🎼'),
    _PracticeFlashcard('X-ray', '🦴'),
    _PracticeFlashcard('Xmas tree', '🎄'),
  ],
  'x': [
    _PracticeFlashcard('xylophone', '🎼'),
    _PracticeFlashcard('x-ray', '🦴'),
    _PracticeFlashcard('xmas tree', '🎄'),
  ],
  'Y': [
    _PracticeFlashcard('Yacht', '⛵'),
    _PracticeFlashcard('Yo-yo', '🪀'),
    _PracticeFlashcard('Yak', '🐃'),
  ],
  'y': [
    _PracticeFlashcard('yacht', '⛵'),
    _PracticeFlashcard('yo-yo', '🪀'),
    _PracticeFlashcard('yak', '🐃'),
  ],
  'Z': [
    _PracticeFlashcard('Zebra', '🦓'),
    _PracticeFlashcard('Zip', '🤐'),
    _PracticeFlashcard('Zoo', '🦁'),
  ],
  'z': [
    _PracticeFlashcard('zebra', '🦓'),
    _PracticeFlashcard('zip', '🤐'),
    _PracticeFlashcard('zoo', '🦁'),
  ],
};

List<_ScoreUnit> _buildScoreUnits(
    LetterTraceItem item, Map<String, List<LetterStroke>> shapeMap) {
  final category = LetterTraceStorageService.scoreCategoryFor(item.skillTag);

  List<_Cell> cellsFor(LetterTraceContent content, {required bool upper}) {
    if (content.contentType == 'letter') {
      final ph = content.phonemes.isNotEmpty ? content.phonemes.first : null;
      if (content.strokes.isEmpty) return const [];
      return [
        _Cell(
          char: LetterTraceStorageService.bareLetter(content.text),
          strokes: content.strokes,
          audioUrl: ph?.audioIsolatedUrl,
          heldAudioUrl: ph?.audioHeldUrl,
          isElongatable: ph?.isElongatable ?? false,
          playAudio: true,
        ),
      ];
    }
    final cells = <_Cell>[];
    for (final ph in content.phonemes) {
      final chars = ph.graphemeText.split('');
      for (var i = 0; i < chars.length; i++) {
        final lookup = upper ? chars[i].toUpperCase() : chars[i];
        final strokes = shapeMap[lookup];
        // Missing shape: drop the whole word rather than silently shortening
        // it ("frog" -> "fro").
        if (strokes == null || strokes.isEmpty) return const [];
        cells.add(_Cell(
          char: lookup,
          strokes: strokes,
          audioUrl: ph.audioIsolatedUrl,
          heldAudioUrl: ph.audioHeldUrl,
          isElongatable: ph.isElongatable,
          playAudio: i == 0,
        ));
      }
    }
    return cells;
  }

  if (item.skillTag == 'sentence_writing') {
    final units = <_ScoreUnit>[];
    for (final w in item.sentenceWords ?? const <LetterTraceContent>[]) {
      final cells = cellsFor(w, upper: false);
      if (cells.isEmpty) continue;
      units.add(_ScoreUnit(
        logWordId: w.wordId,
        skillTagForLog: item.skillTag,
        scoreCategory: category,
        displayLabel: w.text,
        parentSentenceLabel: item.content.text,
        cells: cells,
      ));
    }
    return units;
  }

  final upper = item.skillTag == 'word_bridge';
  final cells = cellsFor(item.content, upper: upper);
  if (cells.isEmpty) return const [];
  return [
    _ScoreUnit(
      logWordId: item.content.wordId,
      skillTagForLog: item.skillTag,
      scoreCategory: category,
      displayLabel: upper
          ? item.content.text.toUpperCase()
          : LetterTraceStorageService.bareLetter(item.content.text),
      parentSentenceLabel: '',
      cells: cells,
      mirrorDistractor: item.mirrorDistractor,
    ),
  ];
}

// ═══════════════════════════════════════════════════════════════════════
// SCREEN
// ═══════════════════════════════════════════════════════════════════════

class LetterTraceScreen extends StatefulWidget {
  final String childId;
  const LetterTraceScreen({super.key, required this.childId});

  @override
  State<LetterTraceScreen> createState() => _LetterTraceScreenState();
}

class _LetterTraceScreenState extends State<LetterTraceScreen>
    with TickerProviderStateMixin {
  static const double _coverageThreshold = 0.6;
  static const double _tolerance = 0.13; // normalized (0..1) distance

  static const _sand1 = Color(0xFFF3E6C8);
  static const _sand2 = Color(0xFFE7D3A4);
  static const _glow = Color(0xFF4F9FBF);
  static const _glowSoft = Color(0xFF7BC7DE);

  // Screen state: 0 = main lobby, 1 = quests select, 2 = play, 3 = results, 4 = practice grid, 5 = practice play
  int _screen = 0;
  bool _loadingProgress = true;
  int _unlockedLevel = 1;
  int _activeLevel = 1;

  bool _loadingUnits = false;
  String? _loadError;
  List<_ScoreUnit> _units = [];
  int _unitIdx = 0;
  int _cellIdx = 0;
  String? _sessionId;
  DateTime? _levelStartedAt;

  /// Practice never writes to the database, so its answers are kept under a
  /// local id just for the end-of-practice report.
  String? _practiceRunId;

  int _cellStreak = 0;
  int _missStreak = 0;
  int _cellAttempts = 0;
  bool _unitFailed = false;
  bool _usedHintThisCell = false;
  bool _showFullGuideOverride = true;
  bool _isEvaluating = false;
  bool _isDemoPlaying = false;
  String? _feedbackMessage;

  TraceScaffoldMode _scaffoldMode = TraceScaffoldMode.full;
  bool _isPracticeMode = false;

  final Map<String, int> _categoryCorrect = {};
  final Map<String, int> _categoryTotal = {};

  // Session-wide fade progression (Level 2/3 only — Level 1 never fades,
  // per design doc Section 3).
  int _overallStreak = 0;

  // Current-cell drawing state
  final List<Offset> _currentStrokePoints = [];
  final List<List<Offset>> _completedTrailStrokes = [];
  List<Offset> _guideSamples = [];
  Timer? _autoSubmitTimer;
  int _lastHapticMs = 0;
  final Stopwatch _cellStopwatch = Stopwatch();

  late final AnimationController _demoAnim;
  final AudioPlayer _sfxPlayer = AudioPlayer();
  final AudioPlayer _voicePlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    LetterTraceStorageService.fetchLetterShapeMap(); // warm the cache
    _demoAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1800));
    _sfxPlayer.setVolume(AccessibilityProvider.instance.childPrefs.sfxVolume);
    _loadProgress();
  }

  @override
  void dispose() {
    _autoSubmitTimer?.cancel();
    _demoAnim.dispose();
    _sfxPlayer.dispose();
    _voicePlayer.dispose();
    super.dispose();
  }

  // ── Progress / session lifecycle ────────────────────────────────────

  Future<void> _loadProgress() async {
    final unlocked = await ActivityProgressService.getUnlockedLevel(
      childId: widget.childId,
      activityCode: LetterTraceStorageService.activityCode,
    );
    if (!mounted) return;
    setState(() {
      _unlockedLevel = unlocked;
      _loadingProgress = false;
    });
    context.read<CompanionController>().updateScreenContext({
      'screen': 'letter_trace_lobby',
      'description': 'Child is at the Letter Trace lobby, choosing between '
          'Practice and Play Quests.',
    });
  }

  void _backToLobby() {
    setState(() => _screen = 0);
    context.read<CompanionController>().updateScreenContext({
      'screen': 'letter_trace_lobby',
      'description': 'Child is at the Letter Trace lobby, choosing between '
          'Practice and Play Quests.',
    });
  }

  Future<void> _startLevel(int level) async {
    _levelStartedAt = DateTime.now();
    setState(() {
      _activeLevel = level;
      _loadingUnits = true;
      _loadError = null;
      _screen = 2; // Quests play mode
      _units = [];
      _unitIdx = 0;
      _cellIdx = 0;
      _categoryCorrect.clear();
      _categoryTotal.clear();
      _overallStreak = 0;
      _cellStreak = 0;
      _missStreak = 0;
      _cellAttempts = 0;
      _unitFailed = false;
      _usedHintThisCell = false;
      _isPracticeMode = false;
      _scaffoldMode = TraceScaffoldMode.full;
    });

    try {
      final plan = await LetterTraceStorageService.buildSessionPlan(
        childId: widget.childId,
        levelNumber: level,
      ).timeout(const Duration(seconds: 20));

      final units = <_ScoreUnit>[];
      for (final item in plan.items) {
        units.addAll(_buildScoreUnits(item, plan.letterShapeMap));
      }

      if (!mounted) return;

      if (units.isEmpty) {
        setState(() {
          _loadingUnits = false;
          _units = [];
        });
        return;
      }

      final sessionId = await LetterTraceStorageService.startSession(
        childId: widget.childId,
        levelNumber: level,
        totalRounds: units.length,
      ).timeout(const Duration(seconds: 20));

      if (!mounted) return;
      setState(() {
        _units = units;
        _sessionId = sessionId;
        _loadingUnits = false;
      });
      _prepareCurrentCell(playIntro: true);
    } catch (e, st) {
      debugPrint('Letter Trace: failed to start level $level: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loadingUnits = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _finishSession() async {
    // Practice Mode must never touch quest data (session rows, adaptive
    // difficulty, recommendations) — go straight to practice results.
    if (_isPracticeMode) {
      if (!mounted) return;
      setState(() {
        _isEvaluating = false;
        _screen = 3;
      });
      return;
    }
    try {
      await _finishQuestSession();
    } catch (e, st) {
      debugPrint('Letter Trace: failed to save session: $e\n$st');
      // Never leave the child stuck on the last item — show results anyway.
      if (mounted) {
        setState(() {
          _isEvaluating = false;
          _screen = 3;
        });
      }
    }
  }

  Future<void> _finishQuestSession() async {
    final thresholds =
        LetterTraceStorageService.categoryPassThresholds[_activeLevel] ?? {};
    var allCategoriesPassed = true;
    var totalCorrect = 0;
    var totalItems = 0;
    for (final cat in thresholds.keys) {
      final correct = _categoryCorrect[cat] ?? 0;
      final total = _categoryTotal[cat] ?? 0;
      totalCorrect += correct;
      totalItems += total;
      if (total == 0 || correct / total < (thresholds[cat] ?? 1.0)) {
        allCategoriesPassed = false;
      }
    }

    await LetterTraceStorageService.completeSession(
      sessionId: _sessionId,
      correctCount: totalCorrect,
      totalRounds: totalItems == 0 ? _units.length : totalItems,
      passed: allCategoriesPassed,
    );

    final activityId = await ActivityProgressService.getActivityId(
      LetterTraceStorageService.activityCode,
    );
    if (activityId != null) {
      await ActivityService.finishSession(
        childId: widget.childId,
        activityId: activityId,
        levelNumber: _activeLevel,
        passed: allCategoriesPassed,
      );
      final unlocked = await ActivityProgressService.getUnlockedLevel(
        childId: widget.childId,
        activityCode: LetterTraceStorageService.activityCode,
      );
      if (mounted) setState(() => _unlockedLevel = unlocked);
    }

    if (mounted) {
      setState(() {
        _isEvaluating = false;
        _screen = 3;
      });
      context.read<CompanionController>().updateScreenContext({
        'screen': 'letter_trace_results',
        'level': _activeLevel,
        'passed': allCategoriesPassed,
        'description': 'Child just finished a Letter Trace round and is '
            'looking at their results.',
      });
    }
  }

  // ── Quest scaffold fade (full -> dots -> blank across the level) ────

  /// Level 1: 30% Full / 30% Dots / 40% Blank across the level's scored
  /// units. Levels 2 and 3: first half Dots, second half Blank (no Full).
  /// Based on how far into `_units` the child currently is.
  /// Practice Mode ignores this — the child picks the mode by hand there.
  TraceScaffoldMode _questScaffoldForCurrentUnit() {
    if (_units.isEmpty) return TraceScaffoldMode.full;
    final frac = _unitIdx / _units.length;
    if (_activeLevel == 1) {
      if (frac < 0.3) return TraceScaffoldMode.full;
      if (frac < 0.6) return TraceScaffoldMode.dots;
      return TraceScaffoldMode.blank;
    }
    return frac < 0.5 ? TraceScaffoldMode.dots : TraceScaffoldMode.blank;
  }

  static const List<TraceScaffoldMode> _supportLevels = [
    TraceScaffoldMode.blank,
    TraceScaffoldMode.dots,
    TraceScaffoldMode.full,
  ];

  /// Moves [mode] toward more support (blank -> dots -> full) by [steps].
  /// Never moves the other direction — a struggling or help-seeking child
  /// is only ever given more scaffolding, never less.
  TraceScaffoldMode _addSupport(TraceScaffoldMode mode, int steps) {
    final idx = (_supportLevels.indexOf(mode) + steps)
        .clamp(0, _supportLevels.length - 1);
    return _supportLevels[idx];
  }

  /// "I need more help" — the child can always drop to an easier tier for
  /// the current item, on demand, independent of the miss-recovery logic.
  void _requestMoreHelp() {
    if (_scaffoldMode == TraceScaffoldMode.full) return;
    setState(() {
      _scaffoldMode = _addSupport(_scaffoldMode, 1);
      _showFullGuideOverride = true;
    });
  }

  // ── Per-cell setup ───────────────────────────────────────────────────

  void _prepareCurrentCell({bool playIntro = false}) {
    _autoSubmitTimer?.cancel();
    _currentStrokePoints.clear();
    _completedTrailStrokes.clear();
    _isDemoPlaying = false;
    _feedbackMessage = null;

    if (!_isPracticeMode) {
      // Fresh item -> recompute where this item sits in the fade schedule.
      _scaffoldMode = _questScaffoldForCurrentUnit();
    }

    final unit = _units[_unitIdx];
    final cell = unit.cells[_cellIdx];
    _guideSamples = _resampleStrokes(cell.strokes);
    _cellStopwatch
      ..reset()
      ..start();

    context.read<CompanionController>().updateScreenContext({
      'screen': _isPracticeMode ? 'letter_trace_practice' : 'letter_trace',
      'level': _activeLevel,
      'target': unit.displayLabel,
      'letter': cell.char,
      'roundNumber': _unitIdx + 1,
      'totalRounds': _units.length,
      'description': _isPracticeMode
          ? 'Child is freely practicing tracing the letter "${cell.char}".'
          : 'Child is tracing "${unit.displayLabel}" (letter "${cell.char}") '
          'on the sand tracing surface.',
    });

    if (cell.playAudio) {
      _playCellAudio(cell);
    }
    setState(() {});
  }

  Future<void> _playCellAudio(_Cell cell) async {
    if (cell.audioUrl == null) return;
    try {
      await _voicePlayer.stop();
      await WordAudioService.applySpeed(_voicePlayer);
      await _voicePlayer.play(UrlSource(cell.audioUrl!));
      await WordAudioService.applySpeed(_voicePlayer);
    } catch (_) {
      // Audio may not be generated yet for freshly-added content (see the
      // word-bank developer instructions) — fail silently, never block play.
    }
  }

  Future<void> _playChime({required bool success}) async {
    // Placeholder SFX hookup — swap in real asset paths once available.
    // Deliberately soft/neutral on failure: no buzzer, per design doc.
    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.play(
          AssetSource(success ? 'sfx/chime_soft.wav' : 'sfx/tick_soft.wav'));
    } catch (_) {}
  }

  Future<void> _playSlowDemo() async {
    setState(() => _isDemoPlaying = true);
    await _demoAnim.forward(from: 0);
    if (!mounted) return;
    setState(() => _isDemoPlaying = false);
  }

  // ── Guide geometry ───────────────────────────────────────────────────

  List<Offset> _resampleStrokes(List<LetterStroke> strokes) {
    final out = <Offset>[];
    for (final stroke in strokes) {
      if (stroke.points.length < 2) continue;
      final pts = stroke.points.map((p) => Offset(p.x, p.y)).toList();

      // Build a smooth Catmull-Rom cubic spline path through the stroke points
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      if (pts.length == 2) {
        path.lineTo(pts[1].dx, pts[1].dy);
      } else {
        for (int i = 0; i < pts.length - 1; i++) {
          final p0 = i == 0 ? pts[0] : pts[i - 1];
          final p1 = pts[i];
          final p2 = pts[i + 1];
          final p3 = i + 2 < pts.length ? pts[i + 2] : p2;

          final cp1 =
          Offset(p1.dx + (p2.dx - p0.dx) / 6, p1.dy + (p2.dy - p0.dy) / 6);
          final cp2 =
          Offset(p2.dx - (p3.dx - p1.dx) / 6, p2.dy - (p3.dy - p1.dy) / 6);

          path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
        }
      }

      // Extract points spaced evenly along the smooth curve's ACTUAL
      // length, not a fixed count per stroke — otherwise a short stroke
      // (e.g. a crossbar) ends up with the same point density as a much
      // longer one (e.g. a diagonal leg), which is what caused Dots mode
      // to look clumped on short strokes and sparse/disconnected on long
      // ones. This set is deliberately DENSE (~11px spacing) because it
      // now doubles as: (a) the Full-mode guide — a near-continuous trail
      // of small dots, the max-support tier for younger kids — and (b)
      // the reference used for grading in every mode. Dots mode renders a
      // sparser SUBSET of these same points (see `_SandTracePainter`)
      // rather than a separately-generated set, so the two visual modes
      // always agree on where the "real" letter is.
      // Stroke data is normalized to 0..1, so spacing must be too
      // (11px on a ~400px canvas).
      const double targetSpacing = 11.0 / 400.0;
      final metrics = path.computeMetrics().toList();
      for (final metric in metrics) {
        if (metric.length == 0) continue;
        final samples = max(2, (metric.length / targetSpacing).round());
        final step = metric.length / samples;
        for (double d = 0; d <= metric.length; d += step) {
          final tangent = metric.getTangentForOffset(d);
          if (tangent != null) {
            out.add(tangent.position);
          }
        }
      }
    }
    return out;
  }

  double _guideOpacity() {
    if (_activeLevel == 1) return 1.0;
    if (_showFullGuideOverride) return 1.0;
    return (1.0 - _overallStreak * 0.12).clamp(0.22, 1.0);
  }

  // ── Gesture handling ─────────────────────────────────────────────────

  void _onPanStart(DragStartDetails d, Size canvasSize) {
    if (_isEvaluating || _isDemoPlaying) return;
    _autoSubmitTimer?.cancel();
    _currentStrokePoints.clear();
    _addPoint(d.localPosition, canvasSize);
  }

  void _onPanUpdate(DragUpdateDetails d, Size canvasSize) {
    if (_isEvaluating || _isDemoPlaying) return;
    _addPoint(d.localPosition, canvasSize);
  }

  void _addPoint(Offset local, Size canvasSize) {
    if (_guideSamples.isEmpty) return;

    final norm = Offset(
      (local.dx / canvasSize.width).clamp(0.0, 1.0),
      (local.dy / canvasSize.height).clamp(0.0, 1.0),
    );

    // Only add if moving
    if (_currentStrokePoints.isEmpty ||
        (norm - _currentStrokePoints.last).distance > 0.01) {
      setState(() => _currentStrokePoints.add(norm));
    }

    // Light haptic tick whenever the finger is genuinely near the guide —
    // "conducive to writing acquisition" per the design doc's research
    // grounding, standing in for the missing physical texture.
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastHapticMs > 80) {
      for (final g in _guideSamples) {
        if ((g - norm).distance < _tolerance * 0.6) {
          HapticFeedback.selectionClick();
          _lastHapticMs = nowMs;
          break;
        }
      }
    }
  }

  void _onPanEnd(DragEndDetails d) {
    if (_isEvaluating || _isDemoPlaying) return;
    if (_currentStrokePoints.isNotEmpty) {
      _completedTrailStrokes.add(List.of(_currentStrokePoints));
      _currentStrokePoints.clear();
      setState(() {});
    }

    // In blank mode we don't have stroke limits, so wait 1.5s for them to finish
    // If the letter has more strokes than the child has drawn so far, give
    // them time to reposition for the next stroke (E, F, H, A, T...).
    final expectedStrokes = _units[_unitIdx].cells[_cellIdx].strokes.length;
    final moreStrokesExpected = _completedTrailStrokes.length < expectedStrokes;
    final delay = (_scaffoldMode == TraceScaffoldMode.blank ||
        moreStrokesExpected)
        ? 1500
        : 600;

    // Debounce: give the child a beat in case they lift between strokes of
    // a multi-stroke letter, then auto-evaluate.
    _autoSubmitTimer?.cancel();
    _autoSubmitTimer = Timer(Duration(milliseconds: delay), _evaluateAttempt);
  }

  // Bumped whenever the child leaves the play screen so any in-flight
  // evaluation knows to stop.
  int _evalEpoch = 0;

  void _backFromPlay() {
    _autoSubmitTimer?.cancel();
    _evalEpoch++;
    setState(() {
      _isEvaluating = false;
      _screen = _isPracticeMode ? 4 : 1;
    });
  }

  Future<void> _evaluateAttempt() async {
    if (!mounted) return;
    if (_completedTrailStrokes.isEmpty || _guideSamples.isEmpty) return;
    final epoch = _evalEpoch;

    setState(() => _isEvaluating = true);

    final allDrawn = _completedTrailStrokes.expand((s) => s).toList();

    // Tolerance = how close a point must be to "count" as near the guide.
    // Blank mode gets a *little* extra room for natural hand wobble since
    // there's no guide to follow, but nowhere near the old 2.5x — that
    // made the whole check nearly meaningless.
    final tolerance = switch (_scaffoldMode) {
      TraceScaffoldMode.blank => _tolerance * 1.35,
      TraceScaffoldMode.dots => _tolerance * 1.15,
      TraceScaffoldMode.full => _tolerance,
    };

    // RECALL — how much of the correct letter did they actually cover?
    // (catches "only traced half of it")
    var guideCovered = 0;
    for (final g in _guideSamples) {
      if (allDrawn.any((p) => (p - g).distance < tolerance)) guideCovered++;
    }
    final recall = guideCovered / _guideSamples.length;

    // PRECISION — how much of what they drew actually falls near the
    // correct letter? This is the check that was missing entirely, and
    // it's the one that catches both scribbling everywhere AND drawing a
    // DIFFERENT letter that happens to pass through some of the same
    // on-screen area (e.g. N vs S, or a scribble that loops back over
    // itself) — a wrong shape almost always wanders outside the correct
    // letter's tolerance band somewhere, but recall alone never looks at
    // the child's own path to notice that.
    var onTarget = 0;
    for (final p in allDrawn) {
      if (_guideSamples.any((g) => (p - g).distance < tolerance)) onTarget++;
    }
    final precision = allDrawn.isEmpty ? 0.0 : onTarget / allDrawn.length;

    // START POINT — does their first stroke begin near where the correct
    // letter actually starts? The single most important check for
    // catching reversals (b/d, p/q, m/w, n/u) and for telling apart two
    // letters that share a lot of the same drawing area — a wrong letter
    // is very often started from a different point entirely.
    final startPoint = _completedTrailStrokes.first.first;
    final startOk =
        (startPoint - _guideSamples.first).distance < tolerance * 2.2;

    // Blank/Test mode is the real recall check, so it should NOT be more
    // lenient than Full/Dots on coverage — only the point-distance
    // tolerance gets a small bump for natural wobble (above). Loosening
    // the pass threshold instead (the old 0.4x) is what let almost
    // anything through.
    //
    // requiredRecall/requiredPrecision are deliberately generous: the
    // goal is "did they draw roughly the right SHAPE," not "did they
    // touch literally every guide dot." A correct trace with a few gaps
    // (skipped a dot, cut a corner slightly) should still pass — it's
    // the combination of low recall AND low precision AND a wrong start
    // point that flags an actually different letter or a scribble.
    final requiredRecall = _coverageThreshold;
    final requiredPrecision = 0.45;

    final passed = recall >= requiredRecall &&
        precision >= requiredPrecision &&
        startOk;

    _cellStopwatch.stop();
    final unit = _units[_unitIdx];
    _cellAttempts++;
    final attemptCap = unit.requiresMasteryGate ? 8 : 4;

    if (_isPracticeMode) {
      ActivityRunLog.attempt(
        _practiceRunId,
        skillTag: unit.skillTagForLog,
        target: unit.displayLabel,
        answer: '',
        correct: passed,
        responseTimeMs: _cellStopwatch.elapsedMilliseconds,
        usedHint: _usedHintThisCell,
      );
    }
    await LetterTraceStorageService.logAttempt(
      sessionId: _sessionId,
      wordId: unit.logWordId,
      skillTag: unit.skillTagForLog,
      targetText: unit.displayLabel,
      wasCorrect: passed,
      usedHint: _usedHintThisCell,
      responseTimeMs: _cellStopwatch.elapsedMilliseconds,
    );
    if (!mounted || epoch != _evalEpoch) return;

    if (passed) {
      context.read<CompanionController>().reportCorrectAnswer();
      await _playChime(success: true);
      if (!mounted || epoch != _evalEpoch) return;
      _overallStreak++;
      if (unit.requiresMasteryGate) {
        _cellStreak++;
        _missStreak = 0;
        _showFullGuideOverride = false;
        if (_cellStreak >= 3) {
          _advance(unitSucceeded: true);
          return;
        }
        // Safety valve: a child who keeps succeeding but never strings 3
        // in a row (streak keeps getting broken by an occasional miss
        // elsewhere in the loop) shouldn't be stuck here forever either.
        if (_cellAttempts >= attemptCap) {
          _unitFailed = true;
          _advance(unitSucceeded: false);
          return;
        }
        setState(() {
          _feedbackMessage = 'Great! ${3 - _cellStreak} more to master it ✨';
          _isEvaluating = false;
        });
        _resetStrokeCanvas();
      } else {
        _advance(unitSucceeded: true);
        return;
      }
    } else {
      context.read<CompanionController>().reportWrongAnswer();
      await _playChime(success: false);
      if (!mounted || epoch != _evalEpoch) return;
      _overallStreak = 0;
      _cellStreak = 0;
      _missStreak++;

      if (_cellAttempts >= attemptCap) {
        _unitFailed = true;
        setState(() => _isEvaluating = false);
        _advance(unitSucceeded: false);
        return;
      }

      _showFullGuideOverride = _missStreak <= 2;

      // Quest mode: a child struggling at the current fade tier gets
      // bumped up a support level for the retry (never down) — the fade
      // schedule resumes on the NEXT item, this cell just gets easier.
      if (!_isPracticeMode) {
        final baseMode = _questScaffoldForCurrentUnit();
        final boostSteps = _missStreak >= 2 ? 2 : 1;
        _scaffoldMode = _addSupport(baseMode, boostSteps);
      }

      if (_missStreak == 3) {
        _usedHintThisCell = true;
        await _playSlowDemo();
        if (!mounted || epoch != _evalEpoch) return;
      }
      setState(() {
        _feedbackMessage = "Let's try that again!";
        _isEvaluating = false;
      });
      _resetStrokeCanvas();
    }
  }

  void _resetStrokeCanvas() {
    _completedTrailStrokes.clear();
    _currentStrokePoints.clear();
    setState(() {});
  }

  void _advance({required bool unitSucceeded}) {
    final unit = _units[_unitIdx];
    final isLastCell = _cellIdx == unit.cells.length - 1;

    if (isLastCell) {
      _categoryTotal[unit.scoreCategory] =
          (_categoryTotal[unit.scoreCategory] ?? 0) + 1;
      if (!_unitFailed) {
        _categoryCorrect[unit.scoreCategory] =
            (_categoryCorrect[unit.scoreCategory] ?? 0) + 1;
      }
      // Reset the failure flag only when moving to a NEW unit (word), so a
      // failed letter still counts against its word.
      _unitFailed = false;
      if (_unitIdx + 1 >= _units.length) {
        // Last item: don't advance past the end (the play screen would
        // rebuild with an out-of-range index). Keep _isEvaluating true so
        // the child can't draw while the session saves.
        _cellStreak = 0;
        _missStreak = 0;
        _cellAttempts = 0;
        _usedHintThisCell = false;
        _showFullGuideOverride = false;
        if (!mounted) return;
        _finishSession();
        return;
      }
      _unitIdx++;
      _cellIdx = 0;
    } else {
      _cellIdx++;
    }

    _cellStreak = 0;
    _missStreak = 0;
    _cellAttempts = 0;
    _usedHintThisCell = false;
    // A brand-new cell shows the guide at whatever the session's current
    // fade level is (full on Level 1, progressively fainter on 2/3 as
    // `_overallStreak` grows) — the "back to full opacity" override is
    // reserved for the miss-recovery path only, set in `_evaluateAttempt`.
    _showFullGuideOverride = false;

    if (!mounted) return;
    setState(() => _isEvaluating = false);

    _prepareCurrentCell();
  }

  // ═══════════════════════════════════════════════════════════════════
  // UI
  // ═══════════════════════════════════════════════════════════════════

  bool get _questRoundInProgress =>
      _screen == 2 &&
      !_isPracticeMode &&
      !_loadingUnits &&
      _loadError == null &&
      _units.isNotEmpty &&
      _unitIdx < _units.length;

  Future<void> _handleBack() async {
    switch (_screen) {
      case 0:
        Navigator.of(context).pop();
        return;
      case 1:
        _backToLobby();
        return;
      case 3:
        if (_isPracticeMode) {
          setState(() => _screen = 4);
        } else {
          _backToLobby();
        }
        return;
      case 4:
        setState(() => _screen = 0);
        return;
    }

    // Screen 2 (play).
    // Last item answered, session is being saved: ignore for a moment.
    if (!_loadingUnits &&
        _loadError == null &&
        _units.isNotEmpty &&
        _unitIdx >= _units.length) {
      return;
    }
    if (!_questRoundInProgress) {
      _backFromPlay();
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave game?',
      message: 'Your progress in this round will be lost.',
      confirmLabel: 'Leave',
      cancelLabel: 'Keep playing',
    );
    if (leave && mounted) _backFromPlay();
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
      backgroundColor: const Color(0xFFFBF6EA),
      body: SafeArea(
        child: switch (_screen) {
          1 => _buildLevelSelectScreen(),
          2 => _buildPlayScreen(),
          3 => _buildResultsScreen(),
          4 => _buildPracticeGridScreen(),
          _ => _buildMainLobbyScreen(),
        },
      ),
    );
  }

  // ── Main Lobby ───────────────────────────────────────────────────────

  Widget _buildMainLobbyScreen() {
    return Column(
      children: [
        _topBar('Letter Trace', onBack: () => Navigator.of(context).pop()),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _BigButton(
                        title: 'Practice A-B-C',
                        subtitle: 'Pick any letter to practice',
                        emoji: '🎨',
                        color: AppColors.dyslexicYellow,
                        onTap: () => setState(() => _screen = 4),
                      ),
                      const SizedBox(height: 24),
                      _BigButton(
                        title: 'Play Quests',
                        subtitle: 'Complete levels to unlock more',
                        emoji: '🚀',
                        color: _glow,
                        textColor: Colors.white,
                        onTap: () => setState(() => _screen = 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Practice Grid ────────────────────────────────────────────────────

  bool _showLowercaseGrid = false;

  Widget _buildPracticeGridScreen() {
    final letters = List.generate(
      26,
          (i) => String.fromCharCode((_showLowercaseGrid ? 97 : 65) + i),
    );

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFBF6EA), _sand1],
        ),
      ),
      child: Column(
        children: [
          _topBar('Practice', onBack: () => setState(() => _screen = 0)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('ABC',
                    style: AppTextStyles.h4.copyWith(
                        color: !_showLowercaseGrid
                            ? _ink
                            : _ink.withValues(alpha: 0.3))),
                Switch(
                  value: _showLowercaseGrid,
                  onChanged: (val) => setState(() => _showLowercaseGrid = val),
                  activeColor: _glow,
                ),
                Text('abc',
                    style: AppTextStyles.h4.copyWith(
                        color: _showLowercaseGrid
                            ? _ink
                            : _ink.withValues(alpha: 0.3))),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
              ),
              itemCount: letters.length,
              itemBuilder: (context, i) {
                return GestureDetector(
                  onTap: () => _startPracticeLetter(letters[i]),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFDF0),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: const Color(0xFFFFE5B4), width: 1.5),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 4,
                            offset: Offset(0, 2))
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(letters[i], style: AppTextStyles.h2),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startPracticeLetter(String char) async {
    _levelStartedAt = DateTime.now();
    // Practice must not log into the last quest's session.
    _sessionId = null;
    _practiceRunId = 'practice-${DateTime.now().microsecondsSinceEpoch}';
    ActivityRunLog.start(_practiceRunId);
    setState(() {
      _loadingUnits = true;
      _loadError = null;
      _screen = 2; // play screen
      _isPracticeMode = true;
      _scaffoldMode = TraceScaffoldMode.full; // default to full trace
      _units = [];
      _cellStreak = 0;
      _missStreak = 0;
      _cellAttempts = 0;
      _unitFailed = false;
      _overallStreak = 0;
      _usedHintThisCell = false;
      _categoryCorrect.clear();
      _categoryTotal.clear();
    });

    try {
      final shapeMap = await LetterTraceStorageService.fetchLetterShapeMap();
      final letterStrokes = shapeMap[char] ?? const [];

      if (letterStrokes.isEmpty) {
        setState(() {
          _loadingUnits = false;
          _loadError = "No shape data available for '$char' yet.";
        });
        return;
      }

      // Create a dummy unit for practice
      final cell = _Cell(
        char: char,
        strokes: letterStrokes,
        audioUrl: null, // Could fetch real audio if needed
        heldAudioUrl: null,
        isElongatable: false,
        playAudio: false,
      );

      final unit = _ScoreUnit(
        logWordId: 'practice_$char',
        skillTagForLog: 'practice',
        scoreCategory: 'practice',
        displayLabel: char,
        parentSentenceLabel: '',
        cells: [cell],
      );

      if (!mounted) return;
      setState(() {
        _units = [unit];
        _unitIdx = 0;
        _cellIdx = 0;
        _loadingUnits = false;
      });
      _prepareCurrentCell(playIntro: false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingUnits = false;
        _loadError = e.toString();
      });
    }
  }

  Widget _topBar(String title,
      {required VoidCallback onBack, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: onBack,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 6,
                      offset: Offset(0, 2))
                ],
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded,
                  size: 18, color: _ink),
            ),
          ),
          Expanded(
            child: Text(title,
                textAlign: TextAlign.center,
                style: AppTextStyles.h4.copyWith(color: _ink)),
          ),
          trailing ?? const SizedBox(width: 34),
        ],
      ),
    );
  }

  // ── Level select ─────────────────────────────────────────────────────

  Widget _buildLevelSelectScreen() {
    if (_loadingProgress) {
      return const Center(child: CircularProgressIndicator(color: _glow));
    }
    final levels = [
      (1, 'Level 1', 'Capital letters & first words', '✏️'),
      (2, 'Level 2', 'Lowercase, tricky pairs & words', '🖊️'),
      (3, 'Level 3', 'Joining letters & sentences', '📝'),
    ];
    return Column(
      children: [
        _topBar('Letter Trace', onBack: _backToLobby),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Text(
                'Trace with your finger and say the sound out loud!',
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(color: _ink),
              ),
              const SizedBox(height: 24),
              for (final (num, title, subtitle, emoji) in levels) ...[
                _LevelCard(
                  levelNumber: num,
                  title: title,
                  subtitle: subtitle,
                  emoji: emoji,
                  unlocked: num <= _unlockedLevel,
                  onTap: num <= _unlockedLevel ? () => _startLevel(num) : null,
                ),
                const SizedBox(height: 16),
              ],
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.dyslexicYellow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  "This app is a great supplement — real pencil-and-paper practice matters too! 📝",
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodySmall.copyWith(color: _ink),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Beach & Ocean UI Helpers ─────────────────────────────────────────

  Widget _buildHighlightedWord(String word, String targetChar) {
    // Defensive: guard against any mismatch between `word` and
    // `targetChar` lengths so this can never throw a RangeError from a
    // substring() call with an out-of-bounds end index — generalized to
    // targetLower's actual length instead of assuming it's always 1
    // character, and every substring bound is clamped to word.length.
    if (word.isEmpty || targetChar.isEmpty) {
      return Text(word,
          style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Color(0xFF3E3226)));
    }

    final targetLower = targetChar.toLowerCase();
    final index = word.toLowerCase().indexOf(targetLower);
    final matchEnd = index + targetLower.length;

    if (index == -1 || matchEnd > word.length) {
      return Text(word,
          style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Color(0xFF3E3226)));
    }

    final before = word.substring(0, index);
    final matched = word.substring(index, matchEnd);
    final after = matchEnd < word.length ? word.substring(matchEnd) : '';

    return RichText(
      textAlign: TextAlign.center,
      text: TextSpan(
        style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF3E3226),
            fontWeight: FontWeight.bold),
        children: [
          if (before.isNotEmpty) TextSpan(text: before),
          TextSpan(
            text: matched,
            style: const TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.w900,
              fontSize: 15,
            ),
          ),
          if (after.isNotEmpty) TextSpan(text: after),
        ],
      ),
    );
  }

  Widget _buildFlashcard(String word, String emoji, String targetChar) {
    return Container(
      width: 82,
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF0),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: Color(0x1F000000), blurRadius: 6, offset: Offset(0, 3))
        ],
        border: Border.all(color: const Color(0xFFFFE5B4), width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 32)),
          const SizedBox(height: 2),
          _buildHighlightedWord(word, targetChar),
        ],
      ),
    );
  }

  Widget _buildWoodenTargetCard(String targetChar) {
    return Container(
      width: 76,
      height: 110,
      decoration: BoxDecoration(
        color: const Color(0xFF8B5A2B),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
              color: Color(0x29000000), blurRadius: 8, offset: Offset(0, 4))
        ],
        border: Border.all(color: const Color(0xFF5D3A1A), width: 2.5),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.65),
                  blurRadius: 20,
                  spreadRadius: 8,
                )
              ],
            ),
          ),
          Text(
            targetChar,
            style: const TextStyle(
              fontSize: 46,
              fontWeight: FontWeight.w900,
              color: Color(0xFFFFF5CC),
              shadows: [
                Shadow(
                    color: Color(0xFF5C2C06),
                    offset: Offset(2, 2),
                    blurRadius: 3),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMasteryDotsInline() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        final filled = i < _cellStreak;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? const Color(0xFF00ACC1) : Colors.transparent,
            border: Border.all(color: const Color(0xFF00838F), width: 1.5),
          ),
        );
      }),
    );
  }

  /// A row of footprints across the level's scored units — filled/glowing
  /// for done/current, faint for not-reached yet, colour-coded by which
  /// scaffold tier that item falls in (see `_questScaffoldForCurrentUnit`).
  /// Purely visual — a lightweight "here's the beach you're walking down"
  /// progress trail rather than a plain "3 / 10" counter.
  Widget _buildQuestFootprintTrail() {
    if (_isPracticeMode || _units.length < 2) return const SizedBox.shrink();
    return SizedBox(
      height: 22,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _units.length,
        itemBuilder: (context, i) {
          final frac = i / _units.length;
          final tierColor = frac < 0.4
              ? const Color(0xFF00838F) // full-support tier
              : frac < 0.7
              ? const Color(0xFFEF9B3D) // dots tier
              : const Color(0xFFD5573B); // blank/test tier
          final done = i < _unitIdx;
          final current = i == _unitIdx;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Container(
              width: current ? 14 : 10,
              height: current ? 14 : 10,
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done || current
                    ? tierColor
                    : tierColor.withValues(alpha: 0.25),
                boxShadow: current
                    ? [
                  BoxShadow(
                      color: tierColor.withValues(alpha: 0.6),
                      blurRadius: 8,
                      spreadRadius: 1)
                ]
                    : null,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOceanTopBar(String title, {required VoidCallback onBack}) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0288D1), Color(0xFF26C6DA), Color(0xFF80DEEA)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onBack,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFF8E7),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 6,
                          offset: Offset(0, 2))
                    ],
                  ),
                  child: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 18, color: Color(0xFF3E3226)),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F7FA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('Letter Trace',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: Color(0xFF006064))),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF004D40)),
                ),
              ),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFD7CCC8),
                  borderRadius: BorderRadius.circular(10),
                  border:
                  Border.all(color: const Color(0xFF8D6E63), width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${_unitIdx + 1} / ${_units.length}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: Color(0xFF3E3226))),
                    const SizedBox(width: 6),
                    _buildMasteryDotsInline(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isPracticeMode)
            _buildScaffoldToggle()
          else ...[
            _buildScaffoldToggle(interactive: false),
            const SizedBox(height: 6),
            _buildQuestFootprintTrail(),
          ],
        ],
      ),
    );
  }

  Widget _buildBeachPlayStage(_ScoreUnit unit, _Cell cell) {
    final cards = _kPracticeFlashcards[cell.char] ??
        [
          _PracticeFlashcard('${cell.char}item', '⭐️'),
          _PracticeFlashcard('${cell.char}word', '✨'),
          _PracticeFlashcard('${cell.char}object', '🌟'),
        ];

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF2DFAD),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final availableHeight = constraints.maxHeight;

        // Reserve space for the fixed-width side columns FIRST, then size
        // the canvas from whatever's left. Previously canvasSide was
        // computed independently of the side columns' widths, so on
        // narrower phones the three columns combined could exceed the
        // screen width and overflow (the "RIGHT OVERFLOWED BY n PIXELS"
        // hazard stripe). Wrapping the side columns in Flexible below is
        // a second safety net even if this estimate is slightly off.
        const double sideColumnWidth = 80.0; // wooden card / flashcard col
        const double horizontalChrome = 10 * 2 + 8 * 2; // padding + gaps
        final reserved = sideColumnWidth * 2 + horizontalChrome;
        final canvasSide = min(
          max(120.0, availableWidth - reserved),
          availableHeight * 0.85,
        );

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _BeachDecorationPainter(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildWoodenTargetCard(cell.char),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTraceCanvas(cell, canvasSide),
                      if (!_isPracticeMode &&
                          _scaffoldMode != TraceScaffoldMode.full) ...[
                        const SizedBox(height: 10),
                        _buildMoreHelpButton(),
                      ],
                    ],
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final card in cards)
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              _playCellAudio(cell);
                            },
                            child: _buildFlashcard(
                                card.word, card.emoji, cell.char),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildMoreHelpButton() {
    return GestureDetector(
      onTap: _requestMoreHelp,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE0D3B0)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 2))
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🐚', style: TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
            Text('I need more help',
                style: AppTextStyles.bodySmall.copyWith(color: _ink)),
          ],
        ),
      ),
    );
  }

  // ── Play screen ──────────────────────────────────────────────────────

  Widget _buildPlayScreen() {
    if (_loadingUnits) {
      return const Center(child: CircularProgressIndicator(color: _glow));
    }
    if (_loadError != null) {
      return Column(
        children: [
          _topBar('Letter Trace',
              onBack: _backFromPlay),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.wifi_off_rounded, size: 40, color: _ink),
                    const SizedBox(height: 12),
                    Text(
                      "Couldn't load this level. Check your connection and try again.",
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _loadError!,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodySmall
                          .copyWith(color: _ink.withOpacity(0.5)),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => _startLevel(_activeLevel),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (_units.isEmpty) {
      return Column(
        children: [
          _topBar('Letter Trace',
              onBack: _backFromPlay),
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  "This level's content isn't ready yet — check back soon!",
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body,
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_unitIdx >= _units.length) {
      return const Center(child: CircularProgressIndicator(color: _glow));
    }
    final unit = _units[_unitIdx];
    final cell = unit.cells[_cellIdx];

    // Both Practice Mode and regular Quest play now share the same
    // beach/ocean staging — see design note at the top of the file.
    return Column(
      children: [
        _buildOceanTopBar(
          _isPracticeMode ? 'Practice Mode' : 'Level $_activeLevel',
          onBack: _handleBack,
        ),
        if (unit.parentSentenceLabel.isNotEmpty) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              unit.parentSentenceLabel,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall
                  .copyWith(color: _ink.withOpacity(0.55)),
            ),
          ),
        ],
        if (unit.cells.length > 1) ...[
          const SizedBox(height: 6),
          _buildWordProgressRow(unit),
        ],
        Expanded(
          child: Stack(
            children: [
              _buildBeachPlayStage(unit, cell),
              if (unit.mirrorDistractor != null)
                Positioned(
                  left: 12,
                  top: 12,
                  child: _buildMirrorDistractor(unit.mirrorDistractor!, 64),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: Center(
            child: AnimatedOpacity(
              opacity: _feedbackMessage != null ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Text(_feedbackMessage ?? '',
                  style: AppTextStyles.bodySmall.copyWith(color: _ink)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScaffoldToggle({bool interactive = true}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Opacity(
        opacity: interactive ? 1.0 : 0.85,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 4,
                  offset: Offset(0, 2))
            ],
          ),
          padding: const EdgeInsets.all(6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _ScaffoldModeButton(
                title: 'Full',
                icon: Icons.edit_rounded,
                isSelected: _scaffoldMode == TraceScaffoldMode.full,
                onTap: !interactive
                    ? null
                    : () => setState(() {
                  _scaffoldMode = TraceScaffoldMode.full;
                  _prepareCurrentCell();
                }),
              ),
              _ScaffoldModeButton(
                title: 'Dots',
                icon: Icons.grain_rounded,
                isSelected: _scaffoldMode == TraceScaffoldMode.dots,
                onTap: !interactive
                    ? null
                    : () => setState(() {
                  _scaffoldMode = TraceScaffoldMode.dots;
                  _prepareCurrentCell();
                }),
              ),
              _ScaffoldModeButton(
                title: 'Blank',
                icon: Icons.check_box_outline_blank_rounded,
                isSelected: _scaffoldMode == TraceScaffoldMode.blank,
                onTap: !interactive
                    ? null
                    : () => setState(() {
                  _scaffoldMode = TraceScaffoldMode.blank;
                  _prepareCurrentCell();
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWordProgressRow(_ScoreUnit unit) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        children: List.generate(unit.cells.length, (i) {
          final done = i < _cellIdx;
          final active = i == _cellIdx;
          return Container(
            width: 34,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? _glowSoft.withOpacity(0.25) : Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: active ? _glow : const Color(0xFFE0D3B0),
                  width: active ? 2 : 1),
            ),
            child: Text(
              done || active ? unit.cells[i].char : '_',
              style: AppTextStyles.h4.copyWith(color: _ink),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildMirrorDistractor(LetterTraceContent mirror, double size) {
    // Static, greyed-out, never interactive — a visual "here's the one
    // that's easy to mix this up with," not a second answer to pick.
    return Opacity(
      opacity: 0.35,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE0D3B0)),
        ),
        child: Text(LetterTraceStorageService.bareLetter(mirror.text),
            style: TextStyle(
                fontSize: size * 0.5,
                color: _ink,
                fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _buildTraceCanvas(_Cell cell, double side) {
    return GestureDetector(
      onPanStart: (d) => _onPanStart(d, Size(side, side)),
      onPanUpdate: (d) => _onPanUpdate(d, Size(side, side)),
      onPanEnd: _onPanEnd,
      child: Container(
        width: side,
        height: side,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF8D6E43), width: 6),
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1F000000), blurRadius: 14, offset: Offset(0, 6))
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: AnimatedBuilder(
          animation: _demoAnim,
          builder: (context, _) {
            return CustomPaint(
              painter: _SandTracePainter(
                guideSamples: _guideSamples,
                guideOpacity: _guideOpacity(),
                completedStrokes: _completedTrailStrokes,
                liveStroke: _currentStrokePoints,
                demoProgress: _isDemoPlaying ? _demoAnim.value : null,
                sand1: _sand1,
                sand2: _sand2,
                glow: _glow,
                scaffoldMode: _scaffoldMode,
              ),
              size: Size(side, side),
            );
          },
        ),
      ),
    );
  }

  // ── Results ──────────────────────────────────────────────────────────

  Widget _buildResultsScreen() {
    if (_isPracticeMode) {
      final practicedChar =
      _units.isNotEmpty ? _units.first.displayLabel : 'Letter';
      return Column(
        children: [
          _topBar('Practice Results',
              onBack: () => setState(() => _screen = 4)),
          Expanded(
            child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('🎉', style: TextStyle(fontSize: 64)),
                  const SizedBox(height: 12),
                  Text(
                    'You Mastered \'$practicedChar\'!',
                    style: AppTextStyles.h2.copyWith(color: _ink),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Great job tracing $practicedChar 3 times in a row!',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body
                        .copyWith(color: _ink.withValues(alpha: 0.8)),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton.icon(
                    onPressed: () => _startPracticeLetter(practicedChar),
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text('Practice \'$practicedChar\' Again',
                        style:
                        AppTextStyles.button.copyWith(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _glow,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _screen = 4),
                    icon: const Icon(Icons.grid_view_rounded, color: _ink),
                    label: Text('Choose Another Letter',
                        style: AppTextStyles.button.copyWith(color: _ink)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 14),
                      side: const BorderSide(color: _ink, width: 1.5),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ActivityResultReport(
                    key: ValueKey(_practiceRunId),
                    sessionId: _practiceRunId,
                    activityName: 'Letter Trace Practice',
                    startedAt: _levelStartedAt,
                  ),
                ],
              ),
            ),
            ),
          ),
        ],
      );
    }

    final thresholds =
        LetterTraceStorageService.categoryPassThresholds[_activeLevel] ?? {};
    var allPassed = true;
    final rows = <Widget>[];
    for (final entry in thresholds.entries) {
      final correct = _categoryCorrect[entry.key] ?? 0;
      final total = _categoryTotal[entry.key] ?? 0;
      final passed = total > 0 && correct / total >= entry.value;
      if (!passed) allPassed = false;
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(passed ? Icons.check_circle_rounded : Icons.circle_outlined,
                color:
                passed ? const Color(0xFF7BAE7F) : const Color(0xFFCBBB8C),
                size: 20),
            const SizedBox(width: 8),
            Expanded(
                child: Text(_categoryDisplayName(entry.key),
                    style: AppTextStyles.bodySmall.copyWith(color: _ink))),
            Text('$correct / $total',
                style: AppTextStyles.bodySmall.copyWith(color: _ink)),
          ],
        ),
      ));
    }

    return Column(
      children: [
        _topBar('Results', onBack: () => _backToLobby()),
        Expanded(
          child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(allPassed ? '🎉' : '💪',
                    style: const TextStyle(fontSize: 64)),
                const SizedBox(height: 12),
                Text(
                  allPassed ? 'Level Complete!' : 'Nice practice!',
                  style: AppTextStyles.h2.copyWith(color: _ink),
                ),
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16)),
                  child: Column(children: rows),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _backFromPlay,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _glow,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 32, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text('Continue',
                      style:
                      AppTextStyles.button.copyWith(color: Colors.white)),
                ),
                const SizedBox(height: 24),
                ActivityResultReport(
                  key: ValueKey(_sessionId),
                  sessionId: _sessionId,
                  activityName: 'Letter Trace',
                  levelNumber: _activeLevel,
                  startedAt: _levelStartedAt,
                ),
              ],
            ),
          ),
          ),
        ),
      ],
    );
  }

  String _categoryDisplayName(String key) {
    switch (key) {
      case 'capital_formation':
        return 'Capital letters';
      case 'word_bridge':
        return 'Word bridge';
      case 'lowercase_formation':
        return 'Lowercase letters';
      case 'tricky_pair':
        return 'Tricky pairs';
      case 'word_writing':
        return 'Word writing';
      case 'level3_letters':
        return 'Harder letters & joining';
      case 'sentence_writing':
        return 'Sentence writing';
      default:
        return key;
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════
// PAINTER
// ═══════════════════════════════════════════════════════════════════════

class _BeachDecorationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rand = Random(42);

    final grainPaint = Paint()
      ..color = const Color(0xFFE0C488).withValues(alpha: 0.4);
    for (int i = 0; i < 90; i++) {
      final x = rand.nextDouble() * size.width;
      final y = rand.nextDouble() * size.height;
      canvas.drawCircle(Offset(x, y), 1.2, grainPaint);
    }

    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    textPainter.text =
    const TextSpan(text: '🌿', style: TextStyle(fontSize: 34));
    textPainter.layout();
    textPainter.paint(canvas, const Offset(-8, -8));

    textPainter.text =
    const TextSpan(text: '🦀', style: TextStyle(fontSize: 38));
    textPainter.layout();
    textPainter.paint(canvas, Offset(size.width - 48, size.height - 48));

    textPainter.text =
    const TextSpan(text: '🐚', style: TextStyle(fontSize: 26));
    textPainter.layout();
    textPainter.paint(canvas, Offset(16, size.height - 38));

    textPainter.text =
    const TextSpan(text: '⭐️', style: TextStyle(fontSize: 22));
    textPainter.layout();
    textPainter.paint(canvas, Offset(size.width - 36, 12));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SandTracePainter extends CustomPainter {
  final List<Offset> guideSamples;
  final double guideOpacity;
  final List<List<Offset>> completedStrokes;
  final List<Offset> liveStroke;
  final double? demoProgress; // 0..1 while the slow "watch me" demo plays
  final Color sand1;
  final Color sand2;
  final Color glow;
  final TraceScaffoldMode scaffoldMode;

  _SandTracePainter({
    required this.guideSamples,
    required this.guideOpacity,
    required this.completedStrokes,
    required this.liveStroke,
    required this.demoProgress,
    required this.sand1,
    required this.sand2,
    required this.glow,
    this.scaffoldMode = TraceScaffoldMode.full,
  });

  Offset _denorm(Offset p, Size size) =>
      Offset(p.dx * size.width, p.dy * size.height);

  static const _sandLight = Color(0xFFF6EAC8);
  static const _sandDark = Color(0xFFC9AE72);
  static const _grooveFloor = Color(0xFFCDB07A);
  static const _grooveInner = Color(0xFFDCC58F);

  static Size? _grainSize;
  static List<Offset> _lightGrains = const [];
  static List<Offset> _darkGrains = const [];

  static void _buildGrains(Size size) {
    if (_grainSize == size) return;
    _grainSize = size;
    final rand = Random(7);
    final light = <Offset>[];
    final dark = <Offset>[];
    final count = (size.width * size.height / 90).round();
    for (var i = 0; i < count; i++) {
      final p = Offset(
          rand.nextDouble() * size.width, rand.nextDouble() * size.height);
      (rand.nextBool() ? light : dark).add(p);
    }
    _lightGrains = light;
    _darkGrains = dark;
  }

  Path _pathFor(List<Offset> pts, Size size, [Offset shift = Offset.zero]) {
    final path = Path();
    if (pts.isEmpty) return path;
    final first = _denorm(pts.first, size) + shift;
    path.moveTo(first.dx, first.dy);
    for (final p in pts.skip(1)) {
      final d = _denorm(p, size) + shift;
      path.lineTo(d.dx, d.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final grooveW = size.width * 0.085;
    final strokes = <List<Offset>>[
      ...completedStrokes,
      liveStroke,
    ].where((s) => s.length > 1).toList();

    // 1. Sand base + faint wind ripples
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEBD6A3), Color(0xFFDFC48C)],
        ).createShader(rect),
    );
    final ripple = Paint()
      ..color = _sandDark.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final step = size.width / 8;
    for (var y = size.height * 0.08; y < size.height; y += size.height * 0.11) {
      final path = Path()..moveTo(0, y);
      for (var i = 0; i < 8; i++) {
        final x = i * step;
        path.quadraticBezierTo(
            x + step / 2, y + (i.isEven ? 3 : -3), x + step, y);
      }
      canvas.drawPath(path, ripple);
    }

    // 2. Groove walls (shadow top-left, light bottom-right = pressed in)
    Paint wall(Color c, double blur) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = grooveW + 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    final shadow = wall(const Color(0xFF7A5A2B).withValues(alpha: 0.40), 2.5);
    final lit = wall(Colors.white.withValues(alpha: 0.45), 2.5);
    for (final s in strokes) {
      canvas.drawPath(_pathFor(s, size, const Offset(-2.5, -2.5)), shadow);
      canvas.drawPath(_pathFor(s, size, const Offset(2.5, 2.5)), lit);
    }

    // 3. Groove floor: darker damp sand with a lighter centre
    Paint floor(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final s in strokes) {
      final p = _pathFor(s, size);
      canvas.drawPath(p, floor(_grooveFloor, grooveW));
      canvas.drawPath(p, floor(_grooveInner, grooveW * 0.55));
    }

    // 4. Sand pushed up along both edges of the groove
    final bankLight = Paint()..color = _sandLight;
    final bankDark = Paint()..color = _sandDark;
    for (var si = 0; si < strokes.length; si++) {
      final pts = strokes[si];
      for (var i = 1; i < pts.length; i += 2) {
        final a = _denorm(pts[i - 1], size);
        final b = _denorm(pts[i], size);
        final dir = b - a;
        final len = dir.distance;
        if (len < 0.5) continue;
        final n = Offset(-dir.dy / len, dir.dx / len);
        final r = Random(si * 100003 + i);
        for (var k = 0; k < 3; k++) {
          final side = r.nextBool() ? 1.0 : -1.0;
          final off = grooveW * 0.5 + 1 + r.nextDouble() * 7;
          canvas.drawCircle(b + n * (side * off), 0.8 + r.nextDouble() * 1.3,
              r.nextBool() ? bankLight : bankDark);
        }
      }
    }

    // 5. Surface grain, with the grains removed inside the groove
    _buildGrains(size);
    canvas.saveLayer(rect, Paint());
    canvas.drawPoints(
        PointMode.points,
        _lightGrains,
        Paint()
          ..color = _sandLight.withValues(alpha: 0.8)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round);
    canvas.drawPoints(
        PointMode.points,
        _darkGrains,
        Paint()
          ..color = _sandDark.withValues(alpha: 0.55)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round);
    final clear = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = grooveW * 0.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final s in strokes) {
      canvas.drawPath(_pathFor(s, size), clear);
    }
    canvas.restore();

    // 5. Dotted guide path (drawn ON TOP of the sand, dimmed by session-fade)
    if (guideSamples.isNotEmpty && scaffoldMode != TraceScaffoldMode.blank) {
      if (scaffoldMode == TraceScaffoldMode.dots) {
        // High visibility connect-the-dots
        final dotPaint = Paint()
          ..color = const Color(0xFF2C1E11)
              .withValues(alpha: (0.85 * guideOpacity).clamp(0.3, 0.95))
          ..style = PaintingStyle.fill;

        final whiteOutlinePaint = Paint()
          ..color = Colors.white
              .withValues(alpha: (0.9 * guideOpacity).clamp(0.3, 0.95))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;

        // `guideSamples` is the dense ~11px-spaced set (same one used for
        // Full mode and for grading). Dots mode deliberately shows fewer,
        // bigger waypoint dots — a lighter support tier than Full — by
        // taking every 3rd point (~33px spacing) instead of drawing all
        // of them. Grading is unaffected: it always checks against the
        // full dense `guideSamples`, not whatever subset is on screen.
        for (var i = 0; i < guideSamples.length; i += 3) {
          final pt = _denorm(guideSamples[i], size);
          canvas.drawCircle(pt, 5.5, dotPaint);
          canvas.drawCircle(pt, 5.5, whiteOutlinePaint);
        }
        // Always include the very last point so the final waypoint isn't
        // dropped when the stroke count doesn't divide evenly by 3.
        if ((guideSamples.length - 1) % 3 != 0) {
          final pt = _denorm(guideSamples.last, size);
          canvas.drawCircle(pt, 5.5, dotPaint);
          canvas.drawCircle(pt, 5.5, whiteOutlinePaint);
        }
      } else {
        // Full mode: the dense trail — every point, small dots, so it
        // reads as "dots with more dots in between" — the max-support
        // tier for younger kids.
        final guidePaint = Paint()
          ..color = const Color(0xFF2C1E11)
              .withValues(alpha: (0.55 * guideOpacity).clamp(0.2, 0.8))
          ..style = PaintingStyle.fill;
        for (final s in guideSamples) {
          canvas.drawCircle(_denorm(s, size), 3.2, guidePaint);
        }
      }

      // Start-point marker — glowing cyan dot with white border
      final startPt = _denorm(guideSamples.first, size);
      final glowRing = Paint()
        ..color = const Color(0xFF2C8BB0).withValues(alpha: 0.35 * guideOpacity)
        ..style = PaintingStyle.fill;
      final startPaint = Paint()
        ..color = const Color(0xFF2C8BB0).withValues(alpha: 0.95 * guideOpacity)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(startPt, 11, glowRing);
      canvas.drawCircle(startPt, 6.5, startPaint);
      canvas.drawCircle(
          startPt,
          6.5,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8);
    }

    // Slow-motion demo dot, when active.
    if (demoProgress != null && guideSamples.isNotEmpty) {
      final idx = (demoProgress! * (guideSamples.length - 1))
          .round()
          .clamp(0, guideSamples.length - 1);
      final demoPaint = Paint()..color = const Color(0xFFF2994A);
      canvas.drawCircle(_denorm(guideSamples[idx], size), 9, demoPaint);
    }
  }

  void _drawTrail(Canvas canvas, List<Offset> pts, Size size, Paint paint) {
    if (pts.length < 2) return;
    final path = Path()
      ..moveTo(_denorm(pts.first, size).dx, _denorm(pts.first, size).dy);
    for (final p in pts.skip(1)) {
      final d = _denorm(p, size);
      path.lineTo(d.dx, d.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SandTracePainter oldDelegate) => true;
}

// ═══════════════════════════════════════════════════════════════════════
// LEVEL CARD (mirrors Sound Smash's, kept local to avoid a cross-game
// widget dependency)
// ═══════════════════════════════════════════════════════════════════════

class _ScaffoldModeButton extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isSelected;
  final VoidCallback? onTap;

  const _ScaffoldModeButton({
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF4F9FBF) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(icon,
                color: isSelected ? Colors.white : const Color(0xFF3E3226)),
            const SizedBox(height: 4),
            Text(title,
                style: AppTextStyles.bodySmall.copyWith(
                    color:
                    isSelected ? Colors.white : const Color(0xFF3E3226))),
          ],
        ),
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  final int levelNumber;
  final String title;
  final String subtitle;
  final String emoji;
  final bool unlocked;
  final VoidCallback? onTap;

  const _LevelCard({
    required this.levelNumber,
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
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 10,
                  offset: Offset(0, 4))
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                    color: AppColors.dyslexicYellow,
                    borderRadius: BorderRadius.circular(14)),
                alignment: Alignment.center,
                child: Text(emoji, style: const TextStyle(fontSize: 24)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTextStyles.h4),
                    Text(unlocked ? subtitle : 'Locked',
                        style: AppTextStyles.bodySmall),
                  ],
                ),
              ),
              if (unlocked) const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  final String title;
  final String subtitle;
  final String emoji;
  final Color color;
  final Color textColor;
  final VoidCallback onTap;

  const _BigButton({
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.color,
    this.textColor = _ink,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x29000000),
              blurRadius: 12,
              offset: Offset(0, 6),
            )
          ],
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 48)),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: AppTextStyles.h2.copyWith(color: textColor)),
                  const SizedBox(height: 4),
                  Text(subtitle,
                      style: AppTextStyles.body
                          .copyWith(color: textColor.withValues(alpha: 0.8))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}