// lib/screens/child/word_machine_screen.dart
//
// "Word Machine" — Reading/Decoding activity #8.
//
// The child casts word-magic: small blocks are dropped into a magic bowl and
// fuse into one bigger word. The three levels are three different jobs, and
// the finished word gets more complex at each one:
//
//   Level 1  Two blocks, both given      sun + flower -> sunflower
//   Level 2  One piece placed, three blocks below, one of them fits
//   Level 3  Nothing placed, three spaces, five blocks (two don't belong)
//
// Placing is never punished mid-thought: any block can go into any space, and
// nothing is judged until the child taps "Join them!". Hints only show the
// finished word's PICTURE — never the word, and never by moving a block.
//
// Nothing here uses the microphone — it's drag and tap — so none of the
// speech-recognition issues affecting the reading-aloud games apply.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/activity_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import '../../../widgets/level_path_widget.dart';
import '../../../widgets/success_modal.dart';
import 'word_machine_data.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../theme/app_theme.dart' show AppNav;
import '../../../widgets/activity_result_report.dart';

/// The wizard's tower at the end of the road — reached once all three levels
/// of word-magic are mastered. The traveller is the same Girl Knight from
/// Monster Names, so the child meets a familiar hero.
const String _towerAsset = 'assets/images/word_machine_tower.png';

/// Each level has its own magic vessel: the bowl the blocks are dropped into.
const List<String> _magicAssets = [
  'assets/images/word_machine_cauldron.png',
  'assets/images/word_machine_spellbook.png',
  'assets/images/word_machine_orb.png',
];

/// One accent colour per level, so the three levels don't read as one screen
/// repeated three times.
const List<Color> _levelColors = [
  Color(0xFF6366F1), // indigo
  Color(0xFF0EA5E9), // sky
  Color(0xFFF59E0B), // amber
];

enum _Phase { loading, levelSelect, playing, levelDone }

enum _Mastery { independent, assisted }

class WordMachineScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final VoidCallback? onComplete;

  const WordMachineScreen({
    super.key,
    this.onBack,
    this.onComplete,
  });

  @override
  State<WordMachineScreen> createState() => _WordMachineScreenState();
}

