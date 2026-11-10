// lib/screens/child/sound_to_spell_screen.dart
//
// "Sound to Spell" — Spelling/Encoding activity #9, built to the final
// design doc. The child is given a word and spells it themselves while a
// magic plant grows one correct letter at a time: a leaf per letter, and the
// flower opens when the whole word is right.
//
// Help fades across every round of 10, exactly as the doc specifies:
//   items 1-4   every letter given as scrambled tiles
//   items 5-7   one tile missing, always the VOWEL — the hardest part to
//               hold onto by ear, so testing it specifically means something
//   items 8-10  no letter bank at all: type the word. Level 1 instead gets a
//               jumbled pile with the vowel missing, since a 5-6 year old
//               shouldn't be made to free-spell.
//
// Wrong answers are never a dead stop: the plant pauses, the word is broken
// into its sounds as a hint, and a second miss reveals the spelling — the
// plant still grows either way, but the attempt is logged as assisted or
// revealed so only unaided spelling counts toward advancing.
//
// AUDIO: the word is HEARD, not shown — the whole point of the activity is
// building the sound-to-letter link, which reading the word off the screen
// would bypass entirely. The word plays when it appears and can be replayed
// on demand; a first wrong attempt auto-plays the word broken into its
// sounds, slowly, exactly as the doc specifies.
//
// The one exception is a word with no recording yet: it is shown instead of
// played, because a child who can neither hear nor see the word has no way
// to answer at all.
//
// Word content lives in the shared `words`/`activity_words` tables — see
// supabase_scripts/sound_to_spell_seed.sql. Progress goes through the shared
// activity_* tables via ActivityService. No new tables.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/activity_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/letter_sounds.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import '../../../services/word_audio_service.dart';
import '../../../widgets/level_path_widget.dart';
import '../../../widgets/success_modal.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../theme/app_theme.dart' show AppNav;
import '../../../widgets/activity_result_report.dart';

/// Set true to show every word written instead of playing it — a stand-in
/// for when the bank has no recordings. With recordings in place this stays
/// false: a word with no audio still falls back to being shown, per word.
const bool _revealWordInsteadOfAudio = false;

const List<String> _plantAssets = [
  'assets/images/plant_sprout.png',
  'assets/images/plant_bud.png',
  'assets/images/plant_bloom.png',
];
const String _gardenAsset = 'assets/images/plant_garden.png';

/// Reused from Beat Your Score for the per-word progress trail — the same
/// flower the child already knows from the other reading game.
const String _flowerClosedAsset =
    'assets/images/beat_your_score_flower_closed.png';
const String _flowerOpenAsset = 'assets/images/beat_your_score_flower_open.png';

enum _Phase { loading, levelSelect, playing, levelDone }

enum _Mastery { independent, assisted, revealed }

/// Which help tier an item (0-indexed within its round of 10) falls in.
enum _Tier { allLetters, vowelMissing, noBank }

class SoundToSpellScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final VoidCallback? onComplete;

  const SoundToSpellScreen({super.key, this.onBack, this.onComplete});

  @override
  State<SoundToSpellScreen> createState() => _SoundToSpellScreenState();
}

