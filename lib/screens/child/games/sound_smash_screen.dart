// lib/screens/child/games/sound_smash_screen.dart
//
// "Sound Smash" — phonemic sequencing activity.
// Core mechanic (see project handoff doc for full reasoning):
//   1. Word plays as isolated phonemes, in order. Each sound's matching
//      letter tile lights up in sync — order is conveyed ONLY through
//      timing, never through tile position (tiles render scrambled).
//   2. Child drags one scrambled tile onto the car. The car carries it all
//      the way to the chest, delivers (or bounces back on a miss), and
//      always returns fully to the start for the next choice.
//   3. Once filled correctly, the full word plays aloud for the first
//      time, and the child taps the matching picture from three options.
//
// This file implements Level 1 ("Recognize" — pure CVC, full visual
// support, all tiles always shown) end-to-end: fetching, gameplay,
// storage, and progress unlock. Levels 2 and 3 are stubbed with clear
// extension points — see the `TODO(level2)` / `TODO(level3)` markers.

import '../../../services/word_audio_service.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:provider/provider.dart';

import '../../../providers/companion_controller.dart';
import '../../../services/activity_progress_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/activity_service.dart';
import '../../../services/sound_smash_storage_service.dart';
import '../../../services/supabase_client.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/activity_result_report.dart';

// ═══════════════════════════════════════════════════════════════════════
// DATA MODELS
// ═══════════════════════════════════════════════════════════════════════

class PhonemeTile {
  final int position; // 1-based order within the word
  final String graphemeText; // the letter(s) spelling this sound, e.g. 'sh'
  final String ipaSymbol;
  final String? audioIsolatedUrl;
  final String? audioHeldUrl;
  final bool isElongatable;

  const PhonemeTile({
    required this.position,
    required this.graphemeText,
    required this.ipaSymbol,
    required this.audioIsolatedUrl,
    required this.audioHeldUrl,
    required this.isElongatable,
  });
}

const Color _ink = Color(0xFF3E3226);

class SoundSmashWord {
  final String id;
  final String wordText;
  final String? imageUrl;
  final String? audioNormalUrl;
  final String skillTag;
  final List<PhonemeTile> phonemes;
  final double? eloDifficulty;

  const SoundSmashWord({
    required this.id,
    required this.wordText,
    required this.imageUrl,
    required this.audioNormalUrl,
    required this.skillTag,
    required this.phonemes,
    this.eloDifficulty,
  });
}

/// One playable round: the target word plus its picture-match options.
class SoundSmashRound {
  final SoundSmashWord word;
  final List<SoundSmashWord> pictureOptions; // includes the correct word
  final int correctOptionIndex;

  const SoundSmashRound({
    required this.word,
    required this.pictureOptions,
    required this.correctOptionIndex,
  });
}

enum _RoundPhase {
  awaitingDrop, // child is dragging tiles into slots
  hintPlaying, // after a wrong drop -> auto slow full-sequence replay
  wordReveal, // sequence complete -> full word audio plays for first time
  pictureChoice, // child taps the matching picture
  roundFeedback, // brief pause showing right/wrong before advancing
}

// ═══════════════════════════════════════════════════════════════════════
// PATH GEOMETRY — shared by the stage layout and the road painter, so
// the car and the drawn road always agree on exactly the same line.
// ═══════════════════════════════════════════════════════════════════════

/// The winding route from the car's home (top-left) to the chest
/// (bottom-right), filling the whole available screen. The path dives
/// straight down from the car first — before any side-to-side winding —
/// so it structurally never re-enters the row where the car and letter
/// tray sit, no matter the screen size. `railTopY` is also where the
/// car and the letter tray are vertically centered.
List<Offset> _soundSmashWaypoints(double w, double h, double railTopY, Offset chestAnchor) {
  return [
    Offset(w * 0.20, railTopY),
    Offset(w * 0.20, railTopY + 95),
    Offset(w * 0.78, h * 0.40),
    Offset(w * 0.20, h * 0.54),
    Offset(w * 0.78, h * 0.68),
    Offset(chestAnchor.dx - w * 0.25, h * 0.85),
    chestAnchor,
  ];
}

/// Builds a smooth, continuously-curving path through [points] (Catmull-Rom
/// spline converted to cubic Beziers) — a flowing winding road rather than
/// an angular zigzag.
Path _pathFromWaypoints(List<Offset> points) {
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  if (points.length == 1) return path;
  if (points.length == 2) {
    path.lineTo(points[1].dx, points[1].dy);
    return path;
  }
  for (int i = 0; i < points.length - 1; i++) {
    final p0 = i == 0 ? points[0] : points[i - 1];
    final p1 = points[i];
    final p2 = points[i + 1];
    final p3 = i + 2 < points.length ? points[i + 2] : p2;
    final cp1 = Offset(p1.dx + (p2.dx - p0.dx) / 6, p1.dy + (p2.dy - p0.dy) / 6);
    final cp2 = Offset(p2.dx - (p3.dx - p1.dx) / 6, p2.dy - (p3.dy - p1.dy) / 6);
    path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
  }
  return path;
}

/// The point on [path] at [fraction] (0..1) of its total length.
Offset _pointAtFraction(Path path, double fraction) {
  final metrics = path.computeMetrics().toList();
  if (metrics.isEmpty) return Offset.zero;
  final total = metrics.fold<double>(0, (sum, m) => sum + m.length);
  double target = total * fraction.clamp(0.0, 1.0);
  for (final metric in metrics) {
    if (target <= metric.length) {
      final tangent = metric.getTangentForOffset(target);
      if (tangent != null) return tangent.position;
      break;
    }
    target -= metric.length;
  }
  final last = metrics.last;
  return last.getTangentForOffset(last.length)?.position ?? Offset.zero;
}

// ═══════════════════════════════════════════════════════════════════════
// MAIN SCREEN
// ═══════════════════════════════════════════════════════════════════════

class SoundSmashScreen extends StatefulWidget {
  final String childId;

  const SoundSmashScreen({super.key, required this.childId});

  @override
  State<SoundSmashScreen> createState() => _SoundSmashScreenState();
}

