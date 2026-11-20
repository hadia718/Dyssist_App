// lib/screens/child/games/pattern_detective_screen.dart
//
// "Pattern Detective" — Merge A: Same-Look + Pattern Spotter
// Domain 3: Automaticity / RAN (orthographic pattern recognition)

import 'dart:async' show unawaited;
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../services/activity_progress_service.dart';
import '../../../services/activity_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../theme/app_theme.dart' show AppNav;
import '../../../services/activity_run_log.dart';
import '../../../widgets/activity_result_report.dart';

// ─── Models ─────────────────────────────────────────────────────────────────

enum RoundMode { singleSelect, multiSelect }

class PatternOptionItem {
  final String text;
  final TextStyle Function(double fontSize) styleBuilder;
  final bool isCorrect;

  const PatternOptionItem({
    required this.text,
    required this.styleBuilder,
    required this.isCorrect,
  });
}

class PatternRound {
  final String wordId;
  final RoundMode mode;
  final String instruction;
  final String? anchorText;
  final TextStyle Function(double fontSize)? anchorStyleBuilder;
  final List<PatternOptionItem> options;
  final String patternTag;

  const PatternRound({
    required this.wordId,
    required this.mode,
    required this.instruction,
    this.anchorText,
    this.anchorStyleBuilder,
    required this.options,
    required this.patternTag,
  });

  List<int> get correctIndices => [
    for (int i = 0; i < options.length; i++)
      if (options[i].isCorrect) i
  ];
}

class PatternLevel {
  final int number;
  final String title;
  final String subtitle;
  final String emoji;
  final List<PatternRound> rounds;

  const PatternLevel({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.emoji,
    this.rounds = const [],
  });
}

// ─── Font Helpers ──────────────────────────────────────────────────────────

TextStyle _standard(double size) => GoogleFonts.nunito(
  fontSize: size,
  fontWeight: FontWeight.w800,
  color: const Color(0xFF0F172A),
);

TextStyle _cursive(double size) => GoogleFonts.caveat(
  fontSize: size * 1.15,
  fontWeight: FontWeight.w700,
  color: const Color(0xFF0F172A),
);

TextStyle _handwritten(double size) => GoogleFonts.patrickHand(
  fontSize: size,
  color: const Color(0xFF0F172A),
);

TextStyle _stylized(double size) => GoogleFonts.kalam(
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: const Color(0xFF0F172A),
);

TextStyle _mono(double size) => GoogleFonts.robotoMono(
  fontSize: size * 0.9,
  fontWeight: FontWeight.w700,
  color: const Color(0xFF0F172A),
);

// ═══════════════════════════════════════════════════════════════════════════
// PARTICLE ENGINE
// ═══════════════════════════════════════════════════════════════════════════

class _Particle {
  Offset position;
  Offset velocity;
  Color color;
  double radius;
  double opacity;

  _Particle({
    required this.position,
    required this.velocity,
    required this.color,
    required this.radius,
    this.opacity = 1.0,
  });
}

class _ParticleBurstPainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;

  _ParticleBurstPainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    for (var p in particles) {
      final currentPos = Offset(
        p.position.dx + p.velocity.dx * progress * 100,
        p.position.dy +
            p.velocity.dy * progress * 100 +
            (0.5 * 180 * progress * progress),
      );
      final currentOpacity = (1.0 - progress).clamp(0.0, 1.0);

      final paint = Paint()
        ..color = p.color.withOpacity(currentOpacity)
        ..style = PaintingStyle.fill;

      canvas.drawCircle(currentPos, p.radius * (1.0 - progress * 0.3), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ParticleBurstPainter oldDelegate) => true;
}

// ═══════════════════════════════════════════════════════════════════════════
// MAIN SCREEN
// ═══════════════════════════════════════════════════════════════════════════

class PatternDetectiveScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const PatternDetectiveScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<PatternDetectiveScreen> createState() => _PatternDetectiveScreenState();
}

