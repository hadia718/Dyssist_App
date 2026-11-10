// lib/screens/child/star_catcher_screen.dart
//
// "Sight Word Flash / Star Catcher" — activity #10, built to the final
// design doc. It trains INSTANT recognition of high-frequency words that
// can't be sounded out (was, said, they), so everything here is about speed
// of recognition rather than decoding.
//
// Each of the 10 words in a round runs the same way:
//   1. the word flashes briefly, spoken at the same time, with its irregular
//      part marked by a small heart (the "a" in was doesn't say /a/);
//   2. the word disappears completely;
//   3. a moment later it falls as a star among decoys — tap it before it
//      reaches the bottom.
// Caught in time it sparkles into the jar; missed or too slow it fades and
// joins a practice pile that is replayed, untimed, at the end of the round.
//
// Input is TAP ONLY, deliberately: typing or speaking would add time that
// has nothing to do with recognition and would corrupt the very thing being
// measured.
//
// Timing tightens BETWEEN rounds, never within one, and only after sustained
// success — it eases back if the child starts struggling. The current speed
// is derived from the child's recent session scores rather than a new column
// (see _speedStepFrom).
//
// Words come from the shared `words`/`activity_words` tables — see
// supabase_scripts/sight_word_flash_seed.sql. The heart marking and decoys
// live in sight_word_data.dart, since the schema has nowhere for them.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/activity_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import '../../../services/word_audio_service.dart';
import '../../../widgets/level_path_widget.dart';
import '../../../widgets/success_modal.dart';
import 'sight_word_data.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../theme/app_theme.dart' show AppNav;
import '../../../widgets/activity_result_report.dart';

const List<String> _starAssets = [
  'assets/images/star_single.png',
  'assets/images/star_pair.png',
  'assets/images/star_trio.png',
];
const String _jarAsset = 'assets/images/star_jar.png';

enum _Phase { loading, levelSelect, playing, practice, levelDone }

/// What the play area is doing right now for the current word.
enum _Beat { flash, blank, falling, caught, missed }

/// One falling star.
class _Star {
  final String text;
  final bool isTarget;
  final double lane;
  final double wobble;
  bool taken = false;

  _Star(this.text, this.isTarget, this.lane, this.wobble);
}

class StarCatcherScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final VoidCallback? onComplete;

  const StarCatcherScreen({super.key, this.onBack, this.onComplete});

  @override
  State<StarCatcherScreen> createState() => _StarCatcherScreenState();
}