class _SoundToSpellScreenState extends State<SoundToSpellScreen>
    with SingleTickerProviderStateMixin {
  static const String _activityCode = 'sound_to_spell';
  static const String _activityName = 'Sound to Spell';
  static const String _activityDomain = 'spelling_encoding';
  static const int _wordsPerRound = 10;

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
  DateTime? _wordShownAt;

  static const List<String> _vowels = ['a', 'e', 'i', 'o', 'u'];

  /// How long the revealed spelling stays up before the round moves on.
  static const Duration _revealHold = Duration(seconds: 3);

  // Per-word working state
  List<String?> _slots = [];
  List<String> _tray = [];

  /// Slots the tier filled in for the child. They aren't the child's to move,
  /// and they don't count toward growing the plant.
  Set<int> _given = {};
  final TextEditingController _typed = TextEditingController();
  int _attemptStage = 0; // 0 = first try, 1 = after the sound hint
  bool _revealed = false;
  bool _wordDone = false;
  bool _showHintSounds = false;

  /// Whether the hint actually produced audio. When it did, the sounds are
  /// only heard; when it couldn't, the written breakdown stands in.
  bool _hintPlayed = false;
  String? _message;

  late final AnimationController _bloom;

  // Tallies for the advance rule
  int _independentCount = 0;
  int _mediumIndependent = 0;
  int _hardIndependent = 0;

  int _accuracyPercent = 0;
  bool _passed = false;
  bool _showSuccessModal = false;

  @override
  void initState() {
    super.initState();
    _bloom = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _init();
  }

  @override
  void dispose() {
    _bloom.dispose();
    _typed.dispose();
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
            'screen': 'sound_to_spell_level_select', // change per game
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
        _error =
        child == null ? 'No child profile found for this account yet.' : null;
        _phase = _Phase.levelSelect;
        context.read<CompanionController>().updateScreenContext({
          'screen': 'sound_to_spell_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load Sound to Spell: $e';
        _phase = _Phase.levelSelect;
        context.read<CompanionController>().updateScreenContext({
          'screen': 'sound_to_spell_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    }
  }

  // ── Round flow ────────────────────────────────────────────────

  BankWord get _word => _words[_index];
  String get _target => _word.text.toLowerCase();

  _Tier _tierFor(int index) {
    if (index < 4) return _Tier.allLetters;
    if (index < 7) return _Tier.vowelMissing;
    return _Tier.noBank;
  }

  _Tier get _tier => _tierFor(_index);

  /// Level 1 never demands free spelling: its hardest tier is a jumbled pile
  /// with the vowel missing rather than an empty box.
  bool get _isTypingItem =>
      _tier == _Tier.noBank && (_selectedLevel ?? 1) != 1;

  Future<void> _startLevel(int level) async {
    _levelStartedAt = DateTime.now();
    if (level > _unlockedLevel || _childId == null || _activityId == null) {
      return;
    }

    final picked = await ActivityService.pickSessionWords(
      activityId: _activityId!,
      childId: _childId!,
      levelNumber: level,
      count: _wordsPerRound,
    );

    if (picked.isEmpty) {
      if (!mounted) return;
      setState(() => _error = 'No words are set up for Level $level yet — '
          'ask an adult to run the word bank setup.');
      return;
    }

    // Pull the round's clips down up front so the first word speaks at once.
    WordAudioService.prefetch(picked);
    final withAudio = picked.where((w) => w.hasWordAudio).length;
    final withSounds = picked.where((w) => w.hasSoundAudio).length;
    debugPrint('[SoundToSpell] level $level: ${picked.length} words, '
        '$withAudio with a recording, $withSounds with sound clips');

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
      _independentCount = 0;
      _mediumIndependent = 0;
      _hardIndependent = 0;
      _sessionId = sessionId;
      _showSuccessModal = false;
      _phase = _Phase.playing;
    });
    _prepareWord();
  }

  /// The index of the vowel letter that gets withheld in the middle tier.
  int _vowelIndex(String word) {
    for (int i = 0; i < word.length; i++) {
      if ('aeiou'.contains(word[i])) return i;
    }
    return -1;
  }

  void _prepareWord() {
    final startedAt = _index;
    final target = _target;
    final tier = _tier;

    context.read<CompanionController>().updateScreenContext({
      'screen': 'sound_to_spell',
      'level': _selectedLevel,
      'word': target,
      'wordNumber': _index + 1,
      'totalWords': _words.length,
    });

    setState(() {
      _attemptStage = 0;
      _revealed = false;
      _wordDone = false;
      _showHintSounds = false;
      _hintPlayed = false;
      _message = null;
      _typed.clear();
      _bloom.reset();
      WordAudioService.stop();
      _wordShownAt = DateTime.now();

      _slots = List<String?>.filled(target.length, null);

      _given = {};

      switch (tier) {
        case _Tier.allLetters:
        // Every letter, scrambled — just put them in order.
          _tray = target.split('')..shuffle();
          break;

        case _Tier.vowelMissing:
        // The word is laid out with the vowel space empty, and the choice
        // offered is the five vowels: the child has to decide WHICH vowel
        // that sound is, which is the point of this tier.
          final vi = _vowelIndex(target);
          if (vi >= 0) {
            for (int i = 0; i < target.length; i++) {
              if (i != vi) {
                _slots[i] = target[i];
                _given.add(i);
              }
            }
            _tray = _vowels.toList()..shuffle();
          } else {
            // No vowel letter at all (shouldn't happen) — fall back to the
            // easy tier rather than showing an unsolvable board.
            _tray = target.split('')..shuffle();
          }
          break;

        case _Tier.noBank:
          if (_isTypingItem) {
            _tray = [];
          } else {
            // Level 1's hardest tier: a jumbled pile with nothing placed. The
            // word's own letters are there minus its vowel, plus all five
            // vowels to choose from — so it stays solvable while still making
            // the child pick the vowel themselves.
            final vi = _vowelIndex(target);
            final letters = target.split('');
            if (vi >= 0) letters.removeAt(vi);
            _tray = [...letters, ..._vowels]..shuffle();
          }
          break;
      }
    });

    // Say the word. A short beat first so it doesn't collide with the tail
    // of the previous word's celebration.
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted || _index != startedAt) return;
      _sayWord();
    });
  }

  /// Plays the word itself. Used when it first appears and by the replay
  /// button — the child can hear it as many times as they need.
  void _sayWord() {
    if (!_word.hasWordAudio) return;
    WordAudioService.play(_word.audioUrl);
  }

  bool get _allSlotsFilled =>
      _slots.isNotEmpty && _slots.every((s) => s != null);

  /// Correct letters the CHILD placed. Letters the tier handed them don't
  /// grow the plant — otherwise the vowel tier would start almost fully
  /// grown before the child had done anything.
  int get _correctLetterCount {
    var n = 0;
    for (int i = 0; i < _slots.length && i < _target.length; i++) {
      if (_given.contains(i)) continue;
      if (_slots[i] == _target[i]) n++;
    }
    return n;
  }

  /// How many letters this item actually asks the child for.
  int get _lettersToPlace {
    final n = _target.length - _given.length;
    return n <= 0 ? 1 : n;
  }

  void _dropOnSlot(int slotIndex, String letter) {
    if (_wordDone) return;
    setState(() {
      final existing = _slots[slotIndex];
      if (existing != null) _tray.add(existing);
      _slots[slotIndex] = letter;
      _tray.remove(letter);
      _message = null;
    });
    if (_allSlotsFilled) {
      Future.delayed(const Duration(milliseconds: 350), () {
        if (!mounted || _wordDone || !_allSlotsFilled) return;
        _check(_slots.join());
      });
    }
  }

  void _returnSlot(int slotIndex) {
    if (_wordDone) return;
    final letter = _slots[slotIndex];
    if (letter == null) return;
    // In the vowel-missing tier the pre-placed letters aren't the child's.
    if (_given.contains(slotIndex)) return;
    setState(() {
      _slots[slotIndex] = null;
      _tray.add(letter);
      _message = null;
    });
  }

  void _submitTyped() {
    if (_wordDone) return;
    final guess = _typed.text.trim().toLowerCase();
    if (guess.isEmpty) return;
    _check(guess);
  }

  void _check(String attempt) {
    final correct = attempt.toLowerCase() == _target;

    debugPrint('[SoundToSpell] target="$_target" attempt="$attempt" '
        'stage=$_attemptStage correct=$correct');

    if (correct) {
      if (_attemptStage == 0) {
        context.read<CompanionController>().reportCorrectAnswer();
      }
      _finish(
        mastery: _attemptStage == 0 ? _Mastery.independent : _Mastery.assisted,
        attempt: attempt,
      );
      return;
    }

    if (_attemptStage == 0) {
      context.read<CompanionController>().reportWrongAnswer();
      // Never a red X — the plant just pauses while the word is sounded out.
      setState(() {
        _attemptStage = 1;
        _message = 'Listen to the sounds and try again';
      });
      _showSoundHint();
      _clearForRetry();
    } else {
      // Second miss: show the spelling, let the plant grow anyway.
      setState(() {
        _revealed = true;
        _message = 'It is spelled  ${_target.toUpperCase().split('').join(' ')}';
        for (int i = 0; i < _slots.length; i++) {
          _slots[i] = _target[i];
        }
        _typed.text = _target;
      });
      // Hold the answer on screen long enough to actually be read and taken
      // in. This is the one moment the child is being shown the spelling
      // they couldn't produce, so it is the moment most worth lingering on.
      Future.delayed(_revealHold, () {
        if (!mounted) return;
        _finish(mastery: _Mastery.revealed, attempt: attempt);
      });
    }
  }

  /// Puts the child's own letters back so they can try again, keeping any
  /// pre-placed ones the tier gave them.
  void _clearForRetry() {
    setState(() {
      if (_isTypingItem) {
        _typed.clear();
        return;
      }
      for (int i = 0; i < _slots.length; i++) {
        if (_given.contains(i)) continue;
        final letter = _slots[i];
        if (letter != null) {
          _tray.add(letter);
          _slots[i] = null;
        }
      }
    });
  }

  /// The doc's hint: the word broken into its sounds, played slowly.
  ///
  /// The sounds are HEARD, not listed on screen — printing them would hand
  /// over the spelling, which is the very thing the child is being asked to
  /// work out. The written breakdown is kept only as a last resort, for a
  /// word that has no clips at all, where otherwise there'd be no hint.
  Future<void> _showSoundHint() async {
    final atIndex = _index;
    setState(() {
      _showHintSounds = true;
      _hintPlayed = false;
    });

    var sounds = _word.sounds;
    if (sounds.isEmpty) {
      sounds = LetterSounds.forWord(
          _target, await ActivityService.fetchPhonemes());
    }
    if (sounds.isEmpty) {
      debugPrint('[SoundToSpell] no sounds for "$_target" — falling back to '
          'the written letter pattern');
      return;
    }
    if (!mounted || _index != atIndex) return;
    setState(() => _hintPlayed = true);

    await WordAudioService.soundOut(
      // audioUrl left out so the whole word is not spoken here: the hint is
      // the sounds, and blending them is the child's job.
      BankWord(
        wordId: _word.wordId,
        text: _target,
        skillTag: _word.skillTag,
        sounds: sounds,
      ),
      shouldContinue: () => mounted && _index == atIndex && !_wordDone,
    );
  }

  void _finish({required _Mastery mastery, required String attempt}) {
    if (_wordDone) return;

    final responseTimeMs = _wordShownAt == null
        ? 0
        : DateTime.now().difference(_wordShownAt!).inMilliseconds;
    final independent = mastery == _Mastery.independent;
    final tag = switch (mastery) {
      _Mastery.independent => 'independent',
      _Mastery.assisted => 'assisted',
      _Mastery.revealed => 'revealed',
    };

    // The doc asks for the child's ACTUAL attempt to be stored, not just
    // right/wrong, so a teacher can see which patterns go astray.
    ActivityService.logAttempt(
      sessionId: _sessionId!,
      skillTag: _word.skillTag.isNotEmpty ? _word.skillTag : SkillTags.soundBasedWriting,
      targetText: _target,
      wasCorrect: independent,
      selectedAnswer: '$tag:${attempt.isEmpty ? "(nothing)" : attempt}',
      responseTimeMs: responseTimeMs,
      wordId: _word.wordId,
    );

    if (independent) {
      _independentCount++;
      if (_tier == _Tier.vowelMissing) _mediumIndependent++;
      if (_tier == _Tier.noBank) _hardIndependent++;
    }

    setState(() {
      _wordDone = true;
      _message = null;
      for (int i = 0; i < _slots.length; i++) {
        _slots[i] = _target[i];
      }
    });
    _bloom.forward(from: 0);

    Future.delayed(const Duration(milliseconds: 2100), () {
      if (!mounted) return;
      if (_index >= _words.length - 1) {
        _finishLevel();
      } else {
        setState(() => _index++);
        _prepareWord();
      }
    });
  }

  Future<void> _finishLevel() async {
    final level = _selectedLevel!;
    final overall = (_independentCount / _words.length) * 100;
    // Same formula as Word Machine, kept consistent across the app.
    final passed =
        overall >= 80 && _mediumIndependent >= 2 && _hardIndependent >= 2;

    final (accuracyPercent, _) = await ActivityService.completeSession(
      sessionId: _sessionId!,
      correctCount: _independentCount,
      totalRounds: _words.length,
      score: _independentCount,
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
    if (_phase != _Phase.playing) {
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
            colors: [Color(0xFFE8F7E4), Color(0xFFDCF0F6), Color(0xFFF4FBEF)],
          ),
        ),
        child: SafeArea(
          child: switch (_phase) {
            _Phase.loading => const Center(
              child: CircularProgressIndicator(color: Color(0xFF4CAF50)),
            ),
            _Phase.levelSelect => _buildLevelSelect(),
            _Phase.playing => _buildPlaying(),
            _Phase.levelDone => _buildLevelDone(),
          },
        ),
      ),
    );
  }

  Widget _buildHeader(String title) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: _handleBack,
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Icon(Icons.arrow_back, color: Color(0xFF4CAF50)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(title,
                style: gameFont(size: 19, weight: FontWeight.w700),
                overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  Widget _buildLevelSelect() {
    return Column(
      children: [
        _buildHeader('Sound to Spell'),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      'Spell the word and watch your magic plant grow — a leaf '
                          'for every letter you get right!',
                      textAlign: TextAlign.center,
                      style: gameFont(size: 17, color: const Color(0xFF6B7280))
                          .copyWith(height: 1.5),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
                      child: Text(_error!,
                          textAlign: TextAlign.center,
                          style: gameFont(
                              size: 13, color: const Color(0xFFDC2626))),
                    ),
                  const SizedBox(height: 12),
                  LevelPathWidget(
                    unlockedLevel: _unlockedLevel,
                    maxLevel: ActivityService.maxLevel,
                    onSelectLevel: _startLevel,
                    stopAssets: _plantAssets,
                    travelerAsset: warriorAsset,
                    travelerLabel: 'You',
                    destinationAsset: _gardenAsset,
                    destinationLabel: 'Your Garden',
                    destinationReachedLabel: 'The whole garden is in bloom!',
                    destinationWidth: 120,
                    destinationHeight: 90,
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

  /// One flower per word in the round, so the child can see how far along
  /// they are — closed for words still to come, open for words already
  /// grown, and the current one lifted and highlighted.
  Widget _buildProgressTrail() {
    return SizedBox(
      height: 40,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_words.length, (i) {
            final done = i < _index || (i == _index && _wordDone);
            final current = i == _index && !_wordDone;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: AnimatedScale(
                scale: current ? 1.25 : 1.0,
                duration: const Duration(milliseconds: 220),
                child: Opacity(
                  opacity: done || current ? 1 : 0.45,
                  child: SizedBox(
                    width: 26,
                    height: 30,
                    child: Image(
                      image: AssetImage(
                          done ? _flowerOpenAsset : _flowerClosedAsset),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildPlaying() {
    return Column(
      children: [
        _buildHeader('Level $_selectedLevel · Word ${_index + 1} of '
            '${_words.length}'),
        const SizedBox(height: 4),
        _buildProgressTrail(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(height: 8),
                        _buildPlant(),
                        const SizedBox(height: 12),
                        _buildWordPrompt(),
                        const SizedBox(height: 14),
                        if (_isTypingItem)
                          _buildTypingArea()
                        else ...[
                          _buildSlots(),
                          const SizedBox(height: 16),
                          _buildTray(),
                        ],
                        const SizedBox(height: 10),
                        _buildMessage(),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// The plant: one leaf per correct letter, flower opening when the word is
  /// finished. Drawn rather than an asset so it can grow smoothly with the
  /// exact letter count of any word.
  Widget _buildPlant() {
    return AnimatedBuilder(
      animation: _bloom,
      builder: (context, _) {
        return SizedBox(
          height: 150,
          width: 220,
          child: CustomPaint(
            painter: _PlantPainter(
              grown: _correctLetterCount,
              total: _lettersToPlace,
              bloom: _wordDone ? Curves.easeOut.transform(_bloom.value) : 0,
            ),
          ),
        );
      },
    );
  }

  /// The word the child has to spell — heard, not seen. A big replay button
  /// lets them listen as often as they like.
  ///
  /// A word with no recording is shown instead: the child has to be able to
  /// get at it somehow, and an unhearable, unreadable word is unanswerable.
  Widget _buildWordPrompt() {
    final canHear = _word.hasWordAudio;
    final mustShow = _revealWordInsteadOfAudio || !canHear;

    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canHear)
              GestureDetector(
                onTap: _sayWord,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4CAF50),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF4CAF50).withValues(alpha: 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.volume_up,
                          color: Colors.white, size: 30),
                      const SizedBox(width: 10),
                      Text('Hear the word',
                          style: gameFont(
                              size: 15,
                              weight: FontWeight.w700,
                              color: Colors.white)),
                    ],
                  ),
                ),
              ),
            if (mustShow) ...[
              if (canHear) const SizedBox(width: 12),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border:
                  Border.all(color: const Color(0xFFA7D9A0), width: 3),
                ),
                child: Text(
                  _target,
                  style: const TextStyle(
                    fontFamily: 'OpenDyslexic',
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                    color: Color(0xFF1B5E20),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _showHintSounds
              ? (_hintPlayed
          // The sounds are playing — say what to do with them, don't
          // spell the word out in writing.
              ? 'Listen to the sounds carefully to make the word'
              : 'Sounds:  ${_soundPattern()}')
              : switch (_tier) {
            _Tier.allLetters => 'Listen, then put the letters in order',
            _Tier.vowelMissing => 'One letter is missing — which one?',
            _Tier.noBank => _isTypingItem
                ? 'Listen, then spell the whole word'
                : 'Listen, then pick the letters that spell it',
          },
          textAlign: TextAlign.center,
          style: gameFont(size: 13, color: const Color(0xFF6B7280)),
        ),
      ],
    );
  }

  /// The word's sound pattern, shown alongside the audio hint (and used on
  /// its own when a word has no recordings yet).
  String _soundPattern() {
    final sounds = _word.sounds;
    if (sounds.isNotEmpty) {
      return sounds.map((s) => s.grapheme.isEmpty ? s.ipaSymbol : s.grapheme)
          .join(' - ');
    }
    return LetterSounds.chunk(_target).join(' - ');
  }

  Widget _buildSlots() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: List.generate(_slots.length, (i) {
        final letter = _slots[i];
        final fixed = _given.contains(i);
        return DragTarget<String>(
          onWillAcceptWithDetails: (_) => !fixed && !_wordDone,
          onAcceptWithDetails: (d) => _dropOnSlot(i, d.data),
          builder: (context, candidate, rejected) {
            return GestureDetector(
              onTap: letter == null ? null : () => _returnSlot(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 52,
                height: 62,
                decoration: BoxDecoration(
                  color: _wordDone
                      ? const Color(0xFFDCF5D8)
                      : (fixed
                      ? const Color(0xFFF1F5F9)
                      : (letter != null
                      ? Colors.white
                      : const Color(0xFFF9FAFB))),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _wordDone
                        ? const Color(0xFF4CAF50)
                        : (candidate.isNotEmpty
                        ? const Color(0xFF3B82F6)
                        : (fixed
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFFA7D9A0))),
                    width: 3,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  letter?.toUpperCase() ?? '',
                  style: TextStyle(
                    fontFamily: 'OpenDyslexic',
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: fixed
                        ? const Color(0xFF64748B)
                        : const Color(0xFF1B5E20),
                  ),
                ),
              ),
            );
          },
        );
      }),
    );
  }

  Widget _buildTray() {
    if (_tray.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: _tray.map((letter) {
        return Draggable<String>(
          data: letter,
          feedback: Material(
            color: Colors.transparent,
            child: _letterTile(letter, dragging: true),
          ),
          childWhenDragging:
          Opacity(opacity: 0.3, child: _letterTile(letter)),
          child: _letterTile(letter),
        );
      }).toList(),
    );
  }

  Widget _letterTile(String letter, {bool dragging = false}) {
    return Container(
      width: 50,
      height: 58,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF4CAF50), width: 3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dragging ? 0.22 : 0.08),
            blurRadius: dragging ? 14 : 4,
            offset: Offset(0, dragging ? 6 : 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        letter.toUpperCase(),
        style: const TextStyle(
          fontFamily: 'OpenDyslexic',
          fontSize: 25,
          fontWeight: FontWeight.w800,
          color: Color(0xFF1B5E20),
        ),
      ),
    );
  }

  Widget _buildTypingArea() {
    return Column(
      children: [
        SizedBox(
          width: 280,
          child: TextField(
            controller: _typed,
            autocorrect: false,
            enableSuggestions: false,
            enabled: !_wordDone,
            textCapitalization: TextCapitalization.none,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
            ],
            onSubmitted: (_) => _submitTyped(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'OpenDyslexic',
              fontSize: 26,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
              color: Color(0xFF1B5E20),
            ),
            decoration: InputDecoration(
              hintText: 'spell it here',
              hintStyle: gameFont(size: 15, color: const Color(0xFFB6BECF)),
              filled: true,
              fillColor: Colors.white,
              contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                const BorderSide(color: Color(0xFFA7D9A0), width: 2),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                const BorderSide(color: Color(0xFF4CAF50), width: 3),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: _wordDone ? null : _submitTyped,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF4CAF50),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 13),
          ),
          child: Text('Grow it',
              style: gameFont(
                  size: 15, weight: FontWeight.w700, color: Colors.white)),
        ),
      ],
    );
  }

  Widget _buildMessage() {
    if (_wordDone) {
      return Column(
        children: [
          Text(
            _revealed
                ? 'The plant still grows — you will get it next time!'
                : 'Beautiful! It bloomed!',
            textAlign: TextAlign.center,
            style: gameFont(
                size: 15,
                weight: FontWeight.w700,
                color: const Color(0xFF2E7D32)),
          ),
          // Keep the spelling in front of the child through the celebration
          // too, not just during the reveal itself.
          if (_revealed) ...[
            const SizedBox(height: 4),
            Text(
              _target.toUpperCase().split('').join(' '),
              style: const TextStyle(
                fontFamily: 'OpenDyslexic',
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
                color: Color(0xFF1B5E20),
              ),
            ),
          ],
        ],
      );
    }
    if (_message == null) return const SizedBox(height: 22);
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFCD34D), width: 2),
      ),
      child: Text(
        _message!,
        textAlign: TextAlign.center,
        style: gameFont(
            size: 14,
            weight: FontWeight.w600,
            color: const Color(0xFF92400E)),
      ),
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
                          width: 140,
                          height: 130,
                          child: Image(
                            image: AssetImage(_passed
                                ? _gardenAsset
                                : _plantAssets[((_selectedLevel ?? 1) - 1)
                                .clamp(0, _plantAssets.length - 1)]),
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.none,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text('$_accuracyPercent% spelled on your own',
                            style:
                            gameFont(size: 22, weight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        Text(
                          _passed
                              ? 'Your garden grew! The next level is open.'
                              : 'You need 80% on your own, with 2 of 3 right '
                              'in each harder set. Have another go with '
                              'fresh words.',
                          textAlign: TextAlign.center,
                          style: gameFont(
                              size: 14, color: const Color(0xFF6B7280))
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
                                backgroundColor: const Color(0xFF4CAF50),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 26, vertical: 13),
                              ),
                              child: Text('Play again',
                                  style: gameFont(
                                      size: 15,
                                      weight: FontWeight.w700,
                                      color: Colors.white)),
                            ),
                            OutlinedButton(
                              onPressed: () => setState(() {
                                _selectedLevel = null;
                                _phase = _Phase.levelSelect;
                                context.read<CompanionController>().updateScreenContext({
                                  'screen': 'sound_to_spell_level_select', // change per game
                                  'description': 'Child is choosing a level, no round started yet.',
                                });
                              }),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 26, vertical: 13),
                              ),
                              child: Text('Back to levels',
                                  style: gameFont(size: 15)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        ActivityResultReport(
                          key: ValueKey(_sessionId),
                          sessionId: _sessionId,
                          activityName: 'Sound to Spell',
                          levelNumber: _selectedLevel,
                          accuracyPercent: _accuracyPercent,
                          correctCount: _independentCount,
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
          title: 'Your Garden Grew!',
          message:
          'You spelled $_accuracyPercent% of the words all by yourself on Level $_selectedLevel.',
          pointsEarned: _independentCount * 10,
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

/// Draws the growing plant: the stem rises and a leaf unfurls for each
/// correct letter, and the flower opens once the word is complete.
class _PlantPainter extends CustomPainter {
  final int grown;
  final int total;
  final double bloom;

  _PlantPainter({
    required this.grown,
    required this.total,
    required this.bloom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final groundY = size.height - 14;
    final fraction = (grown / total).clamp(0.0, 1.0);

    // Soil
    final soil = Paint()..color = const Color(0xFF8D6E4F);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 46, groundY, 92, 14),
        const Radius.circular(6),
      ),
      soil,
    );

    final stemTop = groundY - (18 + fraction * (size.height - 52));
    final stem = Paint()
      ..color = const Color(0xFF4E9A46)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, groundY), Offset(cx, stemTop), stem);

    // One leaf per correct letter, alternating sides.
    final leaf = Paint()..color = const Color(0xFF74C260);
    final leafEdge = Paint()..color = const Color(0xFF4E9A46);
    for (int i = 0; i < grown; i++) {
      final t = (i + 1) / (total + 1);
      final y = groundY - 18 - t * (groundY - stemTop - 10);
      final left = i.isEven;
      final dir = left ? -1.0 : 1.0;
      final path = Path()
        ..moveTo(cx, y)
        ..quadraticBezierTo(cx + dir * 16, y - 14, cx + dir * 30, y - 4)
        ..quadraticBezierTo(cx + dir * 16, y + 6, cx, y);
      canvas.drawPath(path, leaf);
      canvas.drawPath(path, leafEdge..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
      leafEdge.style = PaintingStyle.fill;
    }

    // Flower — a closed bud that opens into a proper layered blossom.
    final centre = Offset(cx, stemTop - 8);
    if (bloom <= 0) {
      _drawBud(canvas, centre, 8 + fraction * 3);
    } else {
      _drawBlossom(canvas, centre, bloom);
    }
  }

  /// The closed bud: overlapping green sepals rather than a plain dot.
  void _drawBud(Canvas canvas, Offset c, double r) {
    final outer = Paint()..color = const Color(0xFF8FB861);
    final inner = Paint()..color = const Color(0xFFB6D585);
    for (int i = 0; i < 3; i++) {
      final a = -math.pi / 2 + (i - 1) * 0.5;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(a + math.pi / 2);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * 1.1, height: r * 2),
        i == 1 ? inner : outer,
      );
      canvas.restore();
    }
    canvas.drawCircle(c + Offset(0, r * 0.5), r * 0.42,
        Paint()..color = const Color(0xFF7BA855));
  }

  /// An open blossom: two rings of tapered petals, the back ring larger and
  /// deeper so the front ring reads as lifted off it, then a golden centre
  /// with seed dots. Petals are ovals rotated about the centre, which gives
  /// the pointed-tip look a ring of circles can't.
  void _drawBlossom(Canvas canvas, Offset c, double t) {
    final open = Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
    final len = 12 + 12 * open;

    void ring(int count, double phase, double scale, Color colour,
        Color edge) {
      final fill = Paint()..color = colour;
      final line = Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      for (int i = 0; i < count; i++) {
        final a = (i / count) * 2 * math.pi + phase;
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(a);
        // Petal sits out along its own axis, so it tapers toward the middle.
        final rect = Rect.fromCenter(
          center: Offset(0, -len * scale * 0.52),
          width: len * scale * 0.62,
          height: len * scale,
        );
        canvas.drawOval(rect, fill);
        canvas.drawOval(rect, line);
        canvas.restore();
      }
    }

    // Back ring — larger, deeper pink, offset so it peeks between the front
    // petals instead of hiding behind them.
    ring(7, math.pi / 7, 1.0, const Color(0xFFE2749F), const Color(0xFFCB5C8A));
    // Front ring — lighter, slightly smaller.
    ring(6, 0, 0.82, const Color(0xFFFBA7C9), const Color(0xFFE888B2));

    // A soft highlight on the upper petals.
    canvas.drawCircle(c + Offset(-len * 0.18, -len * 0.42), len * 0.16,
        Paint()..color = Colors.white.withValues(alpha: 0.35 * open));

    // Golden centre with a ring and a few seeds.
    final cr = 5.5 + 3.5 * open;
    canvas.drawCircle(c, cr, Paint()..color = const Color(0xFFF6B93B));
    canvas.drawCircle(
      c,
      cr,
      Paint()
        ..color = const Color(0xFFD9902A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    final seed = Paint()..color = const Color(0xFFB4741C);
    for (int i = 0; i < 5; i++) {
      final a = (i / 5) * 2 * math.pi + 0.4;
      canvas.drawCircle(
        c + Offset(math.cos(a) * cr * 0.45, math.sin(a) * cr * 0.45),
        1.1,
        seed,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PlantPainter old) =>
      old.grown != grown || old.bloom != bloom || old.total != total;
}
