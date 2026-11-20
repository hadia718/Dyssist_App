// lib/screens/child/monster_names_screen.dart
//
// "Monster Names" — Reading/Decoding activity #6, built to the final
// design doc: the child sees a made-up monster name printed on screen the
// whole time, speaks it aloud into the mic to "defeat" the monster, and
// gets a fading scaffold across each 10-word round (full letter-chunk help
// on items 1-4, the vowel withheld on items 5-7, vowel + last sound
// withheld on items 8-10). Wrong answers never show a hard fail — a text
// hint appears, then the answer is revealed if still wrong — but only an
// unaided ("independent") correct answer counts for mastery. Advancing
// needs 80%+ independent accuracy overall AND at least 2 of 3 independent
// in the medium tier AND at least 2 of 3 in the hard tier.
//
// Per-word audio comes from the shared tables: tapping a letter chunk plays
// that sound from `phonemes` (the stretched clip when the sound can be held),
// and a revealed word is sounded out chunk by chunk and then said whole from
// `words.audio_normal_url`. The whole-word recording is only ever played on a
// reveal — i.e. after the child has already had two tries — so hearing the
// answer can't replace decoding it. Anything not yet recorded is simply
// silent; the text and visual scaffolds still work exactly as before.
//
// Word content comes from the shared `words`/`activity_words` tables via
// ActivityService.pickSessionWords, which also keeps a replay from
// repeating the previous session's 10 words.

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';

import '../../../services/activity_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/phonics_api_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import '../../../services/word_audio_service.dart';
import '../../../widgets/level_path_widget.dart';
import '../../../widgets/monster_defeat_animation.dart';
import '../../../widgets/success_modal.dart';
import 'monster_names_data.dart';
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../theme/app_theme.dart' show AppNav;
import '../../../widgets/activity_result_report.dart';

/// Judges whether a transcribed utterance is a correct reading of a
/// nonsense word. Compares full canonicalized words (vowels included) with
/// a length-scaled edit distance, and normalizes common digraphs/sound-
/// alike spellings first (ch/sh/th/wh, c↔k, z↔s) so genuine phonetic
/// variants still pass.
class MonsterAnswerChecker {
  MonsterAnswerChecker._();

  static String _canonicalize(String s) {
    var t = s.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    // Consonant digraphs first: each is ONE sound, so it must survive as a
    // single character rather than counting as two letters' worth of
    // difference.
    t = t
        .replaceAll('ch', 'C')
        .replaceAll('sh', 'S')
        .replaceAll('th', 'T')
        .replaceAll('wh', 'W')
        .replaceAll('ph', 'f')
        .replaceAll('qu', 'k');
    // Vowel spellings of the same sound. "shon" read correctly comes back
    // from speech-to-text as "Shawn"; that's the same vowel spelled another
    // way, not a misread, and without this it fails on spelling alone.
    for (final pair in const [
      ['aw', 'a'], ['au', 'a'], ['ay', 'a'], ['ai', 'a'],
      ['ee', 'e'], ['ea', 'e'], ['ey', 'e'],
      ['ie', 'i'],
      ['oo', 'u'], ['ou', 'u'], ['ow', 'o'], ['oa', 'o'], ['oe', 'o'],
    ]) {
      t = t.replaceAll(pair[0], pair[1]);
    }
    t = t.replaceAll('c', 'k').replaceAll('z', 's');
    // Doubled letters are one sound: "sass" and "sas" are the same read.
    return t.replaceAll(RegExp(r'(.)\1+'), r'$1');
  }