class _StarCatcherScreenState extends State<StarCatcherScreen>
    with TickerProviderStateMixin {
  static const String _activityCode = 'sight_word_flash';
  static const String _activityName = 'Sight Word Flash';
  static const String _activityDomain = 'sight_word_recognition';

  static const Duration _flashTime = Duration(milliseconds: 1400);
  static const Duration _blankTime = Duration(milliseconds: 1200);

  _Phase _phase = _Phase.loading;
  String? _error;

  String? _childId;
  String? _activityId;
  int _unlockedLevel = 1;

  int? _selectedLevel;
  List<BankWord> _words = [];
  int _index = 0;
  String? _sessionId;
  DateTime? _levelStartedAt;

  _Beat _beat = _Beat.flash;
  List<_Star> _stars = [];
  ConfusionType _confusion = ConfusionType.reversal;
  DateTime? _fellAt;

  /// Words missed on their timed attempt, replayed untimed at the end.
  final List<BankWord> _missed = [];

  /// Which positions in the round were missed, so the jar row can show a
  /// caught star as filled and a missed one as dimmed.
  final Set<int> _missedIndices = {};
  int _practiceIndex = 0;

  int _caughtCount = 0;

  /// 0 = the level's starting (most generous) window, 1 = its fastest.
  double _speed = 0;

  late final AnimationController _fall;
  Timer? _beatTimer;

  int _accuracyPercent = 0;
  bool _passed = false;
  bool _showSuccessModal = false;

  @override
  void initState() {
    super.initState();
    _fall = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && _beat == _Beat.falling) {
          _missWord(null);
        }
      });
    _init();
  }

  @override
  void dispose() {
    _beatTimer?.cancel();
    _fall.dispose();
    WordAudioService.stop();
    super.dispose();
  }

  // ── Load ──────────────────────────────────────────────────────

  Future<void> _init() async {
    try {
      final user = authService.currentUser;
      if (user == null) {
        setState(() {
          _error = 'Please log in to play.';
          _phase = _Phase.levelSelect;
          context.read<CompanionController>().updateScreenContext({
            'screen': 'star_catcher_level_select',// change per game
            'description': 'Child is choosing a level, no round started yet.',
          });
        });
        return;
      }

      final child = await supabase
          .from('children')
          .select('id, name')
          .eq('parent_id', user.id)
          .maybeSingle();

      final activityId = await ActivityService.ensureActivityRegistered(
        code: _activityCode,
        name: _activityName,
        domain: _activityDomain,
      );

      int unlocked = 1;
      if (child != null) {
        unlocked = await ActivityService.getUnlockedLevel(
          childId: child['id'] as String,
          activityId: activityId,
        );
      }

      if (!mounted) return;
      setState(() {
        _childId = child?['id'] as String?;
        _activityId = activityId;
        _unlockedLevel = unlocked;
        _error = child == null
            ? 'No child profile found for this account yet.'
            : null;
        _phase = _Phase.levelSelect;
        context.read<CompanionController>().updateScreenContext({
          'screen': 'star_catcher_level_select',// change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load Star Catcher: $e';
        _phase = _Phase.levelSelect;
        context.read<CompanionController>().updateScreenContext({
          'screen': 'star_catcher_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    }
  }

  // ── Speed ─────────────────────────────────────────────────────

  /// How far along the speed range the child should start, from their recent
  /// scores at this level. Sustained success tightens the window; a poor
  /// round eases it back. Derived from session history rather than a stored
  /// column, so it needs no schema change.
  double _speedStepFrom(List<int> recentAccuracies) {
    if (recentAccuracies.isEmpty) return 0;
    var step = 0.0;
    // Oldest first, so the walk mirrors how the child actually progressed.
    for (final a in recentAccuracies.reversed) {
      if (a >= 90) {
        step += 0.25;
      } else if (a >= 80) {
        step += 0.15;
      } else if (a < 60) {
        step -= 0.25; // struggling — give the time back
      }
    }
    return step.clamp(0.0, 1.0);
  }

  Duration get _window {
    final (start, fastest) =
    SightWordBank.windowFor(_selectedLevel ?? 1);
    final seconds = start + (fastest - start) * _speed;
    return Duration(milliseconds: (seconds * 1000).round());
  }

  // ── Round flow ────────────────────────────────────────────────

  BankWord get _word => _words[_index];
  SightWord? get _sight => SightWordBank.find(_word.text);

  Future<void> _startLevel(int level) async {
    _levelStartedAt = DateTime.now();
    if (level > _unlockedLevel || _childId == null || _activityId == null) {
      return;
    }

    final picked = await ActivityService.pickSessionWords(
      activityId: _activityId!,
      childId: _childId!,
      levelNumber: level,
      count: SightWordBank.roundLength,
    );

    if (picked.isEmpty) {
      if (!mounted) return;
      setState(() => _error = 'No words are set up for Level $level yet — '
          'ask an adult to run the word bank setup.');
      return;
    }

    final recent = await ActivityService.recentAccuracies(
      childId: _childId!,
      activityId: _activityId!,
      levelNumber: level,
      limit: 6,
    );

    WordAudioService.prefetch(picked);

    final sessionId = await ActivityService.startSession(
      childId: _childId!,
      activityId: _activityId!,
      levelNumber: level,
      totalRounds: picked.length,
    );

    if (!mounted) return;
    setState(() {
      _selectedLevel = level;
      _words = picked;
      _index = 0;
      _caughtCount = 0;
      _missed.clear();
      _missedIndices.clear();
      _practiceIndex = 0;
      _sessionId = sessionId;
      _speed = _speedStepFrom(recent);
      _showSuccessModal = false;
      _phase = _Phase.playing;
    });
    // Audio comes from each word's OWN row in the shared bank, reached
    // through this activity's activity_words links — never borrowed from
    // another game. This log names the words and their source URLs so that
    // is verifiable rather than assumed.
    final withAudio = picked.where((w) => w.hasWordAudio).length;
    debugPrint('[StarCatcher] level $level, window ${_window.inMilliseconds}ms '
        '(speed ${_speed.toStringAsFixed(2)}), recent=$recent');
    debugPrint('[StarCatcher] ${picked.length} words, $withAudio with audio: '
        '${picked.map((w) => '${w.text}=${w.audioUrl ?? "NONE"}').join(' | ')}');
    _runWord();
  }

  /// Flash → blank → fall, for the current word.
  void _runWord() {
    _beatTimer?.cancel();
    _fall.reset();

    context.read<CompanionController>().updateScreenContext({
      'screen': 'star_catcher',
      'level': _selectedLevel,
      'word': _word.text,
      'wordNumber': _index + 1,
      'totalWords': _words.length,
    });

    // The confusion type rotates through the round, so no single kind of
    // difference can be relied on.
    _confusion = ConfusionType.values[_index % ConfusionType.values.length];

    setState(() {
      _beat = _Beat.flash;
      _stars = [];
    });
    if (_word.hasWordAudio) WordAudioService.play(_word.audioUrl);

    _beatTimer = Timer(_flashTime, () {
      if (!mounted) return;
      setState(() => _beat = _Beat.blank);
      _beatTimer = Timer(_blankTime, () {
        if (!mounted) return;
        _dropStars();
      });
    });
  }

  void _dropStars() {
    final sight = _sight;
    final count = SightWordBank.starsFor(_selectedLevel ?? 1);

    // Decoys of the round's current confusion type, topped up from the
    // word's other decoys if that type is short.
    final pool = <String>[
      ...?sight?.decoysFor(_confusion),
      ...?sight?.allDecoys,
    ];
    final decoys = <String>[];
    for (final d in pool) {
      if (decoys.length >= count - 1) break;
      if (d != _word.text && !decoys.contains(d)) decoys.add(d);
    }

    final lanes = List<double>.generate(count, (i) => (i + 0.5) / count)
      ..shuffle();
    final texts = [_word.text, ...decoys];
    final stars = <_Star>[];
    for (int i = 0; i < texts.length; i++) {
      stars.add(_Star(texts[i], i == 0, lanes[i], (i.isEven ? 1 : -1) * 0.5));
    }
    stars.shuffle();

    setState(() {
      _beat = _Beat.falling;
      _stars = stars;
      _fellAt = DateTime.now();
    });
    _fall
      ..duration = _window
      ..forward(from: 0);
  }

  void _tapStar(_Star star) {
    if (_beat != _Beat.falling || star.taken) return;
    if (star.isTarget) {
      _catchWord();
    } else {
      _missWord(star.text);
    }
  }

  void _catchWord() {
    _fall.stop();
    _beatTimer?.cancel();
    _caughtCount++;
    context.read<CompanionController>().reportCorrectAnswer();
    _log(caught: true, tapped: _word.text);
    setState(() => _beat = _Beat.caught);
    _beatTimer = Timer(const Duration(milliseconds: 900), _advance);
  }

  /// [tapped] is the decoy the child chose, or null when the star simply
  /// reached the bottom.
  void _missWord(String? tapped) {
    if (_beat != _Beat.falling) return;
    _fall.stop();
    _beatTimer?.cancel();
    _missed.add(_word);
    _missedIndices.add(_index);
    context.read<CompanionController>().reportWrongAnswer(); // see note above re: auto-popup timing
    _log(caught: false, tapped: tapped);
    setState(() => _beat = _Beat.missed);
    _beatTimer = Timer(const Duration(milliseconds: 1100), _advance);
  }

  void _log({required bool caught, String? tapped}) {
    final ms = _fellAt == null
        ? 0
        : DateTime.now().difference(_fellAt!).inMilliseconds;
    ActivityService.logAttempt(
      sessionId: _sessionId!,
      skillTag: _confusion.tag == 'reversal'
          ? SkillTags.sightWordReversal
          : SkillTags.sightWordRecognition,
      targetText: _word.text,
      wasCorrect: caught,
      selectedAnswer: caught
          ? 'caught:${_window.inMilliseconds}ms'
          : 'missed:${tapped ?? "(too slow)"}:${_confusion.tag}',
      responseTimeMs: ms,
      wordId: _word.wordId,
    );
  }

  void _advance() {
    if (!mounted) return;
    if (_index >= _words.length - 1) {
      if (_missed.isNotEmpty) {
        setState(() {
          _phase = _Phase.practice;
          _practiceIndex = 0;
        });
        _runPractice();
      } else {
        _finishRound();
      }
      return;
    }
    setState(() => _index++);
    _runWord();
  }

  // ── Untimed practice for the missed words ─────────────────────

  void _runPractice() {
    final w = _missed[_practiceIndex];
    if (w.hasWordAudio) WordAudioService.play(w.audioUrl);
  }

  void _nextPractice() {
    if (_practiceIndex >= _missed.length - 1) {
      _finishRound();
      return;
    }
    setState(() => _practiceIndex++);
    _runPractice();
  }

  Future<void> _finishRound() async {
    final level = _selectedLevel!;
    // Only the first, timed attempt counts — the untimed practice replay is
    // teaching, not testing.
    final passed = (_caughtCount / _words.length) * 100 >= 80;

    final (accuracyPercent, _) = await ActivityService.completeSession(
      sessionId: _sessionId!,
      correctCount: _caughtCount,
      totalRounds: _words.length,
      score: _caughtCount,
      passedOverride: passed,
    );
    // Unlocks the next level, then asks the backend to recompute what this
    // child should practise next — in that order, so the recommendation is
    // never computed against a stale unlocked level. The refresh is
    // fire-and-forget: the game finishes normally either way.
    await ActivityService.finishSession(
      childId: _childId!,
      activityId: _activityId!,
      levelNumber: level,
      passed: passed,
    );

    if (!mounted) return;
    setState(() {
      _accuracyPercent = accuracyPercent;
      _passed = passed;
      if (passed && level >= _unlockedLevel) _unlockedLevel = level + 1;
      _phase = _Phase.levelDone;
      _showSuccessModal = passed;
    });
  }

  // ── UI ────────────────────────────────────────────────────────

  void _leaveScreen() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleBack() async {
    final active =
        _phase == _Phase.playing || _phase == _Phase.practice;
    if (!active) {
      _leaveScreen();
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave game?',
      message: 'Your progress in this round will be lost.',
      confirmLabel: 'Leave',
      cancelLabel: 'Keep playing',
    );
    if (leave && mounted) _leaveScreen();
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
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2B2560), Color(0xFF453C86), Color(0xFF6B5FB5)],
          ),
        ),
        child: SafeArea(
          child: switch (_phase) {
            _Phase.loading => const Center(
              child: CircularProgressIndicator(color: Color(0xFFFCD660)),
            ),
            _Phase.levelSelect => _buildLevelSelect(),
            _Phase.playing => _buildPlaying(),
            _Phase.practice => _buildPractice(),
            _Phase.levelDone => _buildLevelDone(),
          },
        ),
      ),
    );
  }

  Widget _buildHeader(String title) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          GestureDetector(
            onTap: _handleBack,
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Icon(Icons.arrow_back, color: Colors.white),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(title,
                style: gameFont(
                    size: 17, weight: FontWeight.w700, color: Colors.white),
                overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  Widget _buildLevelSelect() {
    return Column(
      children: [
        _buildHeader('Star Catcher'),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      'A word flashes, then falls as a star. Catch the right '
                          'one before it lands!',
                      textAlign: TextAlign.center,
                      style: gameFont(size: 16, color: Colors.white70)
                          .copyWith(height: 1.5),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
                      child: Text(_error!,
                          textAlign: TextAlign.center,
                          style: gameFont(
                              size: 13, color: const Color(0xFFFFC9C9))),
                    ),
                  const SizedBox(height: 8),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: LevelPathWidget(
                      unlockedLevel: _unlockedLevel,
                      maxLevel: ActivityService.maxLevel,
                      onSelectLevel: _startLevel,
                      stopAssets: _starAssets,
                      travelerAsset: warriorAsset,
                      travelerLabel: 'You',
                      destinationAsset: _jarAsset,
                      destinationLabel: 'Star Jar',
                      destinationReachedLabel: 'The jar is full of stars!',
                      destinationWidth: 96,
                      destinationHeight: 116,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlaying() {
    return Column(
      children: [
        _buildHeader('Level $_selectedLevel · Star ${_index + 1} of '
            '${_words.length}'),
        _buildJarRow(),
        Expanded(child: _buildStage()),
      ],
    );
  }

  /// The jar fills as words are caught, so progress is visible at a glance.
  Widget _buildJarRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(_words.length, (i) {
          final past = i < _index || (i == _index && _beat == _Beat.caught);
          final caught = past && !_missedIndices.contains(i);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Icon(
              caught ? Icons.star : Icons.star_border,
              size: i == _index ? 22 : 18,
              color: caught
                  ? const Color(0xFFFCD660)
                  : (past ? Colors.white24 : Colors.white38),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStage() {
    return LayoutBuilder(
      builder: (context, box) {
        return Stack(
          children: [
            // Twinkling backdrop.
            ..._backdropStars(box),
            if (_beat == _Beat.flash) _buildFlash(),
            if (_beat == _Beat.blank) _buildBlank(),
            if (_beat == _Beat.falling) ..._buildFallingStars(box),
            if (_beat == _Beat.caught) _buildCaught(),
            if (_beat == _Beat.missed) _buildMissed(),
          ],
        );
      },
    );
  }

  List<Widget> _backdropStars(BoxConstraints box) {
    return List.generate(14, (i) {
      final x = ((i * 97) % 100) / 100 * box.maxWidth;
      final y = ((i * 53) % 100) / 100 * box.maxHeight;
      return Positioned(
        left: x,
        top: y,
        child: Opacity(
          opacity: 0.18 + (i % 3) * 0.06,
          child: Icon(Icons.star,
              size: 6 + (i % 3) * 3, color: Colors.white),
        ),
      );
    });
  }

  /// The word, with the irregular part carrying a heart.
  Widget _buildFlash({bool untimed = false, BankWord? forWord}) {
    final w = forWord ?? _word;
    final sight = SightWordBank.find(w.text);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(untimed ? 'Look and listen' : 'Remember this word',
              style: gameFont(size: 14, color: Colors.white60)),
          const SizedBox(height: 18),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(w.text.length, (i) {
              final tricky = sight?.isTricky(i) ?? false;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 18,
                    child: tricky
                        ? const Icon(Icons.favorite,
                        size: 15, color: Color(0xFFFF7BA8))
                        : null,
                  ),
                  Text(
                    w.text[i],
                    style: TextStyle(
                      fontFamily: 'OpenDyslexic',
                      fontSize: 46,
                      fontWeight: FontWeight.w800,
                      color: tricky
                          ? const Color(0xFFFF7BA8)
                          : Colors.white,
                    ),
                  ),
                ],
              );
            }),
          ),
          if (sight?.trickyStart != null && (sight?.trickyStart ?? -1) >= 0) ...[
            const SizedBox(height: 10),
            Text('the ♥ part is the tricky bit',
                style: gameFont(size: 12, color: Colors.white54)),
          ],
        ],
      ),
    );
  }

  Widget _buildBlank() {
    return Center(
      child: Text('Get ready…',
          style: gameFont(size: 18, color: Colors.white38)),
    );
  }

  List<Widget> _buildFallingStars(BoxConstraints box) {
    return [
      // The catch line, so "before it lands" is visible rather than implied.
      Positioned(
        left: 0,
        right: 0,
        bottom: 6,
        child: Container(height: 2, color: Colors.white24),
      ),
      ..._stars.map((s) {
        final w = _starWidthFor(s.text);
        final h = w * 0.95;
        final travel = box.maxHeight - h - 8;
        return AnimatedBuilder(
          animation: _fall,
          builder: (context, _) {
            final t = _fall.value;
            final x = (box.maxWidth - w) * s.lane +
                math.sin(t * math.pi * 2) * 10 * s.wobble;
            return Positioned(
              left: x.clamp(0.0, math.max(0.0, box.maxWidth - w)),
              top: math.max(0.0, travel) * t,
              child: GestureDetector(
                onTap: () => _tapStar(s),
                child: _starTile(s.text, w, h),
              ),
            );
          },
        );
      }),
    ];
  }

  /// A real five-pointed star with the word written across it. The word sits
  /// ON the star rather than on a card in front of it, which is what makes it
  /// read as a falling star at all.
  Widget _starTile(String text, double w, double h) {
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: Size(w, h), painter: _StarPainter()),
          // The star's waist is the widest usable band, so the word is kept
          // inside that and scaled down rather than spilling over the points.
          SizedBox(
            width: w * 0.66,
            height: h * 0.34,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                style: const TextStyle(
                  fontFamily: 'OpenDyslexic',
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF3A2E05),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Longer words need a wider star to stay legible.
  static double _starWidthFor(String text) =>
      (66 + text.length * 20.0).clamp(104.0, 210.0);

  Widget _buildCaught() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('✨', style: TextStyle(fontSize: 54)),
          const SizedBox(height: 6),
          Text('Caught it!',
              style: gameFont(
                  size: 22,
                  weight: FontWeight.w700,
                  color: const Color(0xFFFCD660))),
        ],
      ),
    );
  }

  Widget _buildMissed() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_word.text,
              style: const TextStyle(
                fontFamily: 'OpenDyslexic',
                fontSize: 38,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              )),
          const SizedBox(height: 8),
          Text('We will practise this one at the end',
              style: gameFont(size: 14, color: Colors.white60)),
        ],
      ),
    );
  }

  /// The end-of-round practice: the same flash-and-heart treatment, with no
  /// timer at all. This is the hint for this activity.
  Widget _buildPractice() {
    final w = _missed[_practiceIndex];
    return Column(
      children: [
        _buildHeader('Practice · ${_practiceIndex + 1} of ${_missed.length}'),
        Expanded(child: _buildFlash(untimed: true, forWord: w)),
        Padding(
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            children: [
              TextButton.icon(
                onPressed: w.hasWordAudio
                    ? () => WordAudioService.play(w.audioUrl)
                    : null,
                icon: const Icon(Icons.volume_up, color: Color(0xFFFCD660)),
                label: Text('Hear the word',
                    style: gameFont(
                        size: 14, color: const Color(0xFFFCD660))),
              ),
              const SizedBox(height: 6),
              ElevatedButton(
                onPressed: _nextPractice,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFCD660),
                  foregroundColor: const Color(0xFF2B2560),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 34, vertical: 14),
                ),
                child: Text(
                    _practiceIndex >= _missed.length - 1 ? 'Finish' : 'Next',
                    style: gameFont(
                        size: 15,
                        weight: FontWeight.w700,
                        color: const Color(0xFF2B2560))),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLevelDone() {
    return Stack(
      children: [
        Column(
          children: [
            _buildHeader('Level $_selectedLevel'),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 130,
                          height: 140,
                          child: Image(
                            image: AssetImage(_passed
                                ? _jarAsset
                                : _starAssets[((_selectedLevel ?? 1) - 1)
                                .clamp(0, _starAssets.length - 1)]),
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.none,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text('$_caughtCount of ${_words.length} caught',
                            style: gameFont(
                                size: 22,
                                weight: FontWeight.w700,
                                color: Colors.white)),
                        const SizedBox(height: 6),
                        Text('$_accuracyPercent%',
                            style: gameFont(
                                size: 15, color: const Color(0xFFFCD660))),
                        const SizedBox(height: 10),
                        Text(
                          _passed
                              ? 'Quick eyes! The next level is open.'
                              : 'You need 80% caught first time. Have another '
                              'go — the stars will wait a little longer if '
                              'you need them to.',
                          textAlign: TextAlign.center,
                          style: gameFont(size: 14, color: Colors.white70)
                              .copyWith(height: 1.5),
                        ),
                        const SizedBox(height: 24),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          alignment: WrapAlignment.center,
                          children: [
                            ElevatedButton(
                              onPressed: () => _startLevel(_selectedLevel!),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFCD660),
                                foregroundColor: const Color(0xFF2B2560),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 26, vertical: 13),
                              ),
                              child: Text('Play again',
                                  style: gameFont(
                                      size: 15,
                                      weight: FontWeight.w700,
                                      color: const Color(0xFF2B2560))),
                            ),
                            OutlinedButton(
                              onPressed: () => setState(() {
                                _selectedLevel = null;
                                _phase = _Phase.levelSelect;
                                context.read<CompanionController>().updateScreenContext({
                                  'screen': 'star_catcher_level_select', // change per game
                                  'description': 'Child is choosing a level, no round started yet.',
                                });
                              }),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.white54),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 26, vertical: 13),
                              ),
                              child: Text('Back to levels',
                                  style: gameFont(
                                      size: 15, color: Colors.white)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        ActivityResultReport(
                          key: ValueKey(_sessionId),
                          sessionId: _sessionId,
                          activityName: 'Star Catcher',
                          levelNumber: _selectedLevel,
                          accuracyPercent: _accuracyPercent,
                          correctCount: _caughtCount,
                          totalCount: _words.length,
                          startedAt: _levelStartedAt,
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        SuccessModal(
          isOpen: _showSuccessModal,
          type: 'activity-complete',
          title: 'Star Catcher!',
          message:
          'You caught $_caughtCount of ${_words.length} stars first time on Level $_selectedLevel.',
          pointsEarned: _caughtCount * 10,
          onClose: () {
            // Stay on the results so the report can be read; the
            // buttons above lead back to the levels.
            setState(() => _showSuccessModal = false);
          },
        ),
      ],
    );
  }
}

/// Draws the golden five-pointed star the words fall on.
class _StarPainter extends CustomPainter {
  static Path _star(Offset c, double outer, double inner) {
    final path = Path();
    for (int i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final outer = math.min(size.width, size.height) / 2 - 2;
    final body = _star(c, outer, outer * 0.46);

    // Soft glow, so the star reads against the night sky.
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(0xFFFCD660).withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFEFA8), Color(0xFFF6C33F)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(0xFFC98F1E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );

    // A lighter inner star gives it a little depth rather than a flat fill.
    canvas.drawPath(
      _star(c, outer * 0.72, outer * 0.32),
      Paint()..color = const Color(0xFFFFF6CE).withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant _StarPainter oldDelegate) => false;
}