class _SoundSmashScreenState extends State<SoundSmashScreen>
    with TickerProviderStateMixin {
  static const int _roundsPerSession = 10;
  static const double _passThreshold = 80.0;
  static const Duration _carSettleDuration = Duration(milliseconds: 380);
  static const Duration _carDriveDuration = Duration(milliseconds: 1000);
  static const double _pictureRowH = 128;

  // ── Palette (warm, muted, low-contrast — see handoff doc Section 4) ──
  static const _bgTop = Color(0xFFE2EAE0);
  static const _bgBottom = Color(0xFFAECB9E);
  static const _chestWood = Color(0xFF9A6B44);
  static const _chestWoodDark = Color(0xFF7C5334);
  static const _chestBand = Color(0xFF5B4632);
  static const _slotEmpty = Color(0xFFD9C7A8);
  static const _slotActive = Color(0xFF4F9FBF);
  static const _slotFilled = Color(0xFF7BAE7F);
  static const _tileGreen = Color(0xFF8FBC94);
  static const _tileBlue = Color(0xFF6FA8C8);
  static const _tileYellow = Color(0xFFE8C56B);

  static const List<Color> _tilePalette = [_tileGreen, _tileBlue, _tileYellow];

  // ── Screen / progress state ──────────────────────────────────────────
  int _screen = 0; // 0 = level select, 1 = play, 2 = results
  int _currentRung = 1;
  int _currentVisibleLevel = 1;
  bool _loadingProgress = true;
  int _unlockedLevel = 1;
  double? _childAbility;
  String? _activityId;

  int _activeLevel = 1;
  bool _loadingRounds = false;
  List<SoundSmashRound> _rounds = [];
  int _roundIdx = 0;
  int _correctCount = 0;
  int _hintAssistedCount = 0;
  String? _sessionId;
  DateTime? _levelStartedAt;
  final Stopwatch _roundStopwatch = Stopwatch();

  // ── Per-round gameplay state ─────────────────────────────────────────
  _RoundPhase _phase = _RoundPhase.awaitingDrop;
  List<PhonemeTile> _scrambledTray = [];
  List<PhonemeTile?> _slots = [];
  int? _litPosition;
  bool _usedHintThisRound = false;
  int? _flashSlotIndex; // brief red pulse on a wrong drop
  int? _selectedPictureIdx;
  bool? _pictureWasCorrect;
  bool _picturesRevealed = false;

  // Car auto-drive state: child drags a tile onto the car; the car then
  // always drives the FULL path to the chest and back, every attempt —
  // right or wrong — rather than stopping partway. No manual steering,
  // since the destination is never in doubt and steering would carry no
  // phonics-relevant signal. `_carFraction` is the car's position along
  // the path (0 = home/start, 1 = at the chest), animated smoothly by
  // `_carAnim` so the car genuinely follows the winding road rather than
  // cutting a straight line between two points.
  PhonemeTile? _carPassenger;
  double _carFraction = 0.0;
  bool _carBusy = false; // mid-trip; ignores new drops until it resolves
  bool _preRoundWordHintUsed = false; // chest-tap word preview, once per round before solving
  bool _hintIconVisible = false; // shown after any wrong drop; tap for the slow-blend hint

  late final AnimationController _carAnim;
  Tween<double>? _activeCarTween;

  final AudioPlayer _sequencePlayer = AudioPlayer();
  final AudioPlayer _tapPlayer = AudioPlayer();
  final Random _rand = Random();

  @override
  void initState() {
    super.initState();
    _carAnim = AnimationController(vsync: this)
      ..addListener(() {
        final tween = _activeCarTween;
        if (tween == null) return;
        setState(() => _carFraction = tween.transform(_carAnim.value));
      });
    _loadProgress();
  }

  @override
  void dispose() {
    _sequencePlayer.dispose();
    _tapPlayer.dispose();
    _carAnim.dispose();
    super.dispose();
  }

  /// Smoothly animates the car's position along the path from wherever
  /// it currently is to [target] (0..1), so its motion genuinely follows
  /// the winding road rather than a straight pixel-to-pixel interpolation.
  Future<void> _driveCarTo(double target, {Duration duration = _carDriveDuration}) async {
    _activeCarTween = Tween<double>(begin: _carFraction, end: target);
    _carAnim.duration = duration;
    await _carAnim.forward(from: 0.0);
  }

  // ═══════════════════════════════════════════════════════════════════
  // PROGRESS / SESSION LIFECYCLE
  // ═══════════════════════════════════════════════════════════════════

  Future<void> _loadProgress() async {
    final activityId = await SoundSmashStorageService.getActivityId();
    final unlocked = await ActivityProgressService.getUnlockedLevel(
      childId: widget.childId,
      activityCode: SoundSmashStorageService.activityCode,
    );
    final adaptiveState = await ActivityProgressService.getAdaptiveState(
      childId: widget.childId,
      activityCode: SoundSmashStorageService.activityCode,
    );
    final currentRung = adaptiveState?.currentRung ?? 1;
    final currentVisibleLevel = adaptiveState?.visibleLevel ?? 1;
    final ability = await ActivityProgressService.getEloAbility(
      childId: widget.childId,
      activityCode: SoundSmashStorageService.activityCode,
    );
    if (!mounted) return;
    setState(() {
      _activityId = activityId;
      _unlockedLevel = unlocked;
      _currentRung = currentRung;
      _currentVisibleLevel = currentVisibleLevel;
      _childAbility = ability;
      _loadingProgress = false;
    });
    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_smash_level_select',
      'description': 'Child is choosing a level, no round started yet.',
    });
  }

  Future<void> _startLevel(int level) async {
    _levelStartedAt = DateTime.now();
    setState(() {
      _activeLevel = level;
      _loadingRounds = true;
      _screen = 1;
      _correctCount = 0;
      _hintAssistedCount = 0;
      _roundIdx = 0;
    });

    final rounds = await _buildRounds(level);

    if (!mounted) return;

    if (rounds.isEmpty) {
      setState(() {
        _loadingRounds = false;
        _rounds = [];
      });
      return;
    }

    final sessionId = await SoundSmashStorageService.startSession(
      childId: widget.childId,
      levelNumber: level,
      totalRounds: rounds.length,
    );

    if (!mounted) return;
    setState(() {
      _rounds = rounds;
      _sessionId = sessionId;
      _loadingRounds = false;
    });
    _setUpRound(rounds.first);
  }



  void _backToLevelSelect() {
    setState(() => _screen = 0);
    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_smash_level_select',
      'description': 'Child is choosing a level, no round started yet.',
    });
  }

  Future<void> _finishSession() async {
    final accuracy =
    _rounds.isNotEmpty ? (_correctCount / _rounds.length) * 100.0 : 0.0;
    final passed = accuracy >= _passThreshold;

    await SoundSmashStorageService.completeSession(
      sessionId: _sessionId,
      correctCount: _correctCount,
      totalRounds: _rounds.length,
      passed: passed,
    );

    final activityId =
        _activityId ?? await SoundSmashStorageService.getActivityId();
    if (activityId != null) {
      await ActivityService.finishSession(
        childId: widget.childId,
        activityId: activityId,
        levelNumber: _activeLevel,
        passed: passed,
      );

      final unlocked = await ActivityProgressService.getUnlockedLevel(
        childId: widget.childId,
        activityCode: SoundSmashStorageService.activityCode,
      );
      final adaptiveState = await ActivityProgressService.getAdaptiveState(
        childId: widget.childId,
        activityCode: SoundSmashStorageService.activityCode,
      );
      final ability = await ActivityProgressService.getEloAbility(
        childId: widget.childId,
        activityCode: SoundSmashStorageService.activityCode,
      );

      if (mounted) {
        setState(() {
          _unlockedLevel = unlocked;
          _currentRung = adaptiveState?.currentRung ?? _currentRung;
          _currentVisibleLevel =
              adaptiveState?.visibleLevel ?? _currentVisibleLevel;
          _childAbility = ability;
        });
      }
    }

    if (!mounted) return;
    setState(() => _screen = 2);
    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_smash_results',
      'level': _activeLevel,
      'correctCount': _correctCount,
      'totalRounds': _rounds.length,
      'passed': passed,
      'description': 'Child just finished a Sound Smash round and is '
          'looking at their results.',
    });
  }

  // ═══════════════════════════════════════════════════════════════════
  // FETCH + BUILD ROUNDS
  // ═══════════════════════════════════════════════════════════════════

  Future<List<SoundSmashRound>> _buildRounds(int level) async {
    final activityId = _activityId ?? await SoundSmashStorageService.getActivityId();
    if (activityId == null) return [];

    // 1. No-repeat logic: exclude words from the child's most recent
    //    completed session for this activity + level (same query pattern
    //    already used correctly in pattern_detective_screen.dart).
    final excludedWordIds = await SoundSmashStorageService.getLastSessionWordIds(
      childId: widget.childId,
      levelNumber: level,
    );

    // 2. Fetch every word linked to this activity + level, with its
    //    ordered phoneme breakdown, in one nested query.
    List<Map<String, dynamic>> rows = [];
    try {
      final response = await supabase
          .from('activity_words')
          .select(
        'skill_tag, words!inner(id, word_text, image_url, audio_normal_url, '
            'elo_difficulty, status, word_phonemes(position, grapheme_text, '
            'phonemes(ipa_symbol, audio_isolated_url, audio_held_url, '
            'is_elongatable)))',
      )
          .eq('activity_id', activityId)
          .eq('level_number', level)
          .eq('words.status', 'approved')
          .order('position', referencedTable: 'words.word_phonemes');
      rows = (response as List).cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('Error fetching Sound Smash level $level words: $e');
      return [];
    }

    final List<SoundSmashWord> levelWords = [];
    for (final row in rows) {
      final w = row['words'] as Map<String, dynamic>?;
      if (w == null) continue;
      final wpRaw = (w['word_phonemes'] as List?) ?? [];
      final phonemes = wpRaw.map((p) {
        final ph = (p['phonemes'] as Map<String, dynamic>?) ?? {};
        return PhonemeTile(
          position: (p['position'] as num?)?.toInt() ?? 0,
          graphemeText: p['grapheme_text']?.toString() ?? '',
          ipaSymbol: ph['ipa_symbol']?.toString() ?? '',
          audioIsolatedUrl: ph['audio_isolated_url']?.toString(),
          audioHeldUrl: ph['audio_held_url']?.toString(),
          isElongatable: ph['is_elongatable'] as bool? ?? false,
        );
      }).toList()
        ..sort((a, b) => a.position.compareTo(b.position));

      if (phonemes.isEmpty) continue; // skip malformed entries defensively

      levelWords.add(SoundSmashWord(
        id: w['id'].toString(),
        wordText: w['word_text']?.toString() ?? '',
        imageUrl: w['image_url']?.toString(),
        audioNormalUrl: w['audio_normal_url']?.toString(),
        skillTag: row['skill_tag']?.toString() ?? 'cvc_full_support',
        phonemes: phonemes,
        eloDifficulty: (w['elo_difficulty'] as num?)?.toDouble(),
      ));
    }

    if (levelWords.isEmpty) return [];

    // 3. Exclude last session's words; fall back to the full pool if that
    //    would leave too few to fill a session (same fallback used in
    //    pattern_detective_screen.dart).
    List<SoundSmashWord> pool =
    levelWords.where((w) => !excludedWordIds.contains(w.id)).toList();
    if (pool.length < _roundsPerSession) {
      pool = List.from(levelWords);
    }

    final ability = _childAbility;
    pool.shuffle(_rand);
    if (ability != null) {
      pool.sort((a, b) {
        final da = ((a.eloDifficulty ?? ability) - ability).abs();
        final db = ((b.eloDifficulty ?? ability) - ability).abs();
        return da.compareTo(db);
      });
    }
    final selected = pool.take(_roundsPerSession).toList();

    // 4. Build picture-match options: correct word + 2 random others from
    //    the same level pool that have an image (no activity_word_options
    //    needed here — any other word in the level is a valid distractor,
    //    per the shared-schema doc's stated convention).
    final withImages =
    levelWords.where((w) => (w.imageUrl ?? '').isNotEmpty).toList();

    final List<SoundSmashRound> rounds = [];
    for (final word in selected) {
      final distractorCandidates =
      withImages.where((w) => w.id != word.id).toList()..shuffle(_rand);
      final options = <SoundSmashWord>[word, ...distractorCandidates.take(2)];
      // If the pool doesn't have 2 distinct distractors with images yet
      // (e.g. images still being populated), pad defensively so the round
      // still renders instead of breaking.
      while (options.length < 3) {
        options.add(word);
      }
      options.shuffle(_rand);
      rounds.add(SoundSmashRound(
        word: word,
        pictureOptions: options,
        correctOptionIndex: options.indexOf(word),
      ));
    }

    return rounds;
  }

  // ═══════════════════════════════════════════════════════════════════
  // ROUND GAMEPLAY
  // ═══════════════════════════════════════════════════════════════════

  void _setUpRound(SoundSmashRound round) {
    final tray = List<PhonemeTile>.from(round.word.phonemes);
    // Scramble tray order — must differ from the correct sequence
    // whenever there's more than one tile, or the drag task collapses
    // into "drag left to right" (see handoff doc Section 3).
    if (tray.length > 1) {
      List<PhonemeTile> shuffled;
      int guard = 0;
      do {
        shuffled = List<PhonemeTile>.from(tray)..shuffle(_rand);
        guard++;
      } while (_sameOrder(shuffled, tray) && guard < 10);
      tray
        ..clear()
        ..addAll(shuffled);
    }

    _carAnim.stop();

    setState(() {
      _scrambledTray = tray;
      _slots = List<PhonemeTile?>.filled(round.word.phonemes.length, null);
      _phase = _RoundPhase.awaitingDrop;
      _litPosition = null;
      _usedHintThisRound = false;
      _selectedPictureIdx = null;
      _pictureWasCorrect = null;
      _picturesRevealed = false;
      _carPassenger = null;
      _carFraction = 0.0;
      _carBusy = false;
      _preRoundWordHintUsed = false;
      _hintIconVisible = false;
    });

    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_smash',
      'level': _activeLevel,
      'word': round.word.wordText,
      'roundNumber': _roundIdx + 1,
      'totalRounds': _rounds.length,
      'description': 'Child is dragging scrambled sound tiles onto the car '
          'in the right order, then matching a picture to the word.',
    });

    _roundStopwatch
      ..reset()
      ..start();
  }

  bool _sameOrder(List<PhonemeTile> a, List<PhonemeTile> b) {
    for (int i = 0; i < a.length; i++) {
      if (a[i].position != b[i].position) return false;
    }
    return true;
  }

  Future<void> _playAndWait(
      AudioPlayer player,
      String? url, {
        double rate = 1.0,
      }) async {
    if (url == null || url.isEmpty) {
      await Future.delayed(const Duration(milliseconds: 550));
      return;
    }
    try {
      await player.stop();
      await WordAudioService.applySpeed(player, rate);
      await player.play(UrlSource(url));
      await WordAudioService.applySpeed(player, rate);
      await player.onPlayerComplete.first.timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
    } catch (e) {
      debugPrint('Sound Smash audio error: $e');
      await Future.delayed(const Duration(milliseconds: 550));
    }
  }

  Future<void> _playHintReplay(SoundSmashWord word) async {
    setState(() {
      _phase = _RoundPhase.hintPlaying;
      _usedHintThisRound = true;
    });
    for (final tile in word.phonemes) {
      if (!mounted) return;
      setState(() => _litPosition = tile.position);
      final url = (tile.isElongatable && (tile.audioHeldUrl ?? '').isNotEmpty)
          ? tile.audioHeldUrl
          : tile.audioIsolatedUrl;
      await _playAndWait(_sequencePlayer, url, rate: 0.7);
      await Future.delayed(const Duration(milliseconds: 260));
    }
    if (!mounted) return;
    setState(() {
      _litPosition = null;
      _phase = _RoundPhase.awaitingDrop;
    });
  }

  /// Fire-and-forget playback (tap confirmations etc.) that can never
  /// throw into the caller — a bad/missing URL here must never strand
  /// game state (this is exactly what caused drops to silently stop
  /// being accepted: an unguarded play() call threw and left _carBusy
  /// stuck true forever).
  void _playFireAndForget(AudioPlayer player, String? url) {
    if (url == null || url.isEmpty) return;
    () async {
      try {
        await player.stop();
        await WordAudioService.applySpeed(player);
        await player.play(UrlSource(url));
        await WordAudioService.applySpeed(player);
      } catch (e) {
        debugPrint('Sound Smash tap-audio error: $e');
      }
    }();
  }

  /// Per-tile tap-to-hear — unlimited, any time, isolated sound only.
  /// Uses a separate player from the sequence/hint playback so it never
  /// blocks or gets blocked by the auto-sequence (see handoff doc
  /// Section 3: this support feature must not be cut).
  void _onTileTap(PhonemeTile tile) {
    _playFireAndForget(_tapPlayer, tile.audioIsolatedUrl);
  }

  /// Tapping the chest plays the full word — once for free before the
  /// child has solved it (a preview hint), then unlimited times once
  /// it's actually unlocked (so they can keep hearing the confirmed word).
  void _onChestTapped(SoundSmashWord word) {
    final solved = _phase == _RoundPhase.wordReveal ||
        _phase == _RoundPhase.pictureChoice ||
        _phase == _RoundPhase.roundFeedback;
    if (solved) {
      _playFireAndForget(_tapPlayer, word.audioNormalUrl);
      return;
    }
    if (_preRoundWordHintUsed) return; // already used this round's one preview
    _preRoundWordHintUsed = true;
    _playFireAndForget(_tapPlayer, word.audioNormalUrl);
  }

  int get _activeSlotIndex => _slots.indexWhere((s) => s == null);

  /// Called when a tile is dropped onto the car. The car always drives
  /// the FULL path to the chest and back — every attempt, right or
  /// wrong — rather than stopping partway, since the destination is
  /// never in doubt and steering would carry no phonics-relevant signal.
  ///
  /// The diagnostic round timer is paused for the whole trip so
  /// drive/animation time never counts toward response_time_ms — only
  /// thinking time does.
  Future<void> _onTileDroppedOnCar(PhonemeTile tile) async {
    if (_phase != _RoundPhase.awaitingDrop || _carBusy) return;
    final activeIdx = _activeSlotIndex;
    if (activeIdx == -1) return; // no open slot (shouldn't happen)

    _roundStopwatch.stop();

    setState(() {
      _carPassenger = tile;
      _carBusy = true;
      _hintIconVisible = false; // clear any lingering hint offer for this new attempt
    });

    await _driveCarTo(1.0);
    if (!mounted) return;

    final requiredPosition = activeIdx + 1;
    if (tile.position == requiredPosition) {
      // Correct — tile locks into the slot at the chest.
      setState(() {
        _slots[activeIdx] = tile;
        _scrambledTray = _scrambledTray.where((t) => t != tile).toList();
        _carPassenger = null;
      });
      _playFireAndForget(_tapPlayer, tile.audioIsolatedUrl);

      await Future.delayed(_carSettleDuration);
      if (!mounted) return;

      if (_activeSlotIndex == -1) {
        // All slots filled and the car is already at the chest — go
        // straight to the reveal. The stopwatch stays stopped: this is
        // the final measured response time for the round.
        setState(() => _carBusy = false);
        _onSequenceComplete();
      } else {
        await _driveCarTo(0.0);
        if (!mounted) return;
        setState(() => _carBusy = false);
        // More tiles to go — resume timing the child's next decision.
        _roundStopwatch.start();
      }
    } else {
      // Soft-fail: gentle bounce back at the chest, no punishment. The
      // car always returns fully to the start with the same passenger
      // still aboard, then offers a hint.
      setState(() => _flashSlotIndex = activeIdx);
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _flashSlotIndex = null);
      });

      await _driveCarTo(0.0);
      if (!mounted) return;
      setState(() {
        _carPassenger = null;
        _carBusy = false;
        _hintIconVisible = true; // offer the (phoneme-blend) hint after any miss
      });
      _roundStopwatch.start();
    }
  }

  /// Tapping the hint icon (shown after any wrong drop) plays the same
  /// slow phoneme-blend replay as before — never the full word name, so
  /// it reinforces sound-sequencing rather than just telling the child
  /// what the word is.
  void _onHintIconTapped() {
    if (!_hintIconVisible || _phase != _RoundPhase.awaitingDrop) return;
    setState(() => _hintIconVisible = false);
    _playHintReplay(_rounds[_roundIdx].word);
  }

  Future<void> _onSequenceComplete() async {
    setState(() => _phase = _RoundPhase.wordReveal);
    final word = _rounds[_roundIdx].word;
    await _playAndWait(_sequencePlayer, word.audioNormalUrl);
    if (!mounted) return;
    setState(() => _phase = _RoundPhase.pictureChoice);
    // Small delay so the transition into picture-choice reads as a
    // distinct beat, then all 3 pictures burst out of the chest together.
    await Future.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;
    setState(() => _picturesRevealed = true);
  }

  Future<void> _onPictureTapped(int idx) async {
    if (_phase != _RoundPhase.pictureChoice) return;
    final round = _rounds[_roundIdx];
    final isCorrect = idx == round.correctOptionIndex;

    _roundStopwatch.stop();

    setState(() {
      _selectedPictureIdx = idx;
      _pictureWasCorrect = isCorrect;
      _phase = _RoundPhase.roundFeedback;
      if (isCorrect) {
        _correctCount++;
        if (_usedHintThisRound) _hintAssistedCount++;
      }
    });

    if (isCorrect) {
      context.read<CompanionController>().reportCorrectAnswer();
    } else {
      context.read<CompanionController>().reportWrongAnswer();
    }

    await SoundSmashStorageService.logAttempt(
      sessionId: _sessionId,
      wordId: round.word.id,
      skillTag: round.word.skillTag,
      targetText: round.word.wordText,
      wasCorrect: isCorrect,
      usedHint: _usedHintThisRound,
      selectedAnswer: round.pictureOptions[idx].wordText,
      responseTimeMs: _roundStopwatch.elapsedMilliseconds,
    );

    await ActivityService.updateEloAfterAttempt(
      childId: widget.childId,
      activityCode: SoundSmashStorageService.activityCode,
      wordId: round.word.id,
      wasCorrect: isCorrect,
    );

    await Future.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;

    final isLast = _roundIdx >= _rounds.length - 1;
    if (isLast) {
      _finishSession();
    } else {
      setState(() => _roundIdx++);
      _setUpRound(_rounds[_roundIdx]);
    }
  }

  // ═══════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════

  bool get _roundInProgress =>
      _screen == 1 && !_loadingRounds && _rounds.isNotEmpty;

  Future<void> _handleBack() async {
    if (_screen == 0 || _loadingProgress || _loadingRounds) {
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
      body: Stack(
        children: [
          Positioned.fill(child: _buildSceneBackground()),
          SafeArea(
            child: switch (_screen) {
              1 => _buildPlayScreen(),
              2 => _buildResultsScreen(),
              _ => _buildLevelSelectScreen(),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSceneBackground() {
    return Container(
      color: _bgTop,
      child: CustomPaint(
        painter: _HillsPainter(bottomColor: _bgBottom),
        size: Size.infinite,
      ),
    );
  }

  // ── Level select ──────────────────────────────────────────────────

  Widget _buildLevelSelectScreen() {
    if (_loadingProgress) {
      return const Center(child: CircularProgressIndicator(color: _chestWood));
    }
    final levels = [
      (1, 'Level 1', 'Sound out simple words', '🎒'),
      (2, 'Level 2', 'Blends & tricky pairs', '🎒'),
      (3, 'Level 3', 'Complex word puzzles', '🎒'),
    ];

    return Column(
      children: [
        _topBar('Sound Smash', onBack: () => Navigator.of(context).pop()),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Text(
                'Help the car reach the treasure!\nUnlock each chest by sounding out words.',
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(color: _ink),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _startLevel(_currentVisibleLevel),
                child: const Text('Continue at your level'),
              ),
              const SizedBox(height: 24),
              for (final (num, title, subtitle, emoji) in levels) ...[
                _LevelCard(
                  levelNumber: num,
                  title: title,
                  subtitle: subtitle,
                  emoji: emoji,
                  unlocked: num <= _unlockedLevel,
                  playable: num <= _unlockedLevel,
                  onTap: (num <= _unlockedLevel) ? () => _startLevel(num) : null,
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ── Play screen ───────────────────────────────────────────────────
  //
  // Everything below lives on one "stage": a long, colorful, winding
  // track from the car's start (top-left-ish) to a treasure chest with
  // the password slots built into its own front panel (bottom-right).
  // The road is reserved for the car only — letter creatures wait
  // scattered near the start instead of standing on it. The car always
  // makes the full trip, every attempt.

  static const double _chestW = 118;
  static const double _carW = 132;
  static const double _carH = 76;
  static const double _cardSize = 88;
  static const double _cardGap = 10;

  Widget _buildPlayScreen() {
    if (_loadingRounds) {
      return const Center(child: CircularProgressIndicator(color: _chestWood));
    }
    if (_rounds.isEmpty) {
      return Column(
        children: [
          _topBar('Sound Smash', onBack: _backToLevelSelect),
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  "This level's words aren't ready yet — check back soon!",
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final round = _rounds[_roundIdx];

    return Column(
      children: [
        _topBar(
          'Level $_activeLevel',
          onBack: _handleBack,
          trailing: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(
              '${_roundIdx + 1} / ${_rounds.length}',
              style: AppTextStyles.bodySmall.copyWith(color: _ink),
            ),
          ),
        ),
        Expanded(child: _buildStage(round)),
      ],
    );
  }

  Widget _buildStage(SoundSmashRound round) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.hasBoundedHeight ? constraints.maxHeight : 640.0;

        final chestBaseH = _chestW * 0.62;
        final chestLidH = _chestW * 0.42;
        final chestTotalH = chestBaseH + chestLidH + 6;
        final chestLeft = w - _chestW - 16;
        final chestTop = h - chestTotalH - 16;
        final chestAnchor = Offset(
          chestLeft + _chestW / 2,
          chestTop + chestBaseH * 0.55,
        );


        // The car and the letter tray share one fixed row near the top;
        // the path starts here too, but dives straight down before any
        // winding, so the road structurally never crosses this row.
        final railTopY = 150.0;

        final waypoints = _soundSmashWaypoints(w, h, railTopY, chestAnchor);
        final path = _pathFromWaypoints(waypoints);
        final carPoint = _pointAtFraction(path, _carFraction);
        final carLeft = carPoint.dx - _carW / 2;
        final carTop = carPoint.dy - _carH / 2;

        final plateWidth = _PasswordPlate.widthFor(_slots.length);
        final plateLeft = chestLeft + _chestW / 2 - plateWidth / 2;
        final plateTop = chestTop + chestLidH + chestBaseH * 0.16;

        final cardsTotalW = 3 * _cardSize + 2 * _cardGap;
        final cardsStartLeft = ((w - cardsTotalW) / 2).clamp(8.0, w - cardsTotalW - 8);
        final cardsTop = h - _cardSize - 10;

        final showTray = _phase == _RoundPhase.awaitingDrop ||
            _phase == _RoundPhase.hintPlaying;
        final showPictures = _phase == _RoundPhase.pictureChoice ||
            _phase == _RoundPhase.roundFeedback;
        final allFilled = _slots.isNotEmpty && _slots.every((s) => s != null);

        // Letter tray: a simple left-to-right row beside the car, on the
        // same fixed rail — not scattered, so there's no overlap math to
        // get wrong. Wraps if a future level has more tiles than fit.

        final trayLeft = waypoints.first.dx + _carW / 2 + 18;
        final trayWidth = (w - trayLeft - 16).clamp(80.0, w);
        final trayTiles = _scrambledTray.where((t) => t != _carPassenger).toList();

        return SizedBox(
          height: h,
          width: w,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // The road is intentionally empty — only the car ever
              // travels on it.
              Positioned.fill(
                child: CustomPaint(painter: _RoadPainter(waypoints: waypoints)),
              ),

              // Compact instruction badge.
              Positioned(
                left: 24,
                right: 24,
                top: 12,
                child: _InstructionBanner(phase: _phase),
              ),

              // Letter creatures wait in a simple row beside the car —
              // never on the road, never scattered/overlapping.
              if (showTray)
                Positioned(
                  left: trayLeft,
                  top: railTopY - 36,
                  width: trayWidth,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final tile in trayTiles) ...[
                          _buildTile(tile),
                          const SizedBox(width: 14),
                        ],
                      ],
                    ),
                  ),
                ),

              // The car — the only thing that ever moves on the road.
              // Drop a letter onto it and it drives the full path to
              // the chest and back, every time.
              Positioned(
                left: carLeft,
                top: carTop,
                child: DragTarget<PhonemeTile>(
                  onWillAcceptWithDetails: (_) =>
                  _phase == _RoundPhase.awaitingDrop && !_carBusy,
                  onAcceptWithDetails: (details) =>
                      _onTileDroppedOnCar(details.data),
                  builder: (context, candidateData, rejectedData) {
                    return _CarIcon(
                      passengerLetter: _carPassenger?.graphemeText,
                      highlighted: candidateData.isNotEmpty,
                      width: _carW,
                      height: _carH,
                    );
                  },
                ),
              ),
              // Treasure chest / target — tap anywhere on it to preview
              // the word (once before solving, unlimited after).
              Positioned(
                left: chestLeft,
                top: chestTop,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _onChestTapped(round.word),
                  child: _TreasureChest(unlocked: allFilled, width: _chestW),
                ),
              ),

              Positioned(
                left: plateLeft,
                top: plateTop,
                child: _PasswordPlate(
                  slots: _slots,
                  activeIndex: _activeSlotIndex,
                  flashIndex: _flashSlotIndex,
                ),
              ),

              if (_phase == _RoundPhase.wordReveal)
                Positioned(
                  left: chestLeft - 6,
                  top: chestTop - 30,
                  child: const _PulsingSpeaker(),
                ),

              // Hint icon — appears above the car after a wrong drop.
              if (_hintIconVisible)
                Positioned(
                  left: carLeft + _carW / 2 - 18,
                  top: carTop - 42,
                  child: _HintIcon(onTap: _onHintIconTapped),
                ),


              // Pictures burst out of the chest's mouth once it opens.
              if (showPictures)
                for (int i = 0; i < round.pictureOptions.length; i++)
                  AnimatedPositioned(
                    key: ValueKey('sound_smash_pic_${round.word.id}_$i'),
                    duration: const Duration(milliseconds: 620),
                    curve: Curves.easeOutBack,
                    left: _picturesRevealed
                        ? cardsStartLeft + i * (_cardSize + _cardGap)
                        : chestLeft + _chestW / 2 - _cardSize / 2,
                    top: _picturesRevealed ? cardsTop : chestTop + chestBaseH * 0.25,
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 620),
                      curve: Curves.easeOutBack,
                      scale: _picturesRevealed ? 1.0 : 0.12,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 260),
                        opacity: _picturesRevealed ? 1.0 : 0.0,
                        child: _buildPictureOption(round, i),
                      ),
                    ),
                  ),

              if (showPictures)
                Positioned(
                  left: 0,
                  right: 0,
                  top: cardsTop - 34,
                  child: Center(
                    child: Text(
                      _phase == _RoundPhase.pictureChoice
                          ? 'Which picture matches?'
                          : (_pictureWasCorrect == true
                          ? 'Great job! 🎉'
                          : "That's ${round.word.wordText}"),
                      style: AppTextStyles.h4.copyWith(color: _ink),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTile(PhonemeTile tile) {
    final lit = _litPosition == tile.position;
    final color = _tilePalette[(tile.position - 1) % _tilePalette.length];
    final canDrag = _phase == _RoundPhase.awaitingDrop && !_carBusy;

    final visual = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: 66,
      height: 72,
      decoration: BoxDecoration(
        color: lit ? color : color.withOpacity(0.96),
        borderRadius: BorderRadius.circular(20),
        boxShadow: lit
            ? [BoxShadow(color: color.withOpacity(0.72), blurRadius: 18, spreadRadius: 3)]
            : const [BoxShadow(color: Color(0x22000000), blurRadius: 7, offset: Offset(0, 3))],
        border: Border.all(
          color: lit ? Colors.white : Colors.white.withOpacity(0.78),
          width: lit ? 3 : 1.8,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 7,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _eye(),
                const SizedBox(width: 8),
                _eye(),
              ],
            ),
          ),
          Positioned(
            top: 19,
            child: Container(
              width: 11,
              height: 5,
              decoration: const BoxDecoration(
                color: Colors.transparent,
                border: Border(
                  bottom: BorderSide(color: _ink, width: 1.7),
                ),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(6)),
              ),
            ),
          ),
          Container(
            width: 47,
            height: 31,
            margin: const EdgeInsets.only(top: 25),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: Colors.white, width: 1),
            ),
            child: Text(
              tile.graphemeText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'OpenDyslexic',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _ink,
                height: 1.0,
              ),
            ),
          ),
          Positioned(
            right: -5,
            bottom: -5,
            child: Container(
              width: 23,
              height: 23,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 1.5),
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.volume_up_rounded, size: 13, color: _ink),
            ),
          ),
        ],
      ),
    );

    final tappable = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _onTileTap(tile),
      child: visual,
    );

    if (!canDrag) return tappable;

    return Draggable<PhonemeTile>(
      data: tile,
      maxSimultaneousDrags: 1,
      feedback: Material(
        color: Colors.transparent,
        child: Transform.scale(scale: 1.06, child: visual),
      ),
      childWhenDragging: Opacity(opacity: 0.28, child: visual),
      child: tappable,
    );
  }

  Widget _eye() => Container(
    width: 6,
    height: 6,
    decoration: const BoxDecoration(color: Color(0xFF3E3226), shape: BoxShape.circle),
  );

  Widget _buildPictureOption(SoundSmashRound round, int idx) {
    final option = round.pictureOptions[idx];
    final showFeedback = _phase == _RoundPhase.roundFeedback;
    final isCorrectOption = idx == round.correctOptionIndex;
    final isSelected = _selectedPictureIdx == idx;

    Color borderColor = const Color(0xFFCBD5E1);
    if (showFeedback) {
      if (isCorrectOption) {
        borderColor = _slotFilled;
      } else if (isSelected) {
        borderColor = const Color(0xFFC96A5C);
      }
    }

    return GestureDetector(
      onTap: () => _onPictureTapped(idx),
      child: Container(
        width: _cardSize,
        height: _cardSize,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor, width: 3),
          boxShadow: const [
            BoxShadow(color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 5)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: (option.imageUrl != null && option.imageUrl!.isNotEmpty)
            ? Image.network(
          option.imageUrl!,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _pictureFallback(option.wordText),
        )
            : _pictureFallback(option.wordText),
      ),
    );
  }

  Widget _pictureFallback(String wordText) {
    return Container(
      color: AppColors.dyslexicYellow,
      alignment: Alignment.center,
      child: Text(
        wordText.isNotEmpty ? wordText[0].toUpperCase() : '?',
        style: const TextStyle(
          fontFamily: 'OpenDyslexic',
          fontSize: 32,
          fontWeight: FontWeight.w700,
          color: _ink,
        ),
      ),
    );
  }

  // ── Results screen ────────────────────────────────────────────────

  Widget _buildResultsScreen() {
    final total = _rounds.length;
    final accuracy = total > 0 ? (_correctCount / total) * 100.0 : 0.0;
    final passed = accuracy >= _passThreshold;

    return Column(
      children: [
        _topBar('Results', onBack: _backToLevelSelect),
        Expanded(
          child: SingleChildScrollView(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(passed ? '🏆' : '🌱', style: const TextStyle(fontSize: 64)),
                  const SizedBox(height: 16),
                  Text(
                    passed ? 'Chest unlocked!' : 'So close — try again!',
                    style: AppTextStyles.h2.copyWith(color: _ink),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$_correctCount / $total correct  (${accuracy.round()}%)',
                    style: AppTextStyles.body.copyWith(color: _ink),
                  ),
                  if (_hintAssistedCount > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      '$_hintAssistedCount round${_hintAssistedCount == 1 ? '' : 's'} used a sound hint',
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 32),
                  _resultButton(
                    'Play Again 🔄',
                        () => _startLevel(_activeLevel),
                    filled: true,
                  ),
                  const SizedBox(height: 12),
                  _resultButton(
                    'Back to Map 🗺️',
                    _backToLevelSelect,
                    filled: false,
                  ),
                  const SizedBox(height: 24),
                  ActivityResultReport(
                    key: ValueKey(_sessionId),
                    sessionId: _sessionId,
                    activityName: 'Sound Smash',
                    levelNumber: _activeLevel,
                    accuracyPercent: accuracy.round(),
                    correctCount: _correctCount,
                    totalCount: total,
                    startedAt: _levelStartedAt,
                  ),
                ],
              ),
            ),
          ),
          ),
        ),
      ],
    );
  }

  Widget _resultButton(String label, VoidCallback onTap, {required bool filled}) {
    return SizedBox(
      width: 240,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: filled ? _chestWood : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: filled ? null : Border.all(color: _chestWood, width: 2),
          ),
          child: Text(
            label,
            style: AppTextStyles.button.copyWith(
              color: filled ? Colors.white : _chestWood,
            ),
          ),
        ),
      ),
    );
  }

  // ── Shared top bar ────────────────────────────────────────────────

  Widget _topBar(String title, {required VoidCallback onBack, Widget? trailing}) {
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
                boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))],
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: _chestWood),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppTextStyles.h4.copyWith(color: _ink),
            ),
          ),
          trailing ?? const SizedBox(width: 34),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// DECORATIVE WIDGETS (pure Flutter, no external image assets required)