class _WordMachineScreenState extends State<WordMachineScreen>
    with SingleTickerProviderStateMixin {
  static const String _activityCode = 'word_machine';
  static const String _activityName = 'Word Machine';
  static const String _activityDomain = 'reading_decoding';

  _Phase _phase = _Phase.loading;
  String? _error;

  String? _childId;
  String? _activityId;
  int _unlockedLevel = 1;

  int? _selectedLevel;
  List<MachineWord> _round = [];
  int _index = 0;
  String? _sessionId;
  DateTime? _levelStartedAt;
  DateTime? _wordShownAt;

  // Per-word working state
  List<WordPart> _tray = [];
  List<WordPart?> _slots = [];
  bool _usedHint = false;
  bool _wordComplete = false;
  int? _hoveredSlot;

  /// Everything on the play screen is sized from the space actually available,
  /// so a phone never has to scroll to reach the blocks. Set once per build.
  double _k = 1.0;

  /// Blocks can go anywhere; nothing is judged until the child says they are
  /// done, so this holds the outcome of that check.
  List<int> _wrongSlots = [];

  /// The only hint: the finished word's picture. Never the word itself, and
  /// it never moves a block for the child.
  bool _pictureHint = false;
  String? _message;

  late final AnimationController _mergeController;

  int _independentCount = 0;
  int _accuracyPercent = 0;
  bool _passed = false;
  bool _showSuccessModal = false;

  @override
  void initState() {
    super.initState();
    _mergeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _init();
  }

  @override
  void dispose() {
    _mergeController.dispose();
    super.dispose();
  }

  Color get _accent =>
      _levelColors[((_selectedLevel ?? 1) - 1).clamp(0, _levelColors.length - 1)];

  String get _vesselAsset =>
      _magicAssets[((_selectedLevel ?? 1) - 1).clamp(0, _magicAssets.length - 1)];

  // ── Load ──────────────────────────────────────────────────────

  Future<void> _init() async {
    try {
      final user = authService.currentUser;
      if (user == null) {
        setState(() {
          _error = 'Please log in to play.';
          _phase = _Phase.levelSelect;
          context.read<CompanionController>().updateScreenContext({
            'screen':'word_machine_level_select', // change per game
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
          'screen': 'word_machine_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load Word Machine: $e';
        _phase = _Phase.levelSelect;
        context.read<CompanionController>().updateScreenContext({
          'screen': 'word_machine_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    }
  }

  // ── Round flow ────────────────────────────────────────────────

  MachineWord get _word => _round[_index];

  Future<void> _startLevel(int level) async {
    _levelStartedAt = DateTime.now();
    if (level > _unlockedLevel || _childId == null || _activityId == null) {
      return;
    }

    final round = WordMachineBank.roundFor(level);
    if (round.isEmpty) {
      setState(() => _error = 'No words are set up for Level $level yet.');
      return;
    }

    final sessionId = await ActivityService.startSession(
      childId: _childId!,
      activityId: _activityId!,
      levelNumber: level,
      totalRounds: round.length,
    );

    if (!mounted) return;
    setState(() {
      _selectedLevel = level;
      _round = round;
      _index = 0;
      _independentCount = 0;
      _sessionId = sessionId;
      _showSuccessModal = false;
      _phase = _Phase.playing;
    });
    _prepareWord();
  }

  /// Builds the spaces and the block tray for this level — this is where the
  /// three levels actually differ.
  void _prepareWord() {
    final word = _word;
    final level = _selectedLevel ?? 1;

    context.read<CompanionController>().updateScreenContext({
      'screen': 'word_machine',
      'level': level,
      'word': word.full,
      'wordNumber': _index + 1,
      'totalWords': _round.length,
    });

    setState(() {
      _usedHint = false;
      _wordComplete = false;
      _hoveredSlot = null;
      _wrongSlots = [];
      _pictureHint = false;
      _message = null;
      _mergeController.reset();
      _wordShownAt = DateTime.now();

      switch (level) {
        case 1:
        // Two blocks, both given.
          _slots = List<WordPart?>.filled(word.parts.length, null);
          _tray = List<WordPart>.from(word.parts)..shuffle();
          break;

        case 2:
        // One piece already placed; three blocks below, one of them fits.
          _slots = List<WordPart?>.from(word.parts);
          _slots[word.choosePartIndex] = null;
          _tray = <WordPart>[
            word.parts[word.choosePartIndex],
            ...word.distractors.take(2),
          ]..shuffle();
          break;

        default:
        // Nothing placed: three spaces, five blocks, two of which belong to
        // no part of this word.
          _slots = List<WordPart?>.filled(word.parts.length, null);
          final decoys = WordMachineBank.decoyParts
              .where((d) => !word.partTexts.contains(d.text))
              .toList()
            ..shuffle();
          _tray = <WordPart>[...word.parts, ...decoys.take(2)]..shuffle();
          break;
      }
    });
  }

  bool get _allSlotsFilled =>
      _slots.isNotEmpty && _slots.every((s) => s != null);

  bool get _orderIsCorrect {
    final want = _word.partTexts;
    if (_slots.length != want.length) return false;
    for (int i = 0; i < want.length; i++) {
      if (_slots[i]?.text != want[i]) return false;
    }
    return true;
  }

  /// Any block is allowed into any space — the child builds the whole word
  /// first and only then finds out whether it worked.
  void _dropOnSlot(int slotIndex, WordPart part) {
    if (_wordComplete) return;
    setState(() {
      final existing = _slots[slotIndex];
      if (existing != null) _tray.add(existing);
      _slots[slotIndex] = part;
      _tray.removeWhere((p) => p.text == part.text);
      _hoveredSlot = null;
      _wrongSlots = [];
      _message = null;
    });

    // Every space is full — the child has finished placing, so now it gets
    // judged on its own. A short beat first, so they see their whole word.
    if (_allSlotsFilled) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (!mounted || _wordComplete || !_allSlotsFilled) return;
        _checkPlacement();
      });
    }
  }

  void _returnSlotToTray(int slotIndex) {
    if (_wordComplete) return;
    final part = _slots[slotIndex];
    if (part == null) return;
    setState(() {
      _slots[slotIndex] = null;
      _tray.add(part);
      _wrongSlots = [];
      _message = null;
    });
  }

  /// The child says the word is built. Only now is it judged.
  void _checkPlacement() {
    if (_wordComplete || !_allSlotsFilled) return;

    if (_orderIsCorrect) {
      if (!_usedHint) {
        context.read<CompanionController>().reportCorrectAnswer();
      }
      _completeWord();
      return;
    }

    context.read<CompanionController>().reportWrongAnswer();

    final want = _word.partTexts;
    final wrong = <int>[];
    for (int i = 0; i < want.length; i++) {
      if (_slots[i]?.text != want[i]) wrong.add(i);
    }

    setState(() {
      _usedHint = true; // needing a second go counts as assisted
      _wrongSlots = wrong;
      _message = wrong.length == 1
          ? 'So close! One block is in the wrong space.'
          : 'Not quite — ${wrong.length} blocks need to move.';
    });

    // Let the child see WHICH blocks were wrong before they float back.
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted || _wordComplete) return;
      setState(() {
        for (final i in _wrongSlots) {
          final piece = _slots[i];
          if (piece != null) {
            _tray.add(piece);
            _slots[i] = null;
          }
        }
        _wrongSlots = [];
        _message = 'Try those spaces again.';
      });
    });
  }

  /// The one hint: show what the finished word looks like, as a picture.
  void _giveHint() {
    setState(() {
      _usedHint = true;
      _pictureHint = true;
      _message = null;
    });
  }

  void _completeWord() {
    if (_wordComplete) return;
    final mastery = _usedHint ? _Mastery.assisted : _Mastery.independent;

    final responseTimeMs = _wordShownAt == null
        ? 0
        : DateTime.now().difference(_wordShownAt!).inMilliseconds;
    final independent = mastery == _Mastery.independent;
    final tag = switch (mastery) {
      _Mastery.independent => 'independent',
      _Mastery.assisted => 'assisted',
    };

    ActivityService.logAttempt(
      sessionId: _sessionId!,
      skillTag: _word.skillTag.isNotEmpty ? _word.skillTag : SkillTags.multisyllabicDecode,
      targetText: _word.full,
      wasCorrect: independent,
      selectedAnswer: '$tag:${_word.full}',
      responseTimeMs: responseTimeMs,
    );

    if (independent) _independentCount++;

    setState(() {
      _wordComplete = true;
      _message = null;
    });
    _mergeController.forward(from: 0);

    Future.delayed(const Duration(milliseconds: 2900), () {
      if (!mounted) return;
      if (_index >= _round.length - 1) {
        _finishRound();
      } else {
        setState(() => _index++);
        _prepareWord();
      }
    });
  }

  Future<void> _finishRound() async {
    final level = _selectedLevel!;
    final passed = (_independentCount / _round.length) * 100 >= 80;

    final (accuracyPercent, _) = await ActivityService.completeSession(
      sessionId: _sessionId!,
      correctCount: _independentCount,
      totalRounds: _round.length,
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
    final unlockedNow = await ActivityService.getUnlockedLevelSafe(
      childId: _childId!,
      activityId: _activityId!,
      fallback: _unlockedLevel,
    );
    if (!mounted) return;
    setState(() {
      _accuracyPercent = accuracyPercent;
      _passed = passed;
      _unlockedLevel = unlockedNow;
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
            colors: [Color(0xFFE0E7FF), Color(0xFFDBEAFE), Color(0xFFECFEFF)],
          ),
        ),
        child: SafeArea(
          child: switch (_phase) {
            _Phase.loading => const Center(
              child: CircularProgressIndicator(color: Color(0xFF6366F1)),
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
              child: Icon(Icons.arrow_back, color: Color(0xFF6366F1)),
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
        _buildHeader('Word Machine'),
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
                      'Drop word blocks in the magic bowl and watch them join '
                          'into brand-new words!',
                      textAlign: TextAlign.center,
                      style: gameFont(size: 17, color: const Color(0xFF6B7280))
                          .copyWith(height: 1.5),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style:
                        gameFont(size: 13, color: const Color(0xFFDC2626)),
                      ),
                    ),
                  const SizedBox(height: 12),
                  LevelPathWidget(
                    unlockedLevel: _unlockedLevel,
                    maxLevel: ActivityService.maxLevel,
                    onSelectLevel: _startLevel,
                    stopAssets: _magicAssets,
                    travelerAsset: warriorAsset,
                    travelerLabel: 'You',
                    destinationAsset: _towerAsset,
                    destinationLabel: 'Wizard Tower',
                    destinationReachedLabel: 'Master of word magic!',
                    destinationWidth: 96,
                    destinationHeight: 130,
                  ),
                  const SizedBox(height: 18),
                  _buildLevelLegend(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Spells out that the three levels are three different jobs, before the
  /// child picks one.
  Widget _buildLevelLegend() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: List.generate(3, (i) {
          final level = i + 1;
          final locked = level > _unlockedLevel;
          return Opacity(
            opacity: locked ? 0.45 : 1,
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: _levelColors[i].withValues(alpha: 0.45), width: 2),
              ),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _levelColors[i],
                      shape: BoxShape.circle,
                    ),
                    child: Text('$level',
                        style: gameFont(
                            size: 13,
                            weight: FontWeight.w700,
                            color: Colors.white)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(WordMachineBank.themeFor(level),
                            style: gameFont(
                                size: 14, weight: FontWeight.w700)),
                        Text(WordMachineBank.blurbFor(level),
                            style: gameFont(
                                size: 12, color: const Color(0xFF6B7280))),
                      ],
                    ),
                  ),
                  if (locked)
                    const Icon(Icons.lock_outline,
                        size: 17, color: Color(0xFF9CA3AF)),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildPlaying() {
    return Column(
      children: [
        _buildHeader(
            'Level $_selectedLevel · ${WordMachineBank.themeFor(_selectedLevel ?? 1)}'),
        const SizedBox(height: 6),
        _buildProgressTrail(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              _k = _fitScale(box);
              // The scale above sizes everything to fit; the FittedBox is the
              // belt-and-braces guarantee that nothing can ever overflow, on
              // any screen, at any text scale.
              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: math.max(280.0, box.maxWidth - 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildStage(),
                        SizedBox(height: 4 * _k),
                        // Faded rather than removed while the magic plays, so
                        // the layout height never changes and the scene can't
                        // jump size mid-animation.
                        IgnorePointer(
                          ignoring: _wordComplete,
                          child: AnimatedOpacity(
                            opacity: _wordComplete ? 0 : 1,
                            duration: const Duration(milliseconds: 260),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildMessagePanel(),
                                _buildTrayArea(),
                                SizedBox(height: 4 * _k),
                                _buildHelpButtons(),
                              ],
                            ),
                          ),
                        ),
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

  // ── Fitting the whole game on one screen ──────────────────────

  double get _slotSize => (_slots.length >= 3 ? 84.0 : 94.0) * _k;
  double get _blockSize => 84.0 * _k;
  double get _bowlHeight => 104.0 * _k;
  double get _bowlWidth => 96.0 * _k;
  double get _knightHeight => 76.0 * _k;
  double get _knightWidth => 55.0 * _k;
  /// Tall enough for BOTH the row of spaces and the finished-word card that
  /// rises out of the bowl, so neither can overflow it.
  double get _stageBoxHeight => math.max(_slotSize + 28, 148.0 * _k);
  double get _messageHeight => 58.0 * _k;

  /// Shrinks the pot, the knight and the blocks together until everything
  /// fits the screen at once — the child should never scroll to find a block.
  double _fitScale(BoxConstraints box) {
    final avail = box.maxHeight;
    final width = box.maxWidth - 24;
    if (avail <= 0 || width <= 0) return 1.0;

    double k = 1.0;
    // Two passes: the number of tray rows depends on k, and k depends on the
    // number of tray rows.
    for (int pass = 0; pass < 3; pass++) {
      final block = 84.0 * k;
      final perRow = math.max(1, (width / (block + 10)).floor());
      final rows = (_tray.length / perRow).ceil().clamp(1, 4);

      final needed = math.max(94.0 * k + 28, 148.0 * k) + // spaces / word card
          (104.0 * k + 18) + // bowl + its caption
          (58.0 * k) + // hint panel, reserved so it never pushes anything off
          (24 + rows * block + (rows - 1) * 10) + // tray caption + blocks
          56 + // hint button
          (16 * k); // gaps

      final fit = (avail / needed).clamp(0.5, 1.0);
      if ((fit - k).abs() < 0.01) {
        k = fit;
        break;
      }
      k = fit;
    }
    return k;
  }

  Widget _buildProgressTrail() {
    return SizedBox(
      height: 24,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: List.generate(_round.length, (i) {
            final done = i < _index || (i == _index && _wordComplete);
            final current = i == _index && !_wordComplete;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Container(
                width: current ? 15 : 11,
                height: current ? 15 : 11,
                decoration: BoxDecoration(
                  color: done ? _accent : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: done || current ? _accent : const Color(0xFFD1D5DB),
                    width: 2,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  // ── The magic bowl stage ──────────────────────────────────────

  /// The blocks sit above the bowl. When the word is right they fall INTO the
  /// bowl, the bowl bubbles and flashes, and the new word rises out of it.
  Widget _buildStage() {
    return AnimatedBuilder(
      animation: _mergeController,
      builder: (context, _) {
        final t = _wordComplete
            ? Curves.easeOut.transform(_mergeController.value)
            : 0.0;
        final fall = (t / 0.40).clamp(0.0, 1.0); // blocks drop in
        final boil = ((t - 0.28) / 0.34).clamp(0.0, 1.0); // bowl reacts
        final rise = ((t - 0.55) / 0.45).clamp(0.0, 1.0); // word comes out

        // How far the blocks have to travel to reach the mouth of the bowl.
        final drop = _stageBoxHeight / 2 + _bowlHeight * 0.22;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: _stageBoxHeight,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (fall < 1)
                    Opacity(
                      opacity: 1 - fall,
                      child: Transform.translate(
                        offset: Offset(0, drop * fall),
                        child: Transform.scale(
                          scale: 1 - 0.68 * fall,
                          child: _buildSlotsArea(),
                        ),
                      ),
                    ),
                  if (rise > 0)
                    Opacity(
                      opacity: rise,
                      child: Transform.translate(
                        offset: Offset(0, drop * (1 - rise)),
                        child: Transform.scale(
                          scale: 0.35 + 0.65 * rise,
                          child: _buildRevealedWord(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _buildBowlRow(boil),
          ],
        );
      },
    );
  }

  /// The knight beside her magic bowl. [boil] runs 0→1 while the magic works.
  Widget _buildBowlRow(double boil) {
    // A quick shudder as the magic takes hold, settling as it finishes.
    final shake = math.sin(boil * math.pi * 7) * 5 * (1 - boil);
    final active = boil > 0 && boil < 1;

    // The bowl sits dead centre — the blocks fall straight down into it — and
    // the knight stands beside it on the same ground line.
    final knightShift = _bowlWidth / 2 + _knightWidth / 2 + 10 * _k;

    return SizedBox(
      height: _bowlHeight + 18,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          if (boil > 0) ..._bowlSparkles(boil),
          Transform.translate(
            offset: Offset(-knightShift + 8 * boil, -18 - 7 * boil),
            child: SizedBox(
              width: _knightWidth,
              height: _knightHeight,
              child: const Image(
                image: AssetImage(warriorAsset),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(shake, -18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFA855F7)
                        .withValues(alpha: 0.18 + 0.55 * boil),
                    blurRadius: 16 + 28 * boil,
                    spreadRadius: 2 + 8 * boil,
                  ),
                ],
              ),
              child: Transform.scale(
                scale: 1 + 0.16 * boil,
                child: SizedBox(
                  width: _bowlWidth,
                  height: _bowlHeight,
                  child: Image(
                    image: AssetImage(_vesselAsset),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            child: Text(active ? 'magic!' : 'the magic bowl',
                style: gameFont(
                    size: 11,
                    weight: active ? FontWeight.w700 : FontWeight.w400,
                    color: active
                        ? const Color(0xFF7C3AED)
                        : const Color(0xFF9CA3AF))),
          ),
        ],
      ),
    );
  }

  /// Stars boiling up out of the bowl while the two blocks fuse.
  List<Widget> _bowlSparkles(double boil) {
    const count = 9;
    final fade = (1 - (boil - 0.4).clamp(0.0, 1.0) / 0.6).clamp(0.0, 1.0);
    return List.generate(count, (i) {
      final spread = (i - count / 2) * 13.0 * _k;
      final lift = _bowlHeight * 0.78 + _bowlHeight * 0.5 * boil + (i % 3) * 8;
      return Positioned(
        bottom: lift,
        child: Transform.translate(
          offset: Offset(spread, 0),
          child: Opacity(
            opacity: fade * (0.5 + 0.5 * boil),
            child: Text(
              i.isEven ? '✨' : '⭐',
              style: TextStyle(fontSize: (12 + (i % 3) * 6.0) * _k),
            ),
          ),
        ),
      );
    });
  }

  /// The spaces the blocks are dragged into, with a "+" between them.
  Widget _buildSlotsArea() {
    final children = <Widget>[];
    for (int i = 0; i < _slots.length; i++) {
      if (i > 0) {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text('+',
              style: gameFont(
                  size: 22,
                  weight: FontWeight.w700,
                  color: const Color(0xFF94A3B8))),
        ));
      }
      children.add(_buildSlot(i));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: children,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _allSlotsFilled && _wrongSlots.isEmpty
              ? 'Into the bowl they go…'
              : (_slots.where((s) => s == null).length == 1
              ? 'Drag the right block into the space'
              : 'Drag the blocks into the spaces'),
          style: gameFont(size: 12, color: const Color(0xFF9CA3AF)),
        ),
      ],
    );
  }

  Widget _buildSlot(int index) {
    final filled = _slots[index];
    final hovering = _hoveredSlot == index;
    final wrong = _wrongSlots.contains(index);
    // Level 2 pre-places a piece; that one isn't the child's to move.
    final fixed = _selectedLevel == 2 && index != _word.choosePartIndex;
    final size = _slotSize;

    return DragTarget<WordPart>(
      onWillAcceptWithDetails: (details) {
        if (fixed) return false;
        setState(() => _hoveredSlot = index);
        return true;
      },
      onLeave: (_) => setState(() => _hoveredSlot = null),
      onAcceptWithDetails: (details) => _dropOnSlot(index, details.data),
      builder: (context, candidate, rejected) {
        return GestureDetector(
          onTap: (filled == null || fixed) ? null : () => _returnSlotToTray(index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: wrong
                  ? const Color(0xFFFEF3C7)
                  : (fixed
                  ? const Color(0xFFF1F5F9)
                  : (filled != null
                  ? const Color(0xFFEDE9FE)
                  : (hovering
                  ? const Color(0xFFDBEAFE)
                  : Colors.white))),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: wrong
                    ? const Color(0xFFF59E0B)
                    : (fixed
                    ? const Color(0xFF94A3B8)
                    : (filled != null
                    ? const Color(0xFF8B5CF6)
                    : (hovering
                    ? const Color(0xFF3B82F6)
                    : const Color(0xFFCBD5E1)))),
                width: wrong ? 4 : 3,
              ),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(5),
            child: filled == null
                ? Icon(Icons.add_circle_outline,
                color: hovering
                    ? const Color(0xFF3B82F6)
                    : const Color(0xFFCBD5E1),
                size: 26)
                : FittedBox(
              fit: BoxFit.scaleDown,
              child: _partContent(filled),
            ),
          ),
        );
      },
    );
  }

  /// Picture + word (+ meaning label for the changer pieces).
  Widget _partContent(WordPart part, {double scale = 1.0}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(part.emoji, style: TextStyle(fontSize: 28 * scale)),
          const SizedBox(height: 2),
          Text(
            part.text,
            style: TextStyle(
              fontSize: 18 * scale,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF312E81),
            ),
          ),
          if (part.hint != null)
            Text(
              part.hint!,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: gameFont(
                  size: 9.5 * scale, color: const Color(0xFF7C3AED)),
            ),
        ],
      ),
    );
  }

  /// The blocks waiting to be used.
  Widget _buildTrayArea() {
    return Column(
      children: [
        Text(
          _tray.length > _slots.where((s) => s == null).length
              ? 'Place the right blocks to see the magic — not all of them belong!'
              : 'Place these blocks correctly to see the magic!',
          textAlign: TextAlign.center,
          style: gameFont(
              size: 13,
              weight: FontWeight.w600,
              color: const Color(0xFF6B7280)),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: _tray.map((part) {
            return Draggable<WordPart>(
              data: part,
              feedback: Material(
                color: Colors.transparent,
                child: _pieceCard(part, dragging: true),
              ),
              childWhenDragging: Opacity(
                opacity: 0.3,
                child: _pieceCard(part),
              ),
              child: _pieceCard(part),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _pieceCard(WordPart part, {bool dragging = false}) {
    // Changer pieces look different from whole-word pieces, so the child can
    // see at a glance which blocks are words and which are word-changers.
    final affix = part.isAffix;
    return Container(
      width: _blockSize,
      height: _blockSize,
      decoration: BoxDecoration(
        color: affix ? const Color(0xFFFFF7ED) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: affix ? const Color(0xFFFB923C) : const Color(0xFF6366F1),
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dragging ? 0.22 : 0.08),
            blurRadius: dragging ? 14 : 5,
            offset: Offset(0, dragging ? 6 : 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(5),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: _partContent(part),
      ),
    );
  }

  /// The payoff: the new word rising out of the bowl with its own picture.
  Widget _buildRevealedWord() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF8B5CF6), width: 4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFA855F7).withValues(alpha: 0.45),
            blurRadius: 26,
            spreadRadius: 4,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_word.fullEmoji, style: const TextStyle(fontSize: 38)),
          const SizedBox(height: 2),
          Text(
            _word.full,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1E1B4B),
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: 250,
            child: Text(
              _word.meaning,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: gameFont(size: 12, color: const Color(0xFF6B7280)),
            ),
          ),
        ],
      ),
    );
  }

  /// One calm place for the picture hint and "not quite" messages, instead of
  /// blocks jumping around the screen on their own.
  /// Always occupies the same height, so the blocks don't jump down the
  /// screen the moment a hint or a message appears.
  Widget _buildMessagePanel() {
    Widget? panel;

    if (_pictureHint) {
      panel = Container(
        padding: EdgeInsets.symmetric(horizontal: 16 * _k, vertical: 6 * _k),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F3FF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFDDD6FE), width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('You are making this:',
                style: gameFont(
                    size: 13,
                    weight: FontWeight.w600,
                    color: const Color(0xFF5B21B6))),
            SizedBox(width: 12 * _k),
            Text(_word.fullEmoji, style: TextStyle(fontSize: 36 * _k)),
          ],
        ),
      );
    } else if (_message != null) {
      panel = Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: EdgeInsets.symmetric(horizontal: 14 * _k, vertical: 8 * _k),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFCD34D), width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🤔', style: TextStyle(fontSize: 17)),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                _message!,
                style: gameFont(
                    size: 13,
                    weight: FontWeight.w600,
                    color: const Color(0xFF92400E)),
              ),
            ),
          ],
        ),
      );
    }

    // No panel means no empty band under the bowl — the blocks sit close to
    // it. The space it would need is still reserved in the fit calculation,
    // so nothing shifts off-screen when it does appear.
    if (panel == null) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.only(bottom: 6 * _k),
      child: SizedBox(
        height: _messageHeight,
        child: Center(child: panel),
      ),
    );
  }

  Widget _buildHelpButtons() {
    final used = _pictureHint;
    return ElevatedButton.icon(
      onPressed: used ? null : _giveHint,
      icon: Icon(Icons.lightbulb,
          size: 24, color: used ? const Color(0xFF9CA3AF) : Colors.white),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFF59E0B),
        disabledBackgroundColor: const Color(0xFFE5E7EB),
        elevation: used ? 0 : 3,
        padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      label: Text('Hint',
          style: gameFont(
              size: 18,
              weight: FontWeight.w700,
              color: used ? const Color(0xFF9CA3AF) : Colors.white)),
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
                          width: 120,
                          height: 140,
                          child: Image(
                            image:
                            AssetImage(_passed ? _towerAsset : _vesselAsset),
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.none,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text('$_accuracyPercent% joined on your own',
                            style: gameFont(
                                size: 22, weight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        Text(
                          _passed
                              ? 'You need 80% — you got it. The next kind of '
                              'word-magic is open!'
                              : 'You need 80% on your own to move on. Have '
                              'another go with fresh words.',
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
                                backgroundColor: _accent,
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
                                  'screen': 'word_machine_level_select', // change per game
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
                          activityName: 'Word Machine',
                          levelNumber: _selectedLevel,
                          accuracyPercent: _accuracyPercent,
                          correctCount: _independentCount,
                          totalCount: _round.length,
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
          title: 'Word Magic Mastered!',
          message:
          'You joined $_accuracyPercent% of the words all by yourself on Level $_selectedLevel.',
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