  static int _editDistance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    List<int> prev = List<int>.generate(b.length + 1, (i) => i);
    List<int> curr = List<int>.filled(b.length + 1, 0);
    for (int i = 0; i < a.length; i++) {
      curr[0] = i + 1;
      for (int j = 0; j < b.length; j++) {
        final cost = a[i] == b[j] ? 0 : 1;
        curr[j + 1] = [curr[j] + 1, prev[j + 1] + 1, prev[j] + cost]
            .reduce((x, y) => x < y ? x : y);
      }
      for (int j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }

  /// How far a transcription may sit from the name, scaled to the name's
  /// length — roughly one allowed slip per three letters.
  ///
  /// This has to be tight, and the previous version was not: it allowed TWO
  /// edits for anything up to 6 letters, but every name in the bank is 3-6
  /// letters, so the whole game ran on that single loosest tier. Two edits
  /// on a three-letter name matches most short words in English — measured
  /// against the real bank, 20% of plainly wrong answers ("dog" for "dar")
  /// were being marked correct at Level 1 and 18% at Level 2.
  ///
  /// The tolerance that genuinely-misheard reads need comes from
  /// [_canonicalize] folding away spelling variants instead, which is the
  /// right place for it: "Shawn" for "shon" is a spelling difference, not a
  /// pronunciation difference, whereas "dog" for "dar" is simply wrong.
  static int _threshold(int wordLength) {
    if (wordLength <= 4) return 1;
    if (wordLength <= 7) return 2;
    if (wordLength <= 10) return 3;
    return 4;
  }

  /// Words and phrases the speech-to-text model falls back on when it can't
  /// find a word in the audio at all. Whisper is built for continuous speech
  /// and invents filler like this on short, isolated clips. These mean "the
  /// recording wasn't usable", not "the child misread", so they must not be
  /// scored as a wrong answer.
  ///
  /// The second group below is specific to THIS game and safe only here:
  /// every monster name is an invented nonword, so a crisp everyday English
  /// noun is never the right answer and is far more likely to be invented
  /// than read. All three were captured live — "Dog." came back three times
  /// across two different names ("fid" and "pil", twice), which no child
  /// misreading would produce. The same words could NOT be listed in Beat
  /// Your Score, whose passages contain real words like "dog".
  static const Set<String> _unintelligible = {
    // Generic recogniser filler.
    '', 'thank you', 'thanks', 'thank you very much', 'thanks for watching',
    'you', 'bye', 'goodbye', 'okay', 'ok', 'hi', 'hey', 'hello', 'so',
    'yeah', 'yes', 'no', 'all right', 'alright', 'good', 'i', 'oh', 'um',
    'hmm', 'mm', 'uh huh', 'right', 'well', 'and', 'the', 'guys', 'hi guys',
    'the end', 'subscribe', 'music', 'applause', 'beep', 'beep beep',
    // Everyday nouns/interjections the recogniser substitutes for an
    // unheard nonword. Captured from real sessions.
    'dog', 'cat', 'cheers', 'orange', 'apple', 'water', 'door', 'car',
    'house', 'phone', 'what', 'why', 'who', 'wow', 'stop', 'go', 'come on',
  };

  /// True when [spoken] carries no usable word. Only consult this AFTER
  /// [isCorrect] has returned false, so a genuine match is never discarded.
  static bool isUnintelligible(String spoken) {
    final cleaned = spoken
        .toLowerCase()
        .replaceAll(RegExp(r"[^a-z' ]"), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return true;
    if (_unintelligible.contains(cleaned)) return true;

    // The child is reading ONE name. A whole phrase coming back means the
    // recogniser invented a sentence rather than hearing the name. Two
    // tokens are left alone, since a name can legitimately be transcribed
    // split in half ("clam brist"), and isCorrect rejoins those first.
    if (cleaned.split(' ').length >= 3) return true;
    return false;
  }

  /// Every way the utterance could be carved into a single name. Speech-to-
  /// text sometimes splits one word into pieces (e.g. "clam brist" for
  /// "clambrist"), so contiguous runs are joined back up too.
  static Set<String> _candidatesFrom(String spoken) {
    final words = spoken
        .toLowerCase()
        .split(RegExp(r'[^a-z]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final candidates = <String>{_canonicalize(spoken)};
    for (int start = 0; start < words.length; start++) {
      final buffer = StringBuffer();
      for (int end = start; end < words.length; end++) {
        buffer.write(words[end]);
        candidates.add(_canonicalize(buffer.toString()));
      }
    }
    candidates.removeWhere((c) => c.isEmpty);
    return candidates;
  }

  static int _bestDistance(String word, Set<String> candidates) {
    var best = 1 << 30;
    for (final c in candidates) {
      final d = _editDistance(word, c);
      if (d < best) best = d;
    }
    return best;
  }

  /// Judges one spoken attempt.
  ///
  /// [vocabulary] is the set of monster names in this round. Because the
  /// child can only be reading one of them, a wobbly transcription is
  /// credited to the target only when no other name in the round fits it
  /// better. That allows a generous tolerance — so a correctly-read name
  /// isn't failed over a small mishearing — without letting one name's
  /// transcription be accepted for a different name.
  static bool isCorrect(
      String target,
      String spoken, {
        List<String> vocabulary = const [],
      }) {
    if (spoken.trim().isEmpty) return false;

    final targetCanon = _canonicalize(target);
    final candidates = _candidatesFrom(spoken);
    if (candidates.isEmpty) return false;

    final threshold = _threshold(target.length);
    final targetDistance = _bestDistance(targetCanon, candidates);
    if (targetDistance > threshold) return false;

    for (final other in vocabulary) {
      final otherCanon = _canonicalize(other);
      if (otherCanon.isEmpty || otherCanon == targetCanon) continue;
      if (_bestDistance(otherCanon, candidates) < targetDistance) return false;
    }
    return true;
  }
}

enum _Phase { loading, levelSelect, playing, levelDone }

/// Which help tier the current word (0-indexed within its round of 10)
/// falls in. The vowel chunk is the first thing withheld, then the last
/// chunk — never random, so a child's mistake pattern actually means
/// something instead of being noise.
enum _HelpTier { full, vowelWithheld, vowelAndLastWithheld }

_HelpTier _tierForIndex(int index) {
  if (index <= 3) return _HelpTier.full;
  if (index <= 6) return _HelpTier.vowelWithheld;
  return _HelpTier.vowelAndLastWithheld;
}

/// Backend-only mastery classification for one word — never shown to the
/// child as anything other than a win, per the design doc ("on screen it
/// will be treated as correct and monster is beaten").
enum _Mastery { independent, assisted, revealed }

class MonsterNamesScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const MonsterNamesScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<MonsterNamesScreen> createState() => _MonsterNamesScreenState();
}

class _MonsterNamesScreenState extends State<MonsterNamesScreen> {
  static const String _activityCode = 'monster_names';
  static const String _activityName = 'Monster Names';
  static const String _activityDomain = 'reading_decoding';
  static const int _wordsPerRound = 10;

  _Phase _phase = _Phase.loading;
  String? _error;

  String? _childId;
  String? _activityId;
  int _unlockedLevel = 1;

  int? _selectedLevel;
  List<MonsterWord> _words = [];
  int _currentIndex = 0;
  String? _sessionId;
  DateTime? _levelStartedAt;
  DateTime? _wordShownAt;

  // Mastery tallies for the tiered advance rule.
  int _independentCount = 0;
  int _mediumIndependentCount = 0; // items 5-7 (index 4-6)
  int _hardIndependentCount = 0; // items 8-10 (index 7-9)

  int _accuracyPercent = 0;
  bool _passed = false;
  bool _showSuccessModal = false;

  // Per-word attempt state.
  int _attemptStage = 0; // 0 = first try, 1 = retry after hint

  /// How many times the recogniser returned nothing usable for this word.
  /// Capped so a genuinely silent child still moves on.
  int _unheardCount = 0;
  bool _showUnheard = false;
  static const int _maxUnheardRetries = 2;

  bool _showReveal = false;
  bool _showFeedback = false;
  int? _peekedChunkIndex;
  Timer? _peekTimer;

  // Speech
  final _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _silenceTimer;
  DateTime? _recordingStartedAt;
  bool _stopping = false;

  /// Keep capturing for a moment after the stop request. Measured from real
  /// recordings: attempts that transcribed WRONG still had 57-82% of their
  /// peak energy in the final frames (the child was mid-word when recording
  /// stopped), while correct ones had faded to 3-7%. Losing a word's final
  /// consonant makes it unrecognisable to the transcriber.
  static const Duration _tailCapture = Duration(milliseconds: 450);

  /// Also guarantee a usable clip length — a recording stopped almost
  /// immediately can contain no speech at all.
  static const Duration _minRecording = Duration(milliseconds: 1100);
  String? _recordingPath;
  bool _listening = false;
  bool _analyzing = false;
  double _soundLevel = 0.0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _silenceTimer?.cancel();
    _ampSub?.cancel();
    _peekTimer?.cancel();
    _recorder.dispose();
    WordAudioService.stop();
    super.dispose();
  }

  // ── Load ──────────────────────────────────────────────────────

  Future<void> _init() async {
    // Wake the transcription server while the child is still on the level
    // picker, so the first word doesn't pay the cold-start delay.
    PhonicsApiService.warmUp();
    try {
      final user = authService.currentUser;
      if (user == null) {
        setState(() {
          _error = 'Please log in to play.';
          _phase = _Phase.levelSelect;
          context.read<CompanionController>().updateScreenContext({
            'screen': 'monster_names_level_select', // change per game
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
          'screen': 'monster_names_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load Monster Names: $e';
        _phase = _Phase.levelSelect;
        context.read<CompanionController>().updateScreenContext({
          'screen': 'monster_names_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    }
  }

  // ── Level flow ────────────────────────────────────────────────

  Future<void> _startLevel(int level) async {
    _levelStartedAt = DateTime.now();
    if (level > _unlockedLevel || _childId == null || _activityId == null) {
      return;
    }

    final rows = await ActivityService.pickSessionWords(
      activityId: _activityId!,
      childId: _childId!,
      levelNumber: level,
      count: _wordsPerRound,
    );
    final words = rows.map(MonsterWord.fromBankWord).toList();

    // Pull this round's clips down while the child is still reading the
    // first monster, so a tapped letter sounds instantly.
    WordAudioService.prefetch(rows);

    if (words.isEmpty) {
      if (!mounted) return;
      setState(() {
        _error =
        'No words are set up for Level $level yet — ask an adult to run the word bank setup.';
      });
      return;
    }

    final sessionId = await ActivityService.startSession(
      childId: _childId!,
      activityId: _activityId!,
      levelNumber: level,
      totalRounds: words.length,
    );

    if (!mounted) return;
    setState(() {
      _selectedLevel = level;
      _words = words;
      _currentIndex = 0;
      _independentCount = 0;
      _mediumIndependentCount = 0;
      _hardIndependentCount = 0;
      _sessionId = sessionId;
      _showSuccessModal = false;
      _phase = _Phase.playing;
    });
    _showNextWord();
  }

  void _showNextWord() {
    // Never let the previous word's sounds bleed over the new one.
    WordAudioService.stop();
    context.read<CompanionController>().updateScreenContext({
      'screen': 'monster_names',
      'level': _selectedLevel,
      'word': _words[_currentIndex].targetWord,
      'itemNumber': _currentIndex + 1,
    });
    setState(() {
      _attemptStage = 0;
      _unheardCount = 0;
      _showUnheard = false;
      _showReveal = false;
      _showFeedback = false;
      _peekedChunkIndex = null;
      _wordShownAt = DateTime.now();
    });
  }

  Future<void> _finishLevel() async {
    final level = _selectedLevel!;
    final overallPercent =
    ((_independentCount / _words.length) * 100).round();
    final passed = overallPercent >= 80 &&
        _mediumIndependentCount >= 2 &&
        _hardIndependentCount >= 2;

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
    });
  }

  // ── Speech ────────────────────────────────────────────────────

  Future<void> _handleMicTap() async {
    if (_analyzing) return;
    if (_listening) {
      await _stopAndAnalyze();
      return;
    }
    if (_showUnheard) setState(() => _showUnheard = false);

    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        const msg = kIsWeb
            ? 'Please allow microphone access in your browser and try again.'
            : 'Microphone not available on this device.';
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text(msg)));
        }
        return;
      }

      if (kIsWeb) {
        _recordingPath = '';
      } else {
        final dir = await getTemporaryDirectory();
        _recordingPath =
        '${dir.path}/monster_names_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          sampleRate: 44100,
          autoGain: true,
          noiseSuppress: true,
          echoCancel: true,
        ),
        path: _recordingPath!,
      );

      debugPrint('[MonsterNames] recording started, path=$_recordingPath');

      if (!mounted) return;
      _recordingStartedAt = DateTime.now();
      setState(() {
        _listening = true;
        _soundLevel = 0.0;
      });

      _ampSub?.cancel();
      _ampSub = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 100))
          .listen((amp) {
        if (!mounted || !_listening) return;
        double level = (amp.current + 50) / 10;
        if (level < 0) level = 0;
        setState(() => _soundLevel = level);
      });

      _silenceTimer?.cancel();
      _silenceTimer = Timer(const Duration(seconds: 5), () {
        if (_listening && mounted) _stopAndAnalyze();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start recording: $e')),
        );
      }
    }
  }