class _PatternDetectiveScreenState extends State<PatternDetectiveScreen>
    with TickerProviderStateMixin {
  static const String _activityCode = 'pattern_detective';
  static const int _roundsPerSession = 8;

  static const _purple = Color(0xFF7C3AED);
  static const _green = Color(0xFF059669);
  static const _blue = Color(0xFF2563EB);
  static const _bgStart = Color(0xFFFAF5FF);
  static const _bgEnd = Color(0xFFFFF7ED);

  static const Map<String, String> _chunkToSkillTag = {
    'th': SkillTags.decodingDigraphTh,
    'ch': SkillTags.decodingDigraphCh,
    'sh': SkillTags.decodingDigraphSh,
    'oo': SkillTags.decodingLongVowel,
    'ay': SkillTags.decodingLongVowel,
    'ing': SkillTags.decodingChunk,
  };

  final List<PatternLevel> _levelDefinitions = const [
    PatternLevel(
      number: 1,
      title: 'Word Match',
      subtitle: 'Same word, different look',
      emoji: '🔍',
    ),
    PatternLevel(
      number: 2,
      title: 'Sharp Eyes',
      subtitle: 'Trickier lookalikes',
      emoji: '🕵️',
    ),
    PatternLevel(
      number: 3,
      title: 'Chunk Hunter',
      subtitle: 'Spot the letter pattern',
      emoji: '🧩',
    ),
  ];

  int _screen = 0; // 0 = select, 1 = play, 2 = results
  int _unlockedLevel = 1;
  bool _loadingProgress = true;
  Map<int, int> _bestScores = {};
  String? _childId;
  String? _activityUUID;
  String? _sessionId;
  DateTime? _levelStartedAt;
  final Stopwatch _roundStopwatch = Stopwatch();

  PatternLevel? _activeLevel;
  int _currentRoundIdx = 0;
  int _correctCount = 0;
  int _totalPossibleCount = 0;
  int _streak = 0;
  int _characterStep = 0;
  Set<int> _selectedIndices = {};
  bool _submitted = false;
  bool? _lastRoundCorrect;

  // Animation Controllers
  late AnimationController _cardCtrl;
  late Animation<double> _cardScale;
  late Animation<Offset> _cardSlide;

  late AnimationController _feedbackCtrl;

  late AnimationController _shakeCtrl;
  late Animation<double> _shakeAnim;

  late AnimationController _pulseCtrl;
  late AnimationController _bgFloatCtrl;

  late AnimationController _particleCtrl;
  List<_Particle> _particles = [];

  // Deliberate distractors mapping for near-miss words (Level 1 & 2)
  static const Map<String, List<String>> _distractorMap = {
    'cat': ['dog', 'car'],
    'sun': ['run', 'sum'],
    'ball': ['bell', 'tall'],
    'fish': ['wish', 'dish'],
    'tree': ['free', 'three'],
    'moon': ['noon', 'moan'],
    'book': ['look', 'boot'],
    'star': ['stair', 'start'],
    'duck': ['luck', 'dusk'],
    'frog': ['from', 'fog'],
    'milk': ['silk', 'mild'],
    'nest': ['best', 'next'],
    'ring': ['sing', 'king'],
    'bear': ['pear', 'dear'],
    'boat': ['coat', 'goat'],
    'cake': ['lake', 'make'],
    'lion': ['line', 'link'],
    'ship': ['shop', 'skip'],
    'bird': ['word', 'bard'],
    'lamp': ['camp', 'damp'],
    'kite': ['bite', 'site'],
    'leaf': ['lead', 'life'],
    'where': ['were', 'wear', 'here'],
    'form': ['from', 'farm', 'foam'],
    'saw': ['was', 'sew', 'law'],
    'quiet': ['quite', 'quilt', 'quiz'],
    'bad': ['dad', 'bed', 'bat'],
    'through': ['thorough', 'though', 'thought'],
    'top': ['pot', 'tap', 'tip'],
    'play': ['pray', 'plan', 'pay'],
    'stop': ['spot', 'step', 'shop'],
    'which': ['witch', 'winch', 'wish'],
    'friend': ['fiend', 'freed', 'field'],
    'cold': ['gold', 'bold', 'cord'],
    'plane': ['plant', 'plain', 'plate'],
    'net': ['ten', 'not', 'nut'],
    'there': ['their', 'three', 'these'],
    'night': ['knight', 'light', 'might'],
    'angel': ['angle', 'ankle', 'ample'],
    'bread': ['beard', 'bead', 'broad'],
    'dairy': ['diary', 'daisy', 'daily'],
    'trail': ['trial', 'train', 'trait'],
    'shout': ['shoot', 'short', 'snout'],
    'cloud': ['could', 'clown', 'clout'],
  };

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CompanionController>().updateScreenContext({
        'screen': 'pattern_detective_level_select',
        'description': 'Child is choosing a level in Pattern Detective, no round started yet.',
      });
    });

    _cardCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _cardScale = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(parent: _cardCtrl, curve: Curves.easeOutBack),
    );
    _cardSlide = Tween<Offset>(
      begin: const Offset(0.08, 0.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _cardCtrl, curve: Curves.easeOutCubic));

    _feedbackCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _shakeAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -10.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -10.0, end: 10.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 10.0, end: -6.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -6.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeCtrl, curve: Curves.easeInOut));

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _bgFloatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);

    _particleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _initialize();
  }

  Future<void> _initialize() async {
    await _loadChild();
    await _loadProgress();
  }

  Future<void> _loadChild() async {
    final user = authService.currentUser;
    if (user == null) return;
    try {
      final data = await supabase
          .from('children')
          .select('id')
          .eq('parent_id', user.id)
          .maybeSingle();
      if (data != null && mounted) {
        setState(() => _childId = data['id'] as String?);
      }
    } catch (e) {
      debugPrint('Error fetching child id: $e');
    }
  }

  Future<void> _loadProgress() async {
    try {
      _activityUUID = await ActivityProgressService.getActivityId(_activityCode);

      final level = await ActivityProgressService.getUnlockedLevel(
        childId: _childId,
        activityCode: _activityCode,
      );

      final Map<int, int> scores = {};
      for (var l in _levelDefinitions) {
        scores[l.number] = await ActivityProgressService.getBestScore(
          childId: _childId,
          activityCode: _activityCode,
          levelNumber: l.number,
        );
      }

      if (mounted) {
        setState(() {
          _unlockedLevel = level;
          _bestScores = scores;
          _loadingProgress = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading progress: $e');
      if (mounted) setState(() => _loadingProgress = false);
    }
  }

  @override
  void dispose() {
    _cardCtrl.dispose();
    _feedbackCtrl.dispose();
    _shakeCtrl.dispose();
    _pulseCtrl.dispose();
    _bgFloatCtrl.dispose();
    _particleCtrl.dispose();
    super.dispose();
  }

  // ── Particle Generator ───────────────────────────────────────────────────

  void _spawnParticleBurst(Offset origin) {
    final rand = Random();
    final colors = [
      const Color(0xFF10B981),
      const Color(0xFF8B5CF6),
      const Color(0xFFF59E0B),
      const Color(0xFF06B6D4),
      const Color(0xFFEC4899),
    ];

    final List<_Particle> list = [];
    for (int i = 0; i < 22; i++) {
      final angle = rand.nextDouble() * 2 * pi;
      final speed = 1.2 + rand.nextDouble() * 2.5;
      list.add(
        _Particle(
          position: origin,
          velocity: Offset(cos(angle) * speed, sin(angle) * speed - 1.2),
          color: colors[rand.nextInt(colors.length)],
          radius: 4.0 + rand.nextDouble() * 5.0,
        ),
      );
    }

    setState(() {
      _particles = list;
    });
    _particleCtrl.forward(from: 0);
  }

  // ── Dynamic Round Generator ──────────────────────────────────────────────

  Future<List<PatternRound>> _fetchAndBuildRounds(int level) async {
    if (_activityUUID == null) return [];

    // 1. No-repeat logic: Exclude words answered in the most recent session
    List<String> excludedWordIds = [];
    try {
      final lastSession = await supabase
          .from('activity_sessions')
          .select('id')
          .eq('child_id', _childId ?? '')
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
    } catch (e) {
      debugPrint('Error finding recent attempts: $e');
    }

    // 2. Fetch words linked to this level
    final response = await supabase
        .from('activity_words')
        .select('skill_tag, content_key, words!inner(id, word_text)')
        .eq('activity_id', _activityUUID!)
        .eq('level_number', level);

    List<Map<String, dynamic>> levelWords = [];
    for (var row in (response as List)) {
      final wordMap = row['words'] as Map<String, dynamic>;
      levelWords.add({
        'id': wordMap['id']?.toString() ?? '',
        'word_text': wordMap['word_text']?.toString() ?? '',
        'content_key': row['content_key']?.toString() ?? '',
      });
    }

    List<Map<String, dynamic>> pool = levelWords
        .where((w) => !excludedWordIds.contains(w['id']))
        .toList();

    if (pool.length < _roundsPerSession) {
      pool = List.from(levelWords);
    }
    pool.shuffle();

    List<PatternRound> generated = [];

    if (level == 1) {
      for (var item in pool.take(_roundsPerSession)) {
        final word = item['word_text'] as String;
        final wordId = item['id'] as String;
        final fontStyles = [_cursive, _handwritten, _stylized]..shuffle();
        final distList = List<String>.from(_distractorMap[word.toLowerCase()] ?? ['dog', 'car'])..shuffle();

        List<PatternOptionItem> options = [
          PatternOptionItem(text: word.toLowerCase(), styleBuilder: fontStyles[0], isCorrect: true),
          PatternOptionItem(text: distList.isNotEmpty ? distList[0] : 'bad', styleBuilder: fontStyles[1], isCorrect: false),
          PatternOptionItem(text: distList.length > 1 ? distList[1] : 'sun', styleBuilder: fontStyles[2], isCorrect: false),
        ]..shuffle();

        generated.add(PatternRound(
          wordId: wordId,
          mode: RoundMode.singleSelect,
          instruction: 'Which one is the same word?',
          anchorText: word.toUpperCase(),
          anchorStyleBuilder: _standard,
          patternTag: SkillTags.orthographicWordMatching,
          options: options,
        ));
      }
    } else if (level == 2) {
      for (var item in pool.take(_roundsPerSession)) {
        final word = item['word_text'] as String;
        final wordId = item['id'] as String;
        final anchorStyles = [_cursive, _stylized, _handwritten]..shuffle();
        final optionStyles = [_mono, _handwritten, _cursive, _stylized]..shuffle();
        final distList = List<String>.from(_distractorMap[word.toLowerCase()] ?? ['from', 'was', 'were'])..shuffle();

        List<PatternOptionItem> options = [
          PatternOptionItem(text: word.toLowerCase(), styleBuilder: optionStyles[0], isCorrect: true),
          PatternOptionItem(text: distList.isNotEmpty ? distList[0] : 'was', styleBuilder: optionStyles[1], isCorrect: false),
          PatternOptionItem(text: distList.length > 1 ? distList[1] : 'here', styleBuilder: optionStyles[2], isCorrect: false),
          PatternOptionItem(text: distList.length > 2 ? distList[2] : 'were', styleBuilder: optionStyles[3], isCorrect: false),
        ]..shuffle();

        generated.add(PatternRound(
          wordId: wordId,
          mode: RoundMode.singleSelect,
          instruction: 'Find the matching word — look closely!',
          anchorText: word.substring(0, 1).toUpperCase() + word.substring(1),
          anchorStyleBuilder: anchorStyles[0],
          patternTag: SkillTags.orthographicWordMatching,
          options: options,
        ));
      }
    } else {
      // Level 3 Chunk Spotting
      final chunks = ['th', 'ing', 'ch', 'sh', 'oo', 'ay'];
      for (int i = 0; i < _roundsPerSession; i++) {
        final chunk = chunks[i % chunks.length];
        final chunkWords = levelWords.where((w) => w['content_key'] == 'chunk_$chunk').toList()..shuffle();

        if (chunkWords.isEmpty) continue;
        final targetItem = chunkWords.first;
        final targetWord = targetItem['word_text'] as String;
        final wordId = targetItem['id'] as String;

        final nonChunkWords = levelWords.where((w) => w['content_key'] != 'chunk_$chunk').toList()..shuffle();

        List<PatternOptionItem> options = [
          PatternOptionItem(text: targetWord, styleBuilder: _standard, isCorrect: true),
        ];

        for (var cw in chunkWords.skip(1).take(2)) {
          options.add(PatternOptionItem(text: cw['word_text'], styleBuilder: _standard, isCorrect: true));
        }

        for (var ncw in nonChunkWords.take(5 - options.length)) {
          options.add(PatternOptionItem(text: ncw['word_text'], styleBuilder: _standard, isCorrect: false));
        }
        options.shuffle();

        generated.add(PatternRound(
          wordId: wordId,
          mode: RoundMode.multiSelect,
          instruction: 'Tap every word that has "$chunk" in it',
          patternTag: _chunkToSkillTag[chunk] ?? SkillTags.decodingChunk,
          options: options,
        ));
      }
    }

    return generated;
  }

  // ── Game Flow ────────────────────────────────────────────────────────────

  Future<void> _startLevel(PatternLevel levelDef) async {
    _levelStartedAt = DateTime.now();
    setState(() => _loadingProgress = true);

    final generatedRounds = await _fetchAndBuildRounds(levelDef.number);

    if (generatedRounds.isEmpty) {
      setState(() => _loadingProgress = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No pattern words available in database.')),
        );
      }
      return;
    }

    _totalPossibleCount = 0;
    for (var r in generatedRounds) {
      _totalPossibleCount += r.correctIndices.length;
    }

    final activeLevelSubset = PatternLevel(
      number: levelDef.number,
      title: levelDef.title,
      subtitle: levelDef.subtitle,
      emoji: levelDef.emoji,
      rounds: generatedRounds,
    );

    try {
      if (_activityUUID != null) {
        final res = await supabase.from('activity_sessions').insert({
          'child_id': _childId,
          'activity_id': _activityUUID,
          'level_number': levelDef.number,
          'started_at': DateTime.now().toUtc().toIso8601String(),
          'total_rounds': generatedRounds.length,
        }).select('id').maybeSingle();

        _sessionId = res?['id'] as String?;
        ActivityRunLog.start(_sessionId);
      }
    } catch (e) {
      debugPrint('Error starting session: $e');
      _sessionId = null;
    }

    setState(() {
      _loadingProgress = false;
      _activeLevel = activeLevelSubset;
      _currentRoundIdx = 0;
      _correctCount = 0;
      _streak = 0;
      _characterStep = 0;
      _screen = 1;
    });

    _loadRound();
  }

  void _loadRound() {
    _roundStopwatch.reset();
    _roundStopwatch.start();

    final round = _activeLevel!.rounds[_currentRoundIdx];
    context.read<CompanionController>().updateScreenContext({
      'screen': 'pattern_detective',
      'level': _activeLevel!.number,
      'round': _currentRoundIdx + 1,
      'totalRounds': _activeLevel!.rounds.length,
      'instruction': round.instruction,
    });

    setState(() {
      _selectedIndices = {};
      _submitted = false;
      _lastRoundCorrect = null;
    });
    _cardCtrl.forward(from: 0);
  }

  void _toggleOption(int index, RoundMode mode, [Offset? tapPosition]) {
    if (_submitted) return;
    if (mode == RoundMode.singleSelect) {
      setState(() {
        _selectedIndices = {index};
      });
      _submitRound(tapPosition ?? Offset(MediaQuery.of(context).size.width / 2, 300));
    } else {
      setState(() {
        if (_selectedIndices.contains(index)) {
          _selectedIndices.remove(index);
        } else {
          _selectedIndices.add(index);
        }
      });
    }
  }

  void _submitRound(Offset tapPosition) async {
    final round = _activeLevel!.rounds[_currentRoundIdx];
    if (_selectedIndices.isEmpty) return;

    _roundStopwatch.stop();

    final correctSet = round.correctIndices.toSet();
    final isCorrect = _selectedIndices.length == correctSet.length &&
        _selectedIndices.every((i) => correctSet.contains(i));

    if (isCorrect) {
      _correctCount += round.correctIndices.length;
    }

    if (isCorrect) {
      context.read<CompanionController>().reportCorrectAnswer();
    } else {
      context.read<CompanionController>().reportWrongAnswer();
    }

    setState(() {
      _submitted = true;
      _lastRoundCorrect = isCorrect;
      if (isCorrect) {
        _streak++;
        _characterStep = (_characterStep + 1).clamp(0, _activeLevel!.rounds.length);
        _spawnParticleBurst(tapPosition);
      } else {
        _streak = 0;
        _feedbackCtrl.forward(from: 0);
        _shakeCtrl.forward(from: 0);
      }
    });

    if (_sessionId != null) {
      try {
        await ActivityService.logAttempt(
          sessionId: _sessionId!,
          wordId: round.wordId,
          skillTag: round.patternTag.isNotEmpty
              ? round.patternTag
              : SkillTags.orthographicWordMatching,
          targetText: round.anchorText ?? round.instruction,
          selectedAnswer: _selectedIndices.map((i) => round.options[i].text).join(', '),
          wasCorrect: isCorrect,
          responseTimeMs: _roundStopwatch.elapsedMilliseconds,
        );
      } catch (e) {
        debugPrint('Error logging attempt: $e');
      }
    }

    Future.delayed(const Duration(milliseconds: 1300), () {
      if (!mounted) return;
      final isLast = _currentRoundIdx >= _activeLevel!.rounds.length - 1;
      if (isLast) {
        _finishLevel();
      } else {
        setState(() => _currentRoundIdx++);
        _loadRound();
      }
    });
  }

  Future<void> _finishLevel() async {
    double accuracy = _totalPossibleCount > 0
        ? (_correctCount / _totalPossibleCount) * 100.0
        : 0.0;
    if (accuracy > 100) accuracy = 100;
    final passed = accuracy >= 70.0;

    if (passed) {
      _characterStep = _activeLevel!.rounds.length;
    }

    if (_sessionId != null) {
      try {
        await supabase.from('activity_sessions').update({
          'completed_at': DateTime.now().toUtc().toIso8601String(),
          'correct_count': _correctCount,
          'score': _correctCount * 10,
          'accuracy_percent': accuracy,
          'passed': passed,
        }).eq('id', _sessionId!);
      } catch (e) {
        debugPrint('Error completing session: $e');
      }
    }

    if (_childId != null && _childId!.isNotEmpty && _activityUUID != null) {
      await ActivityService.finishSession(
        childId: _childId!,
        activityId: _activityUUID!,
        levelNumber: _activeLevel!.number,
        passed: passed,
      );
    }

    await _loadProgress();

    if (mounted) {
      setState(() => _screen = 2);
      _spawnParticleBurst(
        Offset(MediaQuery.of(context).size.width / 2, 220),
      );
    }
  }

  // ── Mascot State ─────────────────────────────────────────────────────────

  String _getMascotEmoji() {
    if (_screen == 0) return '🕵️';
    if (_screen == 2) {
      final accuracy = _totalPossibleCount > 0 ? (_correctCount / _totalPossibleCount) * 100.0 : 0.0;
      return (accuracy >= 70.0) ? '🎉' : '💪';
    }
    if (!_submitted) return '🧐';
    return _lastRoundCorrect == true ? '🌟' : '💡';
  }

  String _getMascotBubbleText() {
    if (_screen == 0) return 'Tap a stage node to start your detective quest!';
    if (_screen == 2) {
      final accuracy = _totalPossibleCount > 0 ? (_correctCount / _totalPossibleCount) * 100.0 : 0.0;
      return (accuracy >= 70.0)
          ? 'Magnificent detective work!'
          : 'Great effort! Practice makes perfect!';
    }
    if (!_submitted) return 'Look closely at the pattern and tap the match!';
    return _lastRoundCorrect == true
        ? 'Brilliant spot! You got it!'
        : 'Good try! Keep watching carefully!';
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  void _backToLevelSelect(String description) {
    setState(() => _screen = 0);
    context.read<CompanionController>().updateScreenContext({
      'screen': 'pattern_detective_level_select',
      'description': description,
    });
  }

  Future<void> _handleBack() async {
    if (_loadingProgress) return;
    if (_screen == 0) {
      widget.onBack();
      return;
    }
    if (_screen == 2) {
      _backToLevelSelect(
          'Child just finished a round and is back choosing a level in Pattern Detective.');
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave game?',
      message: 'Your progress in this round will be lost.',
      confirmLabel: 'Leave',
      cancelLabel: 'Keep playing',
    );
    if (leave && mounted) {
      _backToLevelSelect(
          'Child left mid-round and is back choosing a level in Pattern Detective.');
    }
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
    if (_loadingProgress) {
      return const Scaffold(
        backgroundColor: _bgStart,
        body: Center(child: CircularProgressIndicator(color: _purple)),
      );
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_bgStart, _bgEnd],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            _buildFloatingBackground(),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _screen == 0
                  ? _buildLevelSelect()
                  : _screen == 1
                  ? _buildPlay()
                  : _buildResults(),
            ),
            AnimatedBuilder(
              animation: _particleCtrl,
              builder: (context, child) {
                if (!_particleCtrl.isAnimating) return const SizedBox.shrink();
                return IgnorePointer(
                  child: CustomPainterWidget(
                    painter: _ParticleBurstPainter(
                      particles: _particles,
                      progress: _particleCtrl.value,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Animated Floating Background ─────────────────────────────────────────

  Widget _buildFloatingBackground() {
    return AnimatedBuilder(
      animation: _bgFloatCtrl,
      builder: (context, child) {
        final val = _bgFloatCtrl.value;
        return Stack(
          children: [
            Positioned(
              top: 80 + (val * 15),
              left: 20 - (val * 8),
              child: Opacity(
                opacity: 0.35,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: const BoxDecoration(
                    color: Color(0xFFDDD6FE),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 120 - (val * 20),
              right: 10 + (val * 12),
              child: Opacity(
                opacity: 0.3,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFED7AA),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 240 - (val * 10),
              right: 30,
              child: Opacity(
                opacity: 0.25,
                child: const Text('✨', style: TextStyle(fontSize: 36)),
              ),
            ),
            Positioned(
              bottom: 220 + (val * 14),
              left: 40,
              child: Opacity(
                opacity: 0.25,
                child: const Text('🔍', style: TextStyle(fontSize: 32)),
              ),
            ),
          ],
        );
      },
    );
  }

  // ── Screen 0: Level Select ───────────────────────────────────────────────

  Widget _buildLevelSelect() {
    return Column(
      key: const ValueKey('select'),
      children: [
        _topBar('Pattern Detective 🕵️', onBack: widget.onBack),
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              children: [
                _buildMascotHeader(),
                const SizedBox(height: 28),
                _buildWindingMapPath(),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMascotHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFFDE68A), width: 1.5),
        boxShadow: const [
          BoxShadow(color: Color(0x0C000000), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Color(0xFFFEF3C7),
              shape: BoxShape.circle,
            ),
            child: Text(_getMascotEmoji(), style: const TextStyle(fontSize: 32)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Detective Buddy',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFD97706))),
                const SizedBox(height: 2),
                Text(
                  _getMascotBubbleText(),
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWindingMapPath() {
    return Column(
      children: [
        for (int i = 0; i < _levelDefinitions.length; i++) ...[
          _buildMapNode(_levelDefinitions[i], i),
          if (i < _levelDefinitions.length - 1) _buildPathConnector(i),
        ]
      ],
    );
  }

  Widget _buildMapNode(PatternLevel level, int index) {
    final isLocked = level.number > _unlockedLevel;
    final isCurrent = level.number == _unlockedLevel;
    final bestScore = _bestScores[level.number] ?? 0;
    const totalRounds = 80;
    final stars = (bestScore / totalRounds * 3).round();

    final worldThemes = [
      {
        'bg': const Color(0xFFFFEDD5),
        'border': const Color(0xFFFDBA74),
        'accent': const Color(0xFFEA580C),
        'circleBg': const Color(0xFFFFD8A8),
      },
      {
        'bg': const Color(0xFFCCFBF1),
        'border': const Color(0xFF99F6E4),
        'accent': const Color(0xFF0D9488),
        'circleBg': const Color(0xFF99F6E4),
      },
      {
        'bg': const Color(0xFFEDE9FE),
        'border': const Color(0xFFDDD6FE),
        'accent': const Color(0xFF7C3AED),
        'circleBg': const Color(0xFFDDD6FE),
      },
    ];

    final theme = worldThemes[(level.number - 1) % worldThemes.length];
    Alignment alignment = (index % 2 == 0) ? Alignment.centerLeft : Alignment.centerRight;

    return Align(
      alignment: alignment,
      child: FractionallySizedBox(
        widthFactor: 0.88,
        child: AnimatedBuilder(
          animation: _pulseCtrl,
          builder: (context, child) {
            final pulseVal = _pulseCtrl.value;
            return _PressableScale(
              onTap: isLocked ? null : () => _startLevel(level),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isLocked ? const Color(0xFFF1F5F9) : theme['bg'],
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isLocked
                        ? const Color(0xFFCBD5E1)
                        : (isCurrent
                        ? (theme['accent'] as Color)
                        : (theme['border'] as Color)),
                    width: isCurrent ? 2.5 : 1.5,
                  ),
                  boxShadow: isCurrent
                      ? [
                    BoxShadow(
                      color: (theme['accent'] as Color)
                          .withOpacity(0.25 + (pulseVal * 0.2)),
                      blurRadius: 12 + (pulseVal * 8),
                      spreadRadius: pulseVal * 2,
                    )
                  ]
                      : [
                    const BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    )
                  ],
                ),
                child: Row(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 60,
                          height: 60,
                          child: CircularProgressIndicator(
                            value: isLocked ? 0 : (bestScore / totalRounds).clamp(0.0, 1.0),
                            strokeWidth: 5,
                            backgroundColor: Colors.black.withOpacity(0.06),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              bestScore >= totalRounds
                                  ? _green
                                  : (theme['accent'] as Color),
                            ),
                          ),
                        ),
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: isLocked ? const Color(0xFFE2E8F0) : theme['circleBg'],
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            isLocked ? '🔒' : level.emoji,
                            style: TextStyle(fontSize: isLocked ? 18 : 24),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isLocked
                                      ? const Color(0xFF94A3B8)
                                      : (theme['accent'] as Color).withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'STAGE ${level.number}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: isLocked
                                        ? Colors.white
                                        : (theme['accent'] as Color),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (!isLocked && stars > 0)
                                Row(
                                  children: List.generate(
                                    3,
                                        (sIdx) => Icon(
                                      sIdx < stars
                                          ? Icons.star_rounded
                                          : Icons.star_outline_rounded,
                                      size: 15,
                                      color: const Color(0xFFD97706),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            level.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: isLocked
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            level.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: isLocked
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPathConnector(int index) {
    final isPassed = (index + 1) < _unlockedLevel;
    final isLeft = index % 2 == 0;

    return Container(
      height: 28,
      padding: EdgeInsets.only(
          left: isLeft ? 60 : 0, right: isLeft ? 0 : 60),
      child: Center(
        child: Container(
          width: 4,
          decoration: BoxDecoration(
            color: isPassed ? _purple : const Color(0xFFCBD5E1),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  // ── Climbing Character Staircase Widget ──────────────────────────────────

  Widget _buildClimbingCharacter() {
    final totalSteps = _activeLevel?.rounds.length ?? _roundsPerSession;
    final isTopReached = _characterStep >= totalSteps;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = constraints.maxHeight;
        const headerHeight = 44.0;
        const footerHeight = 12.0;
        final usableHeight = (availableHeight - headerHeight - footerHeight).clamp(180.0, 520.0);
        final stepHeight = usableHeight / (totalSteps + 0.5);
        const stepWidth = 16.0;

        return Container(
          width: 88,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFF1F5F9), Color(0xFFFEF3C7)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _purple.withOpacity(0.35), width: 2.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 12,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _purple,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(color: Color(0x337C3AED), blurRadius: 6, offset: Offset(0, 2))
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'CLIMB!',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '$_characterStep / $totalSteps',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFDE68A),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Center(
                  child: SizedBox(
                    width: 78,
                    height: usableHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          bottom: -4,
                          left: -4,
                          right: -4,
                          child: Container(
                            height: 10,
                            decoration: BoxDecoration(
                              color: const Color(0xFFD97706).withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        for (int i = 0; i < totalSteps; i++) ...[
                          Builder(
                            builder: (context) {
                              final isCompleted = i < _characterStep;
                              final isActive = i == _characterStep;

                              final topColor = isCompleted
                                  ? const Color(0xFF34D399)
                                  : (isActive
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFE2E8F0));

                              final sideColor = isCompleted
                                  ? const Color(0xFF059669)
                                  : (isActive
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFF94A3B8));

                              return Positioned(
                                left: i * (stepWidth * 0.42),
                                bottom: i * stepHeight,
                                child: Container(
                                  width: stepWidth + 14,
                                  height: stepHeight - 2,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    boxShadow: [
                                      BoxShadow(
                                        color: sideColor.withOpacity(0.35),
                                        blurRadius: 4,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    children: [
                                      Expanded(
                                        flex: 6,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: topColor,
                                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                          ),
                                          alignment: Alignment.center,
                                          child: isCompleted
                                              ? const Text(
                                            '✓',
                                            style: TextStyle(
                                              fontSize: 8,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                            ),
                                          )
                                              : null,
                                        ),
                                      ),
                                      Expanded(
                                        flex: 4,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: sideColor,
                                            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                        AnimatedBuilder(
                          animation: _pulseCtrl,
                          builder: (context, child) {
                            final pulse = _pulseCtrl.value;
                            return Positioned(
                              left: (totalSteps - 1) * (stepWidth * 0.42) + 2,
                              bottom: totalSteps * stepHeight - 6,
                              child: Transform.scale(
                                scale: isTopReached ? 1.3 : 1.0 + (pulse * 0.12),
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white,
                                    boxShadow: [
                                      BoxShadow(
                                        color: isTopReached
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFF59E0B).withOpacity(0.4 + (pulse * 0.3)),
                                        blurRadius: 8 + (pulse * 6),
                                        spreadRadius: pulse * 2,
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    isTopReached ? '🏆' : '🚩',
                                    style: const TextStyle(fontSize: 16),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeOutCubic,
                          left: (_characterStep.clamp(0, totalSteps - 1)) * (stepWidth * 0.42) - 10,
                          bottom: _characterStep * stepHeight + 2,
                          child: AnimatedScale(
                            scale: isTopReached ? 1.35 : (_submitted ? 1.25 : 1.0),
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.elasticOut,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white,
                                    border: Border.all(
                                      color: isTopReached ? const Color(0xFF10B981) : _purple,
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: (isTopReached ? const Color(0xFF10B981) : _purple).withOpacity(0.4),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  isTopReached ? '🎉' : '🧗',
                                  style: const TextStyle(fontSize: 22),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Screen 1: Play ──────────────────────────────────────────────────────

  Widget _buildPlay() {
    final level = _activeLevel!;
    final round = level.rounds[_currentRoundIdx];
    final progress = (_currentRoundIdx + 1) / level.rounds.length;

    return Column(
      key: const ValueKey('play'),
      children: [
        _topBar(
          level.title,
          onBack: _handleBack,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF3E8FF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${_currentRoundIdx + 1}/${level.rounds.length}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _purple,
              ),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          height: 8,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: const AlwaysStoppedAnimation<Color>(_green),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      children: [
                        _buildMascotHeader(),
                        const SizedBox(height: 12),
                        if (_streak >= 3)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFFF59E0B)),
                            ),
                            child: Text(
                              '🔥 $_streak IN A ROW!',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFD97706),
                              ),
                            ),
                          ),
                        Text(
                          round.instruction,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 18),
                        SlideTransition(
                          position: _cardSlide,
                          child: ScaleTransition(
                            scale: _cardScale,
                            child: Column(
                              children: [
                                if (round.anchorText != null) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFFBEB),
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(color: _purple, width: 3),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x14000000),
                                          blurRadius: 16,
                                          offset: Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      round.anchorText!,
                                      style: round.anchorStyleBuilder!(44),
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                ],
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 12,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    for (int i = 0; i < round.options.length; i++)
                                      _OptionTile(
                                        option: round.options[i],
                                        selected: _selectedIndices.contains(i),
                                        submitted: _submitted,
                                        shakeAnimation: (_submitted && _selectedIndices.contains(i) && !round.options[i].isCorrect)
                                            ? _shakeAnim
                                            : null,
                                        onTapWithPosition: (tapPos) =>
                                            _toggleOption(i, round.mode, tapPos),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        if (_submitted)
                          _buildFeedbackBanner()
                        else if (round.mode == RoundMode.multiSelect)
                          Builder(
                            builder: (btnContext) {
                              return _PressableScale(
                                onTapUpWithPosition: (pos) => _submitRound(pos),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: Container(
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                    decoration: BoxDecoration(
                                      color: _selectedIndices.isEmpty
                                          ? const Color(0xFF94A3B8)
                                          : _purple,
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: _selectedIndices.isEmpty
                                          ? []
                                          : const [
                                        BoxShadow(
                                          color: Color(0x3D7C3AED),
                                          blurRadius: 12,
                                          offset: Offset(0, 6),
                                        )
                                      ],
                                    ),
                                    child: const Text(
                                      'Check Answer ✨',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _buildClimbingCharacter(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFeedbackBanner() {
    final isCorrect = _lastRoundCorrect == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: isCorrect ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCorrect ? _green : _blue,
          width: 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isCorrect ? Icons.check_circle_rounded : Icons.lightbulb_rounded,
            color: isCorrect ? _green : _blue,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            isCorrect ? '🌟 Great Job!' : '💡 Keep Going!',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: isCorrect ? _green : _blue,
            ),
          ),
        ],
      ),
    );
  }

  // ── Screen 2: Results ────────────────────────────────────────────────────

  Widget _buildResults() {
    final level = _activeLevel!;
    double accuracy = _totalPossibleCount > 0
        ? (_correctCount / _totalPossibleCount) * 100.0
        : 0.0;
    if (accuracy > 100) accuracy = 100;
    final passed = accuracy >= 70.0;

    return Column(
      key: const ValueKey('results'),
      children: [
        _topBar('Quest Complete!', onBack: () {
          setState(() => _screen = 0);
          context.read<CompanionController>().updateScreenContext({
            'screen': 'pattern_detective_level_select',
            'description': 'Child just finished a round and is back choosing a level in Pattern Detective.',
          });
        }),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF7C3AED), Color(0xFF8B5CF6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x337C3AED),
                      blurRadius: 20,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Text(passed ? '🏆' : '⭐', style: const TextStyle(fontSize: 72)),
                    const SizedBox(height: 12),
                    Text(
                      passed ? 'LEVEL CLEARED!' : 'GREAT TRY!',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(begin: 0, end: accuracy),
                            duration: const Duration(milliseconds: 900),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, child) {
                              return Text(
                                '${value.round()}%',
                                style: const TextStyle(
                                  fontSize: 48,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              );
                            },
                          ),
                          Text(
                            '$_correctCount of $_totalPossibleCount items found',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      passed
                          ? 'Awesome pattern detective work! Next stage unlocked.'
                          : 'You are gaining skills fast! Give it another shot!',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 28),
                    _PressableScale(
                      onTap: () {
                        final masterLevel = _levelDefinitions.firstWhere(
                              (l) => l.number == level.number,
                          orElse: () => level,
                        );
                        _startLevel(masterLevel);
                      },
                      child: Container(
                        width: double.infinity,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text(
                          'Play Again 🔄',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _purple,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _PressableScale(
                      onTap: () {
                        setState(() => _screen = 0);
                        context.read<CompanionController>().updateScreenContext({
                          'screen': 'pattern_detective_level_select',
                          'description': 'Child just finished a round and is back choosing a level in Pattern Detective.',
                        });
                      },
                      child: Container(
                        width: double.infinity,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 2),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text(
                          'Map Screen 🗺️',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: widget.onComplete,
                      child: const Text(
                        'Return Home',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ActivityResultReport(
                      key: ValueKey(_sessionId),
                      sessionId: _sessionId,
                      activityName: 'Pattern Detective',
                      levelNumber: _activeLevel?.number,
                      accuracyPercent: accuracy.round(),
                      correctCount: _correctCount,
                      totalCount: _totalPossibleCount,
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

  // ── Shared Top Bar ───────────────────────────────────────────────────────

  Widget _topBar(String title, {required VoidCallback onBack, Widget? trailing}) {
    return SafeArea(
      bottom: false,
      child: Container(
        color: Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            _PressableScale(
              onTap: onBack,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: Color(0xFFFFFBEB),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Color(0x0C000000), blurRadius: 6, offset: Offset(0, 2)),
                  ],
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: _purple),
              ),
            ),
            Expanded(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            trailing ?? const SizedBox(width: 34),
          ],
        ),
      ),
    );
  }
}

// ─── Helpers: Physical Press Component ──────────────────────────────────────

class _PressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Function(Offset position)? onTapUpWithPosition;

  const _PressableScale({
    required this.child,
    this.onTap,
    this.onTapUpWithPosition,
  });

  @override
  State<_PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<_PressableScale>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (details) {
        _ctrl.reverse();
        if (widget.onTap != null) widget.onTap!();
        if (widget.onTapUpWithPosition != null) {
          widget.onTapUpWithPosition!(details.globalPosition);
        }
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

class CustomPainterWidget extends StatelessWidget {
  final CustomPainter painter;
  const CustomPainterWidget({super.key, required this.painter});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: painter,
    );
  }
}

// ─── Option Tile with Soft Glow & Feedback ──────────────────────────────────

class _OptionTile extends StatelessWidget {
  final PatternOptionItem option;
  final bool selected;
  final bool submitted;
  final Animation<double>? shakeAnimation;
  final Function(Offset tapPosition) onTapWithPosition;

  const _OptionTile({
    required this.option,
    required this.selected,
    required this.submitted,
    this.shakeAnimation,
    required this.onTapWithPosition,
  });

  @override
  Widget build(BuildContext context) {
    Color borderColor = const Color(0xFFCBD5E1);
    Color bgColor = const Color(0xFFF8FAFC);
    List<BoxShadow> shadows = [
      const BoxShadow(
        color: Color(0x0A000000),
        blurRadius: 8,
        offset: Offset(0, 4),
      )
    ];

    if (submitted) {
      if (option.isCorrect) {
        borderColor = const Color(0xFF059669);
        bgColor = const Color(0xFFECFDF5);
        shadows = [
          const BoxShadow(
            color: Color(0x3310B981),
            blurRadius: 10,
            spreadRadius: 1,
          )
        ];
      } else if (selected && !option.isCorrect) {
        borderColor = const Color(0xFF2563EB);
        bgColor = const Color(0xFFEFF6FF);
        shadows = [
          const BoxShadow(
            color: Color(0x332563EB),
            blurRadius: 12,
            spreadRadius: 2,
          )
        ];
      }
    } else if (selected) {
      borderColor = const Color(0xFF7C3AED);
      bgColor = const Color(0xFFE0E7FF);
      shadows = [
        const BoxShadow(
          color: Color(0x1F7C3AED),
          blurRadius: 8,
          offset: Offset(0, 4),
        ),
      ];
    }

    final tileWidget = _PressableScale(
      onTapUpWithPosition: submitted ? null : onTapWithPosition,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor, width: 2.5),
          boxShadow: shadows,
        ),
        child: Text(option.text, style: option.styleBuilder(32)),
      ),
    );

    if (shakeAnimation != null) {
      return AnimatedBuilder(
        animation: shakeAnimation!,
        builder: (context, child) {
          return Transform.translate(
            offset: Offset(shakeAnimation!.value, 0),
            child: child,
          );
        },
        child: tileWidget,
      );
    }

    return tileWidget;
  }
}