// ═══════════════════════════════════════════════════════════════════════

class _HillsPainter extends CustomPainter {
  final Color bottomColor;
  const _HillsPainter({required this.bottomColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = bottomColor;
    final path = Path()
      ..moveTo(0, size.height * 0.52)
      ..quadraticBezierTo(
        size.width * 0.25, size.height * 0.44,
        size.width * 0.5, size.height * 0.52,
      )
      ..quadraticBezierTo(
        size.width * 0.75, size.height * 0.60,
        size.width, size.height * 0.50,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _HillsPainter oldDelegate) => false;
}

/// The car: bigger, rounded cab with a windshield and headlight, a
/// grounding drop shadow, and a little seat where the current passenger
/// letter rides so it's obvious what the car is carrying.
class _CarIcon extends StatelessWidget {
  final String? passengerLetter;
  final bool highlighted;
  final double width;
  final double height;

  const _CarIcon({
    this.passengerLetter,
    this.highlighted = false,
    this.width = 132,
    this.height = 76,
  });

  static const _body = Color(0xFFE8703E);
  static const _bodyDark = Color(0xFFB84F26);
  static const _windshield = Color(0xFFCFEAF2);

  @override
  Widget build(BuildContext context) {
    final w = width;
    final h = height;
    return SizedBox(
      width: w,
      height: h + 12,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: w * 0.10,
            right: w * 0.10,
            bottom: 0,
            child: Container(
              height: 10,
              decoration: BoxDecoration(
                color: const Color(0x332E2318),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 16,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: h * 0.52,
              decoration: BoxDecoration(
                color: _body,
                borderRadius: BorderRadius.circular(h * 0.24),
                border: Border.all(color: _bodyDark, width: 3),
                boxShadow: highlighted
                    ? [const BoxShadow(color: Color(0x774F9FBF), blurRadius: 20, spreadRadius: 5)]
                    : [const BoxShadow(color: Color(0x1F000000), blurRadius: 6, offset: Offset(0, 3))],
              ),
            ),
          ),
          Positioned(
            left: w * 0.24,
            right: w * 0.24,
            bottom: h * 0.44,
            child: Container(
              height: h * 0.42,
              decoration: BoxDecoration(
                color: _body,
                borderRadius: BorderRadius.vertical(top: Radius.circular(h * 0.32)),
                border: Border.all(color: _bodyDark, width: 3),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _windshield,
                    borderRadius: BorderRadius.circular(h * 0.2),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: w * 0.14,
            bottom: h * 0.20,
            child: Row(
              children: [
                _headlightEye(),
                const SizedBox(width: 10),
                _headlightEye(),
              ],
            ),
          ),
          Positioned(
            left: w * 0.05,
            right: w * 0.05,
            bottom: 12,
            child: Container(
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFE7E2D8),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          if (passengerLetter != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: h * 0.88,
              child: Center(
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: _bodyDark, width: 2),
                    boxShadow: const [
                      BoxShadow(color: Color(0x22000000), blurRadius: 5, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Text(
                    passengerLetter!,
                    style: const TextStyle(
                      fontFamily: 'OpenDyslexic',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(left: w * 0.16, bottom: 2, child: _wheel()),
          Positioned(right: w * 0.16, bottom: 2, child: _wheel()),
        ],
      ),
    );
  }

  Widget _headlightEye() => Container(
    width: 12,
    height: 12,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    child: Container(
      width: 6,
      height: 6,
      decoration: const BoxDecoration(color: _ink, shape: BoxShape.circle),
    ),
  );

  Widget _wheel() => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: _ink, shape: BoxShape.circle),
    child: Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(color: Color(0xFF6B5B47), shape: BoxShape.circle),
    ),
  );
}

/// The treasure chest itself — just the wood body and lid. The password
/// slots are a separate widget ([_PasswordPlate]) so they can never force
/// this fixed-width shape to overflow.
class _TreasureChest extends StatelessWidget {
  final bool unlocked;
  final double width;

  const _TreasureChest({required this.unlocked, required this.width});

  static const _wood = Color(0xFFA87849);
  static const _woodDark = Color(0xFF8A5F3B);
  static const _woodDarker = Color(0xFF5B4632);
  static const _metal = Color(0xFFDDBB74);

  @override
  Widget build(BuildContext context) {
    final baseH = width * 0.62;
    final lidH = width * 0.42;

    return SizedBox(
      width: width,
      height: baseH + lidH + 6,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: width * 0.14,
            right: width * 0.14,
            top: lidH * 0.62,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 260),
              opacity: unlocked ? 1 : 0,
              child: Container(
                height: 16,
                decoration: BoxDecoration(
                  color: const Color(0xFF2E2318),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: baseH,
              decoration: BoxDecoration(
                color: _wood,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _woodDarker, width: 3),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: width * 0.34,
                    top: 6,
                    bottom: 6,
                    child: Container(width: 2, color: _woodDark.withOpacity(0.6)),
                  ),
                  Positioned(
                    left: width * 0.66,
                    top: 6,
                    bottom: 6,
                    child: Container(width: 2, color: _woodDark.withOpacity(0.6)),
                  ),
                  ..._corner(top: true, left: true),
                  ..._corner(top: true, left: false),
                  ..._corner(top: false, left: true),
                  ..._corner(top: false, left: false),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: baseH - 8,
            child: AnimatedRotation(
              turns: unlocked ? -0.065 : 0,
              alignment: Alignment.bottomLeft,
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutBack,
              child: Container(
                height: lidH,
                decoration: BoxDecoration(
                  color: _woodDark,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(width * 0.5)),
                  border: Border.all(color: _woodDarker, width: 3),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      width: width * 0.36,
                      height: 3,
                      decoration: BoxDecoration(
                        color: _metal.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(2),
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
  }

  List<Widget> _corner({required bool top, required bool left}) {
    final bracket = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: _metal,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: _woodDarker, width: 1),
      ),
    );
    return [
      Positioned(
        top: top ? 4 : null,
        bottom: top ? null : 4,
        left: left ? 4 : null,
        right: left ? null : 4,
        child: bracket,
      ),
    ];
  }
}

/// The "password" — the phoneme slots, styled like a combination lock
/// plate. Sized entirely from its own content, so it can never overflow;
/// on words with many slots (Levels 2/3) it just spills a little past
/// the chest's wood on each side rather than crashing or clipping.
class _PasswordPlate extends StatelessWidget {
  final List<PhonemeTile?> slots;
  final int activeIndex;
  final int? flashIndex;

  const _PasswordPlate({
    required this.slots,
    required this.activeIndex,
    required this.flashIndex,
  });

  static const _metal = Color(0xFFDDBB74);

  static double _slotSize(int count) => count > 4 ? 20.0 : 25.0;

  static double widthFor(int count) {
    final slotSize = _slotSize(count);
    const hPadding = 14.0; // 7 * 2
    const border = 4.0; // 2 * 2
    final gaps = (count - 1).clamp(0, 100) * 4.0;
    return hPadding + border + count * slotSize + gaps;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF3E3226),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _metal, width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < slots.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            _slotBox(i),
          ],
        ],
      ),
    );
  }

  Widget _slotBox(int i) {
    final filled = slots[i];
    final isActive = i == activeIndex;
    final isFlashing = flashIndex == i;
    final size = _slotSize(slots.length);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isFlashing
            ? const Color(0xFFE9A9A0)
            : (filled != null ? const Color(0xFF7BAE7F) : const Color(0xFF4A3B2A)),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isFlashing
              ? const Color(0xFFC96A5C)
              : (isActive ? const Color(0xFF4F9FBF) : _metal),
          width: isActive ? 2.4 : 1.4,
        ),
      ),
      alignment: Alignment.center,
      child: filled != null
          ? Text(
        filled.graphemeText,
        style: TextStyle(
          fontFamily: 'OpenDyslexic',
          fontSize: slots.length > 4 ? 11 : 13,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      )
          : null,
    );
  }
}