  Future<void> _stopAndAnalyze() async {
    if (_stopping) return; // the tap and the backstop timer can both land here
    _stopping = true;
    _silenceTimer?.cancel();
    _ampSub?.cancel();
    await _waitForTail();
    final path = await _recorder.stop();
    _stopping = false;
    if (!mounted) return;
    setState(() => _listening = false);

    debugPrint('[MonsterNames] recording stopped, path=$path');

    if (path == null) {
      debugPrint('[MonsterNames] recorder returned no path');
      _submitAnswer('');
      return;
    }

    if (!kIsWeb) {
      final file = File(path);
      final exists = await file.exists();
      final size = exists ? await file.length() : -1;
      debugPrint('[MonsterNames] recorded file exists=$exists size=${size}b');
    }

    setState(() => _analyzing = true);
    try {
      final transcription = await PhonicsApiService.transcribeAudio(path);
      debugPrint('[MonsterNames] transcription: "$transcription"');
      if (!mounted) return;
      setState(() => _analyzing = false);
      _submitAnswer(transcription);
    } catch (e) {
      debugPrint('[MonsterNames] transcription FAILED: $e');
      if (!mounted) return;
      setState(() => _analyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Analysis failed: $e')),
      );
      _submitAnswer('');
    }
  }

  /// Holds the recording open long enough to catch the end of the word, and
  /// to reach a minimum usable length.
  Future<void> _waitForTail() async {
    final started = _recordingStartedAt;
    var wait = _tailCapture;
    if (started != null) {
      final elapsed = DateTime.now().difference(started);
      final remainingToMin = _minRecording - elapsed;
      if (remainingToMin > wait) wait = remainingToMin;
    }
    if (wait > Duration.zero) await Future.delayed(wait);
  }