/// A small pulsing speaker bubble shown near the chest while the full
/// word plays for the first time (between sequencing and picture choice).
class _PulsingSpeaker extends StatelessWidget {
  const _PulsingSpeaker();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.85, end: 1.15),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOut,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        width: 30,
        height: 30,
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: const Icon(Icons.volume_up_rounded, size: 16, color: Color(0xFF3E3226)),
      ),
    );
  }
}

/// The winding track — a single solid warm-tan color, smoothly curved,
/// with a soft darker edge for a little depth. Clean and quiet, so the
/// car and letters stay the visual focus.
class _RoadPainter extends CustomPainter {
  final List<Offset> waypoints;
  const _RoadPainter({required this.waypoints});

  static const _roadColor = Color(0xFFE3D2A9);
  static const _roadEdge = Color(0xFFD2BD8C);
  static const _bandWidth = 46.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (waypoints.length < 2) return;

    final full = _pathFromWaypoints(waypoints);

    final edgePaint = Paint()
      ..color = _roadEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = _bandWidth + 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(full, edgePaint);

    final fillPaint = Paint()
      ..color = _roadColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = _bandWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(full, fillPaint);
  }

  @override
  bool shouldRepaint(covariant _RoadPainter oldDelegate) {
    if (oldDelegate.waypoints.length != waypoints.length) return true;
    for (int i = 0; i < waypoints.length; i++) {
      if (oldDelegate.waypoints[i] != waypoints[i]) return true;
    }
    return false;
  }
}


/// A compact instruction badge so the child knows what to do without
/// turning the activity into a text-heavy screen.
class _InstructionBanner extends StatelessWidget {
  final _RoundPhase phase;
  const _InstructionBanner({required this.phase});

  @override
  Widget build(BuildContext context) {
    final isHint = phase == _RoundPhase.hintPlaying;
    final title = isHint ? 'LISTEN CLOSELY' : 'SOUND SMASH';
    final subtitle = isHint
        ? 'Remember the order — each sound lights up.'
        : 'Drop the passengers to their destination.';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE0C99D), width: 1.4),
        boxShadow: const [
          BoxShadow(color: Color(0x18000000), blurRadius: 7, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: Color(0xFFDDEEDB),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.volume_up_rounded,
              size: 19,
              color: _ink,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.body.copyWith(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  subtitle,
                  style: AppTextStyles.bodySmall.copyWith(color: _ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The hint icon — appears after any wrong drop. Tapping it plays the
/// slow phoneme-blend replay (never the full word name), then it
/// disappears until the next miss.
class _HintIcon extends StatelessWidget {
  final VoidCallback onTap;
  const _HintIcon({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.7, end: 1.0),
        duration: const Duration(milliseconds: 320),
        curve: Curves.elasticOut,
        builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFFFFE9A8),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFE0B94D), width: 2),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
            ],
          ),
          alignment: Alignment.center,
          child: const Text('💡', style: TextStyle(fontSize: 17)),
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
  final bool playable;
  final VoidCallback? onTap;

  const _LevelCard({
    required this.levelNumber,
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.unlocked,
    required this.playable,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = !unlocked || !playable;
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: disabled ? 0.55 : 1.0,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 4)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.dyslexicGreen,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  unlocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                  color: const Color(0xFF3E3226),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTextStyles.h4),
                    Text(
                      !unlocked
                          ? 'Locked'
                          : (playable ? subtitle : 'Coming soon'),
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ),
              ),
              if (unlocked && playable) const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}