  void _submitAnswer(String spoken) {
    final word = _words[_currentIndex];
    // Pass this round's names so a mishearing is only credited to this
    // monster when no other name in the round fits it better.
    final correct = MonsterAnswerChecker.isCorrect(
      word.targetWord,
      spoken,
      vocabulary: _words.map((w) => w.targetWord).toList(),
    );

    debugPrint(
        '[MonsterNames] target="${word.targetWord}" heard="$spoken" stage=$_attemptStage correct=$correct');

    // The recogniser returned filler rather than a word — the recording
    // wasn't usable, which is not the same as the child misreading. Ask for
    // it again instead of marking it wrong, up to a small cap.
    if (!correct &&
        _unheardCount < _maxUnheardRetries &&
        MonsterAnswerChecker.isUnintelligible(spoken)) {
      debugPrint('[MonsterNames] unusable recording, asking again '
          '(${_unheardCount + 1}/$_maxUnheardRetries)');
      setState(() {
        _unheardCount++;
        _showUnheard = true;
      });
      return;
    }

    if (_attemptStage == 0) {
      if (correct) {
        _finalizeWord(mastery: _Mastery.independent, spoken: spoken);
      } else {
        // Gentle: no red X, no buzzer — every chunk lights up and is sounded
        // out slowly, one at a time, then they try again. The whole word is
        // deliberately NOT spoken here: this is a hint, so the child still
        // has to blend the sounds themselves.
        setState(() => _attemptStage = 1);
        _playSoundOutHint();
      }
    } else {
      if (correct) {
        _finalizeWord(mastery: _Mastery.assisted, spoken: spoken);
      } else {
        setState(() => _showReveal = true);
        _playRevealAudio();
        // Hold the reveal long enough for the sounds and the whole word to
        // actually finish playing before moving on.
        Future.delayed(_revealHoldFor(_words[_currentIndex]), () {
          if (!mounted) return;
          _finalizeWord(mastery: _Mastery.revealed, spoken: spoken);
        });
      }
    }
  }

  void _finalizeWord({required _Mastery mastery, required String spoken}) {
    final word = _words[_currentIndex];
    final responseTimeMs = _wordShownAt == null
        ? 0
        : DateTime.now().difference(_wordShownAt!).inMilliseconds;
    final independent = mastery == _Mastery.independent;
    final tag = switch (mastery) {
      _Mastery.independent => 'independent',
      _Mastery.assisted => 'assisted',
      _Mastery.revealed => 'revealed',
    };

    if (mastery == _Mastery.independent) {
      context.read<CompanionController>().reportCorrectAnswer();
    } else if (mastery == _Mastery.revealed) {
      context.read<CompanionController>().reportWrongAnswer();
    }

    ActivityService.logAttempt(
      sessionId: _sessionId!,
      skillTag: word.skillTag.isNotEmpty ? word.skillTag : SkillTags.cvcShortA,
      targetText: word.targetWord,
      wasCorrect: independent,
      selectedAnswer: '$tag:${spoken.isEmpty ? "(no answer)" : spoken}',
      responseTimeMs: responseTimeMs,
      wordId: word.wordId,
    );

    if (independent) {
      _independentCount++;
      final tier = _tierForIndex(_currentIndex);
      if (tier == _HelpTier.vowelWithheld) _mediumIndependentCount++;
      if (tier == _HelpTier.vowelAndLastWithheld) _hardIndependentCount++;
    }

    setState(() {
      _showReveal = false;
      _showFeedback = true;
    });

    Future.delayed(const Duration(milliseconds: 1700), () {
      if (!mounted) return;
      if (_currentIndex >= _words.length - 1) {
        _finishLevel();
      } else {
        setState(() => _currentIndex++);
        _showNextWord();
      }
    });
  }

  void _onChunkTap(int chunkIndex) {
    if (_showFeedback) return;

    // Tapping ANY letter always speaks its sound, even one the visual
    // scaffold is withholding: hearing a sound is not the same as being
    // shown the letter, and a tap that does nothing at all just reads as
    // broken to a child.
    final word = _words[_currentIndex];
    final chunks = GraphemeChunker.chunk(word.targetWord);
    final sound = word.soundForChunk(chunkIndex, chunks);
    if (sound != null) {
      debugPrint('[MonsterNames] tap chunk $chunkIndex "${chunks[chunkIndex]}"'
          ' -> ${sound.ipaSymbol} ${sound.bestUrl ?? "NO-AUDIO"}');
      WordAudioService.playSound(sound);
    } else {
      debugPrint('[MonsterNames] tap chunk $chunkIndex '
          '"${chunks[chunkIndex]}" -> no matching sound '
          '(word has ${word.sounds.length} sounds, ${chunks.length} chunks)');
    }

    // The visual peek stays gated by the fading-scaffold tiers.
    if (_showReveal) return;
    if (_attemptStage != 1 && !_isChunkAvailable(chunkIndex)) return;
    _peekTimer?.cancel();
    setState(() => _peekedChunkIndex = chunkIndex);
    _peekTimer = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() => _peekedChunkIndex = null);
    });
  }

  /// How long to hold a reveal on screen — long enough for its audio to
  /// finish, and never shorter than the original silent timing.
  Duration _revealHoldFor(MonsterWord word) {
    final playable = word.sounds.where((s) => s.bestUrl != null).length;
    if (playable == 0 && !word.hasWordAudio) {
      return const Duration(milliseconds: 1600);
    }
    final ms = 900 + playable * 620 + (word.hasWordAudio ? 1100 : 0);
    return Duration(milliseconds: ms < 1600 ? 1600 : ms);
  }

  /// The second-chance hint: play each sound in order, lighting its chunk as
  /// it goes, WITHOUT saying the whole word — blending it is the child's job.
  Future<void> _playSoundOutHint() async {
    final hintIndex = _currentIndex;
    final word = _words[hintIndex];
    if (word.sounds.isEmpty) return;

    await WordAudioService.soundOut(
      BankWord(
        wordId: word.wordId,
        text: word.targetWord,
        skillTag: word.skillTag,
        sounds: word.sounds,
      ),
      shouldContinue: () =>
      mounted &&
          _currentIndex == hintIndex &&
          _attemptStage == 1 &&
          !_showFeedback,
      onSound: (i) {
        if (!mounted) return;
        setState(() => _peekedChunkIndex = i < 0 ? null : i);
      },
    );
    if (!mounted) return;
    setState(() => _peekedChunkIndex = null);
  }

  /// Sounds the word out on a reveal: each chunk in turn, lighting up as it
  /// plays, then the whole word said naturally. Only reachable after the
  /// child has already had their tries, so it can't stand in for decoding.
  Future<void> _playRevealAudio() async {
    final revealIndex = _currentIndex;
    final word = _words[revealIndex];
    if (word.sounds.isEmpty && !word.hasWordAudio) return;

    await WordAudioService.soundOut(
      BankWord(
        wordId: word.wordId,
        text: word.targetWord,
        skillTag: word.skillTag,
        audioUrl: word.audioUrl,
        sounds: word.sounds,
      ),
      shouldContinue: () =>
      mounted && _showReveal && _currentIndex == revealIndex,
      onSound: (i) {
        if (!mounted) return;
        setState(() => _peekedChunkIndex = i < 0 ? null : i);
      },
    );
    if (!mounted) return;
    setState(() => _peekedChunkIndex = null);
  }

  bool _isChunkAvailable(int chunkIndex) {
    final chunks = GraphemeChunker.chunk(_words[_currentIndex].targetWord);
    final tier = _tierForIndex(_currentIndex);
    if (tier == _HelpTier.full) return true;
    final vowelIdx = GraphemeChunker.vowelChunkIndex(chunks);
    if (tier == _HelpTier.vowelWithheld) return chunkIndex != vowelIdx;
    final lastIdx = chunks.length - 1;
    return chunkIndex != vowelIdx && chunkIndex != lastIdx;
  }

  // ── UI ────────────────────────────────────────────────────────

  Future<void> _handleBack() async {
    if (_phase != _Phase.playing) {
      widget.onBack();
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave game?',
      message: 'Your progress in this round will be lost.',
      confirmLabel: 'Leave',
      cancelLabel: 'Keep playing',
    );
    if (leave && mounted) widget.onBack();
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
            colors: [Color(0xFFEDE9FE), Color(0xFFDBEAFE), Color(0xFFE0F2FE)],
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
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(title, style: gameFont(size: 22, weight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLevelSelect() {
    return Column(
      children: [
        _buildHeader('Monster Names'),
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
                      'Sound out each monster\'s made-up name to defeat it!',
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
                        style: gameFont(size: 13, color: const Color(0xFFDC2626)),
                      ),
                    ),
                  const SizedBox(height: 12),
                  LevelPathWidget(
                    unlockedLevel: _unlockedLevel,
                    maxLevel: ActivityService.maxLevel,
                    onSelectLevel: _startLevel,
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
    final word = _words[_currentIndex];
    final chunks = GraphemeChunker.chunk(word.targetWord);

    return Column(
      children: [
        _buildHeader('Level $_selectedLevel'),
        const SizedBox(height: 12),
        _buildWordTrail(),
        const SizedBox(height: 4),
        Text('${_currentIndex + 1} / ${_words.length}',
            style: gameFont(size: 15, color: const Color(0xFF6B7280))),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BattleScene(
                    key: ValueKey(_currentIndex),
                    attack: _showFeedback,
                    monsterAsset: _monsterAsset(),
                    chunks: chunks,
                    chunkAvailable: List.generate(
                      chunks.length,
                          (i) => _attemptStage == 1 || _isChunkAvailable(i),
                    ),
                    peekedIndex: _peekedChunkIndex,
                    onChunkTap: _onChunkTap,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 32, vertical: 20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      word.targetWord,
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1E1B4B),
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_showReveal) _buildRevealCaption(),
                  if (_showUnheard && !_showReveal && !_showFeedback)
                    _buildUnheardCaption(),
                  if (_attemptStage == 1 &&
                      !_showReveal &&
                      !_showFeedback &&
                      !_showUnheard)
                    _buildHintCaption(),
                  if (!_showFeedback && !_showReveal) _buildMicButton(),
                  if (_showFeedback) _buildWordFeedback(),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _monsterAsset() => monsterNamesAssets[
  ((_selectedLevel ?? 1) - 1).clamp(0, monsterNamesAssets.length - 1)];

  /// Shown when the recording came back unusable. Deliberately blames the
  /// microphone, not the child — they may well have read it perfectly.
  Widget _buildUnheardCaption() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          const Icon(Icons.mic_off, color: Color(0xFF6B7280), size: 26),
          const SizedBox(height: 4),
          Text(
            "I didn't quite catch that",
            style: gameFont(
                size: 15,
                weight: FontWeight.w700,
                color: const Color(0xFF6B7280)),
          ),
          const SizedBox(height: 2),
          Text(
            'Tap and say it once more',
            style: gameFont(size: 13, color: const Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  Widget _buildHintCaption() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        'Here\'s every sound — try it once more!',
        style: gameFont(size: 14, weight: FontWeight.w600, color: const Color(0xFF7C3AED)),
      ),
    );
  }

  Widget _buildRevealCaption() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          Text(
            'That\'s a tricky one!',
            style: gameFont(size: 15, weight: FontWeight.w700, color: const Color(0xFF6B7280)),
          ),
          const SizedBox(height: 4),
          Text(
            'Here\'s how it breaks down.',
            style: gameFont(size: 13, color: const Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  Widget _buildWordTrail() {
    return SizedBox(
      height: 34,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: List.generate(_words.length, (i) {
            if (i < _currentIndex) {
              return const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text('✅', style: TextStyle(fontSize: 18)),
              );
            }
            if (i == _currentIndex) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: Image(
                    image: AssetImage(_monsterAsset()),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                  ),
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: Color(0xFFD1D5DB),
                  shape: BoxShape.circle,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildMicButton() {
    return GestureDetector(
      onTap: _analyzing ? null : _handleMicTap,
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _listening ? const Color(0xFFEF4444) : const Color(0xFF6366F1),
          boxShadow: [
            BoxShadow(
              color: (_listening ? const Color(0xFFEF4444) : const Color(0xFF6366F1))
                  .withValues(alpha: 0.35 + (_soundLevel / 30).clamp(0.0, 0.35)),
              blurRadius: 16 + _soundLevel,
              spreadRadius: 2,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: _analyzing
            ? const SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
              strokeWidth: 3, color: Colors.white),
        )
            : Icon(
          _listening ? Icons.stop : Icons.mic,
          color: Colors.white,
          size: 36,
        ),
      ),
    );
  }

  /// Always positive — independent, assisted, and revealed answers all
  /// look identical on screen, per the design doc.
  Widget _buildWordFeedback() {
    return Column(
      children: [
        const Icon(Icons.check_circle, color: Color(0xFF6FCF97), size: 40),
        const SizedBox(height: 8),
        Text(
          'You defeated it!',
          style: gameFont(size: 17, weight: FontWeight.w700),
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_passed)
                        MonsterDefeatAnimation(
                          monsterAsset: _monsterAsset(),
                          onFinished: () {
                            if (mounted) {
                              setState(() => _showSuccessModal = true);
                            }
                          },
                        )
                      else
                        SizedBox(
                          width: 90,
                          height: 90,
                          child: Image(
                            image: AssetImage(_monsterAsset()),
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.none,
                          ),
                        ),
                      const SizedBox(height: 16),
                      Text(
                        '$_accuracyPercent% independent accuracy',
                        style: gameFont(size: 22, weight: FontWeight.w700),
                      ),
                      if (!_passed) ...[
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Text(
                            'You need 80% on your own, plus at least 2 out of 3 on the trickier words, to unlock the next level. Give it another try!',
                            textAlign: TextAlign.center,
                            style: gameFont(size: 15, color: const Color(0xFF6B7280))
                                .copyWith(height: 1.4),
                          ),
                        ),
                        const SizedBox(height: 28),
                        ElevatedButton(
                          onPressed: () => _startLevel(_selectedLevel!),
                          child: Text('Try Again',
                              style: gameFont(size: 16, weight: FontWeight.w700, color: Colors.white)),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => setState(() {
                            _selectedLevel = null;
                            _phase = _Phase.levelSelect;
                            context.read<CompanionController>().updateScreenContext({
                              'screen': 'monster_names_level_select', // change per game
                              'description': 'Child is choosing a level, no round started yet.',
                            });
                          }),
                          child: Text('Back to Levels',
                              style: gameFont(size: 15, color: const Color(0xFF6B7280))),
                        ),
                      ] else ...[
                        const SizedBox(height: 28),
                        ElevatedButton(
                          onPressed: () => setState(() {
                            _selectedLevel = null;
                            _phase = _Phase.levelSelect;
                            context.read<CompanionController>().updateScreenContext({
                              'screen': 'monster_names_level_select', // change per game
                              'description': 'Child is choosing a level, no round started yet.',
                            });
                          }),
                          child: Text('Back to Levels',
                              style: gameFont(size: 16, weight: FontWeight.w700, color: Colors.white)),
                        ),
                      ],
                      const SizedBox(height: 24),
                      ActivityResultReport(
                        key: ValueKey(_sessionId),
                        sessionId: _sessionId,
                        activityName: 'Monster Names',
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
          ],
        ),
        SuccessModal(
          isOpen: _showSuccessModal,
          type: 'activity-complete',
          title: 'Monster Defeated!',
          message:
          'You scored $_accuracyPercent% independent accuracy on Level $_selectedLevel.',
          pointsEarned: _independentCount * 10,
          onClose: () {
            // Stay on the results so the report can be read.
            setState(() => _showSuccessModal = false);
          },
        ),
      ],
    );
  }
}

/// The warrior-vs-monster visual for a single question. A fresh monster
/// appears for each new word (driven by the `ValueKey(_currentIndex)` the
/// caller assigns, which recreates this widget's state).
///
/// While answering, the word's letter-chunk tiles sit in a row above the
/// warrior — tap one to peek (a brief visual pulse), gated by the current
/// scaffold tier. On defeat, those SAME tiles animate: they fly together
/// and stack into a blade shape right in the warrior's hand — the chunks
/// literally becoming the weapon, per the design doc's "chunks snap
/// together and the weapon attacks" — then the assembled blade flies
/// across and strikes the monster, which poofs away.
class _BattleScene extends StatefulWidget {
  final bool attack;
  final String monsterAsset;
  final List<String> chunks;
  final List<bool> chunkAvailable;
  final int? peekedIndex;
  final void Function(int) onChunkTap;

  const _BattleScene({
    super.key,
    required this.attack,
    required this.monsterAsset,
    required this.chunks,
    required this.chunkAvailable,
    required this.peekedIndex,
    required this.onChunkTap,
  });

  @override
  State<_BattleScene> createState() => _BattleSceneState();
}

class _BattleSceneState extends State<_BattleScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const double _canvasWidth = 320;
  static const double _canvasHeight = 186;
  static const Offset _warriorCenter = Offset(58, 138);
  static const Offset _monsterCenter = Offset(250, 138);
  static const Offset _bladeAnchor = Offset(96, 138);
  static const double _spreadY = 22;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    if (widget.attack) _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _BattleScene old) {
    super.didUpdateWidget(old);
    if (widget.attack && !old.attack) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static const double _swordWidth = 34;
  static const double _swordHeight = 50;
  // Fractions down the sword sprite (see monster_names_weapon.png): blade
  // tip near the top, grip/hand-hold around 73% down.
  static const double _swordGripFraction = 0.73;
  static const double _bladeTopFraction = 0.09;
  static const double _bladeBottomFraction = 0.42;

  List<Offset> _spreadPositions(int n) {
    final startX = _canvasWidth / 2 - (n - 1) * 19;
    return List.generate(n, (i) => Offset(startX + i * 38, _spreadY));
  }

  /// Where the sword sprite sits once assembled — anchored so its grip
  /// lines up with the warrior's hand.
  Offset get _swordTopLeft => Offset(
    _bladeAnchor.dx - _swordWidth / 2,
    _bladeAnchor.dy - _swordHeight * _swordGripFraction,
  );

  /// One slot per letter chunk, running down the sword's actual blade so
  /// the letters land ON the weapon as it forms, tip-first.
  List<Offset> _bladePositions(int n) {
    final top = _swordTopLeft.dy + _swordHeight * _bladeTopFraction;
    final bottom = _swordTopLeft.dy + _swordHeight * _bladeBottomFraction;
    if (n == 1) return [Offset(_bladeAnchor.dx, (top + bottom) / 2)];
    final step = (bottom - top) / (n - 1);
    return List.generate(n, (i) => Offset(_bladeAnchor.dx, top + i * step));
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.chunks.length;
    if (n == 0) return const SizedBox(height: _canvasHeight);
    final spread = _spreadPositions(n);
    final blade = _bladePositions(n);

    return SizedBox(
      width: _canvasWidth,
      height: _canvasHeight,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;

          double warriorLunge = 0;
          double groupDx = 0;
          double groupDy = 0;
          double assembleT = 0;
          double tileOpacity = 1;
          double monsterOpacity = 1;
          double monsterScale = 1;

          if (widget.attack) {
            // 0.00-0.30: tiles fly together and stack into a blade.
            // 0.30-0.65: the assembled blade flies across to the monster.
            // 0.55-1.00: monster reacts and poofs away; blade fades after
            // impact.
            assembleT = (t / 0.30).clamp(0.0, 1.0);
            final flyT = ((t - 0.30) / 0.35).clamp(0.0, 1.0);
            final poofT = ((t - 0.55) / 0.45).clamp(0.0, 1.0);

            warriorLunge = sin(flyT * pi) * 10;
            groupDx = flyT * (_monsterCenter.dx - _bladeAnchor.dx - 14);
            groupDy = flyT * (_monsterCenter.dy - _bladeAnchor.dy) * 0.08;
            tileOpacity = 1 - ((t - 0.72) / 0.28).clamp(0.0, 1.0);
            monsterOpacity = (1 - poofT).clamp(0.0, 1.0);
            monsterScale = 1 - poofT * 0.7;
          }

          // Answering: normal boxed, tappable letter tiles in a row.
          // Attacking: those same letters shrink, lose their box, and fly
          // onto the sword sprite's actual blade — so what appears is one
          // real sword with the word's letters on it, not a stack of
          // separate tiles.
          final tiles = List.generate(n, (i) {
            final available = widget.attack || widget.chunkAvailable[i];
            final peeked = !widget.attack && widget.peekedIndex == i;

            if (widget.attack) {
              final pos =
              Offset.lerp(spread[i], blade[i], assembleT)!.translate(
                  groupDx, groupDy);
              final boxT = (1 - assembleT).clamp(0.0, 1.0);
              return Positioned(
                left: pos.dx - 17,
                top: pos.dy - 12,
                child: Opacity(
                  opacity: tileOpacity,
                  child: Container(
                    width: 34,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FF).withValues(alpha: boxT * 0.9),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      widget.chunks[i],
                      style: gameFont(
                        size: 12 - assembleT * 2,
                        weight: FontWeight.w800,
                        color: const Color(0xFF241F4D),
                      ),
                    ),
                  ),
                ),
              );
            }

            final pos = spread[i];
            const tileSize = 34.0;
            return Positioned(
              left: pos.dx - tileSize / 2,
              top: pos.dy - tileSize / 2,
              child: GestureDetector(
                onTap: () => widget.onChunkTap(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: tileSize,
                  height: tileSize,
                  decoration: BoxDecoration(
                    color: peeked
                        ? const Color(0xFFFBBF24)
                        : available
                        ? const Color(0xFFEEF2FF)
                        : const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: peeked
                          ? const Color(0xFFF59E0B)
                          : available
                          ? const Color(0xFF6366F1)
                          : const Color(0xFF9CA3AF),
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: available
                      ? Text(
                    widget.chunks[i],
                    style: gameFont(
                      size: 15,
                      weight: FontWeight.w700,
                      color: const Color(0xFF3730A3),
                    ),
                  )
                      : const Icon(Icons.question_mark,
                      size: 14, color: Color(0xFF6B7280)),
                ),
              ),
            );
          });

          // The real sword sprite, forming as the letters converge onto
          // it and traveling with them through the attack.
          final swordPos = _swordTopLeft.translate(groupDx, groupDy);
          final sword = widget.attack
              ? Positioned(
            left: swordPos.dx,
            top: swordPos.dy,
            child: Opacity(
              opacity: (assembleT * tileOpacity).clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.55 + assembleT * 0.45,
                alignment: const Alignment(0, 0.46),
                child: const SizedBox(
                  width: _swordWidth,
                  height: _swordHeight,
                  child: Image(
                    image: AssetImage(weaponAsset),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                  ),
                ),
              ),
            ),
          )
              : const SizedBox.shrink();

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: _warriorCenter.dx - 29 + warriorLunge,
                top: _warriorCenter.dy - 38,
                child: const SizedBox(
                  width: 58,
                  height: 76,
                  child: Image(
                    image: AssetImage(warriorAsset),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                  ),
                ),
              ),
              Positioned(
                left: _monsterCenter.dx - 38,
                top: _monsterCenter.dy - 38,
                child: Opacity(
                  opacity: monsterOpacity,
                  child: Transform.scale(
                    scale: monsterScale,
                    child: SizedBox(
                      width: 76,
                      height: 76,
                      child: Image(
                        image: AssetImage(widget.monsterAsset),
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.none,
                      ),
                    ),
                  ),
                ),
              ),
              sword,
              ...tiles,
            ],
          );
        },
      ),
    );
  }
}
