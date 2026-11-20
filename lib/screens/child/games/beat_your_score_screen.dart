// lib/screens/child/beat_your_score_screen.dart
//
// "Beat Your Score" — Reading/Decoding activity #7, built to the final
// design doc: a girl is lost and needs to find her way home; the child
// walks her home by reading a passage aloud, one word at a time — a flower
// blooms on the path per word (every outcome blooms it — this is never a
// hard fail). After finishing the passage once (Read 1, the unaided
// baseline that decides leveling), the child reads it again (Read 2) to
// beat their own score, then sees a friendly comparison. Advancing needs
// 95%+ independent accuracy on Read 1 across at least 3 of the child's
// last 5 passages at that level — a rolling window, not a single pass/fail
// per playthrough.
//
// Audio follows the same shape as Monster Names, from the same shared
// tables: a first wrong answer spells the word out sound by sound (w - a - s)
// from `phonemes`, and only a second wrong answer speaks the whole word from
// `words.audio_normal_url` before moving on. The whole word is never played
// earlier, so hearing it can't stand in for blending it.
//
// Passages come from the shared `words` table as content_type = 'sentence'
// rows (word_sequence gives their words in reading order), linked per level
// through `activity_words` — see supabase_scripts/
// beat_your_score_sentence_seed.sql. beat_your_score_data.dart is kept as a
// fallback for when that content isn't reachable, in which case the game
// runs silently on its text scaffolds. Progress tracking goes through the
// shared activity_* tables via ActivityService — no new tables.

import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';

import '../../../services/activity_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/letter_sounds.dart';
import '../../../services/phonics_api_service.dart';
import '../../../services/skill_tags.dart';
import '../../../services/supabase_client.dart';
import '../../../services/word_audio_service.dart';
import '../../../widgets/level_path_widget.dart';
import '../../../widgets/passage_freed_animation.dart';
import '../../../widgets/success_modal.dart';
import 'beat_your_score_data.dart';
import 'monster_names_data.dart' show GraphemeChunker;
import 'package:provider/provider.dart';
import '../../../providers/companion_controller.dart';
import '../../../theme/app_theme.dart' show AppNav;
import '../../../widgets/activity_result_report.dart';

const String _girlAsset = 'assets/images/beat_your_score_girl.png';
const String _homeAsset = 'assets/images/beat_your_score_home.png';
const String _flowerClosedAsset =
    'assets/images/beat_your_score_flower_closed.png';
const String _flowerOpenAsset = 'assets/images/beat_your_score_flower_open.png';

/// Judges a spoken attempt at one real passage word. Simpler than Monster
/// Names' nonsense-word matcher (no digraph canonicalization needed for
/// real dictionary words) — lowercases, strips punctuation, and allows a
/// small length-scaled edit-distance tolerance for speech-to-text noise.
class PassageWordChecker {
  PassageWordChecker._();

  static String _clean(String s) =>
      s.toLowerCase().replaceAll(RegExp(r"[^a-z']"), '');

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

  /// Short, high-frequency sight words are acoustically reduced in normal
  /// speech (e.g. "a" said as a schwa, transcribed "uh") in ways that plain
  /// spelling edit-distance can't catch — it's not a 1-2 letter typo, it's
  /// a completely different-looking transcription of the same sound. This
  /// covers every word of length <=3 that actually appears across the
  /// passage bank (see beat_your_score_data.dart), not just a few of them.
  static const Map<String, List<String>> _sightWordAliases = {
    'a': ['a', 'uh', 'ah', 'the'],
    'an': ['an', 'uhn', 'un'],
    // "the" is the single worst word for speech recognition here: an
    // unstressed schwa plus a voiced "th" carries almost no acoustic signal
    // on its own, and it is also the most common word in the passages (51
    // occurrences), so it can sink a whole read by itself. Every variant
    // below was actually captured from live attempts at reading "the".
    'the': [
      'the', 'thee', 'thuh', 'tha', 'duh', 'da', 'de', 'dee',
      'be', 'bee', 'lee', 'me', 'ze', 'zee', 'tee', 've',
    ],
    'to': ['to', 'too', 'ta', 'tuh'],
    'of': ['of', 'uv', 'ov'],
    'was': ['was', 'wuz', 'woz'],
    // From live transcripts, not a guess: a correctly-read "has" came back as
    // "Hi." three times in a row for the same speaker. Scoped to this target
    // only — "Hi" can still never be credited to any other word, and it stays
    // in the unusable-recording list for every other case.
    'has': ['has', 'haz', 'haas', 'hi'],
    'is': ['is', 'iz'],
    'it': ['it', 'iht'],
    'on': ['on', 'awn'],
    'in': ['in', 'ihn'],
    'as': ['as', 'az'],
    'up': ['up', 'uhp'],
    'by': ['by', 'bi'],
    'he': ['he', 'hee', 'ee'],
    'his': ['his', 'hiz'],
    'her': ['her', 'hur'],
    'she': ['she', 'shee'],
    'for': ['for', 'four', 'fer'],
    'and': ['and', 'an', 'n'],
    // Confirmed from real transcripts (not a guess): the transcription
    // backend repeatedly snaps short "-an" words to the common word "then"
    // for at least one real speaker — "van" heard as "then" twice in a row,
    // "can" heard as "then" once. Rather than loosen the general edit
    // distance (which would start accepting genuinely wrong short words
    // too), only these specific words accept that one specific confusion.
    // The short "-an" family is consistently confused with "then" and "and"
    // by the recogniser — all captured live, repeatedly, while the child was
    // reading the highlighted word. Since the child can only be reading the
    // word that's highlighted, the target is trusted over the identical-
    // looking passage word here.
    'van': ['van', 'then', 'and', 'van.'],
    'can': ['can', 'then', 'and', 'khan'],
    'man': ['man', 'then', 'and', 'mann'],
    'ran': ['ran', 'then', 'and', 'run'],
  };

  /// How far a transcription may sit from the target. This can afford to be
  /// generous because [isCorrect] also requires the target to be the BEST
  /// match in the passage — on its own a loose threshold credited "Bag." to
  /// "Dad", but the passage-wide check now rejects that.
  static int _threshold(int length) {
    if (length <= 3) return 2;
    if (length <= 6) return 3;
    if (length <= 9) return 4;
    return 5;
  }

  /// Phrases the speech-to-text model falls back on when it can't actually
  /// find a word in the audio. These are real, repeatedly-captured outputs
  /// from this app — "pet" came back as "Thank you." and "Good.", "has" as
  /// "Guys...", "red" as "I", and sometimes just "." — none of which share
  /// anything with the word the child read. Whisper is built for continuous
  /// speech and invents filler like this on short, isolated clips.
  ///
  /// Treating these as a wrong answer is what made correctly-read words score
  /// as mistakes. They mean "the recording wasn't usable", not "the child
  /// misread", so the child is simply asked to say it again instead.
  static const Set<String> _unintelligible = {
    '', 'thank you', 'thanks', 'thank you very much', 'thanks for watching',
    'you', 'bye', 'goodbye', 'okay', 'ok', 'hi', 'hey', 'hello', 'so',
    'yeah', 'yes', 'no', 'all right', 'alright', 'good', 'i', 'oh', 'um',
    'hmm', 'mm', 'uh huh', 'right', 'well', 'and', 'guys', 'hi guys',
    'the end', 'subscribe', 'music', 'applause', 'beep', 'beep beep',
  };

  /// True when [spoken] carries no usable word at all. Only consult this
  /// AFTER [isCorrect] has returned false, so a legitimate answer that
  /// happens to be one of these words (e.g. the target really is "the")
  /// is never discarded.
  static bool isUnintelligible(String spoken) {
    final cleaned = spoken
        .toLowerCase()
        .replaceAll(RegExp(r"[^a-z' ]"), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return true;
    if (_unintelligible.contains(cleaned)) return true;

    // The child is reading ONE word. A whole phrase coming back means the
    // recogniser invented a sentence rather than hearing the word — captured
    // examples include "I can't watch." and "Welcome to the" for single
    // words. Two tokens are left alone, since a word can legitimately be
    // transcribed split in half ("clam brist"), and isCorrect already
    // rejoins those before this is ever consulted.
    if (cleaned.split(' ').length >= 3) return true;
    return false;
  }

  /// All the ways the utterance could be carved into a single word: each
  /// word alone, plus every contiguous run joined together. Speech-to-text
  /// sometimes splits one word into fragments, or drops filler in beside it,
  /// so a correct read can otherwise fail purely on tokenisation.
  static Set<String> _candidatesFrom(String spoken) {
    final spokenWords = spoken
        .toLowerCase()
        .split(RegExp(r"[^a-z']+"))
        .where((w) => w.isNotEmpty)
        .toList();
    final candidates = <String>{_clean(spoken)};
    for (int start = 0; start < spokenWords.length; start++) {
      final buffer = StringBuffer();
      for (int end = start; end < spokenWords.length; end++) {
        buffer.write(spokenWords[end]);
        candidates.add(_clean(buffer.toString()));
      }
    }
    candidates.removeWhere((c) => c.isEmpty);
    return candidates;
  }

  /// Smallest edit distance between [word] and anything the utterance could
  /// be read as.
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
  /// [vocabulary] is every word in the passage being read. This is the key
  /// to accepting mishearings without inventing a lookup table for each of
  /// the ~190 words: the child can only be reading a word from this passage,
  /// so a wobbly transcription is credited to the target only when no OTHER
  /// word in the passage is a strictly better fit. That lets tolerance be
  /// generous (fixing correct reads being marked wrong) while still refusing
  /// the false positives a plain loose threshold produced — "Bag." is no
  /// longer credited to "Dad", because the passage also contains "bags",
  /// which matches far better.
  static bool isCorrect(
      String target,
      String spoken, {
        List<String> vocabulary = const [],
      }) {
    final targetClean = _clean(target);
    if (targetClean.isEmpty || spoken.trim().isEmpty) return false;

    final candidates = _candidatesFrom(spoken);
    if (candidates.isEmpty) return false;

    // A known pronunciation variant is always good enough.
    final aliases = _sightWordAliases[targetClean];
    if (aliases != null) {
      for (final c in candidates) {
        if (aliases.contains(c)) return true;
      }
    }

    final threshold = _threshold(targetClean.length);
    final targetDistance = _bestDistance(targetClean, candidates);
    if (targetDistance > threshold) return false;

    // Some matches are strong enough to accept outright, without consulting
    // the rest of the passage. The child is reading the ONE word that is
    // highlighted, so when the audio already matches it this well there is
    // nothing to arbitrate — and it was exactly this arbitration that marked
    // correct Level 2 and 3 reads wrong, because those passages are full of
    // near-twins (then/they/their beside "the", deeper beside "steeper",
    // bushes beside "pushed", small beside "tall", ball beside "tail"). A
    // correctly-read word whose transcription wobbled by one letter was
    // handed to the twin that happened to sit one edit closer.
    if (targetDistance == 0) return true;

    // A clipped or extended tail — "then" coming back as "the", "small" as
    // "smal", "hesitated" as "hesitate". Losing or gaining a trailing sound
    // is how the recogniser fails on a correctly-read word; it is not how a
    // child misreads one.
    for (final c in candidates) {
      if (_isTailWobble(targetClean, c)) return true;
    }

    // Longer words carry enough signal that one wrong letter (two, once they
    // are really long) can't be anything but a transcription slip.
    if (targetClean.length >= 6 && targetDistance <= 1) return true;
    if (targetClean.length >= 10 && targetDistance <= 2) return true;

    // Anything looser still has to beat every other word in the passage —
    // this is what keeps "Bag." off "Dad" (the passage's own "bags" fits
    // better) and "tall" off "small".
    for (final other in vocabulary) {
      final otherClean = _clean(other);
      if (otherClean.isEmpty || otherClean == targetClean) continue;
      if (_bestDistance(otherClean, candidates) < targetDistance) return false;
    }
    return true;
  }

  /// True when [candidate] is [target] with up to two characters missing or
  /// added at the end (or vice versa) — the signature of the recogniser
  /// clipping a word's tail rather than the child reading a different word.
  static bool _isTailWobble(String target, String candidate) {
    final shorter = target.length <= candidate.length ? target : candidate;
    final longer = target.length <= candidate.length ? candidate : target;
    if (shorter.length < 3) return false;
    if (longer.length - shorter.length > 2) return false;
    return longer.startsWith(shorter);
  }
}

enum _Phase { loading, levelSelect, playing, levelDone }
enum _Mastery { independent, assisted, revealed }

class BeatYourScoreScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const BeatYourScoreScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<BeatYourScoreScreen> createState() => _BeatYourScoreScreenState();
}

class _BeatYourScoreScreenState extends State<BeatYourScoreScreen> {
  static const String _activityCode = 'beat_your_score';
  static const String _activityName = 'Beat Your Score';
  static const String _activityDomain = 'reading_decoding';
  static const double _advanceThreshold = 95.0;

  _Phase _phase = _Phase.loading;
  String? _error;

  String? _childId;
  String? _activityId;
  int _unlockedLevel = 1;

  int? _selectedLevel;
  Passage? _passage;

  /// `words.id` of the current passage when it came from the shared bank.
  /// Null only on the local-content fallback, where there is no row to point
  /// at. Stored on every attempt so history ties back to the exact passage.
  String? _passageWordId;

  /// The passage as it came from the bank, carrying each word's recording and
  /// sound breakdown. Null on the local-content fallback, in which case the
  /// game runs silently on its text scaffolds exactly as before.
  BankPassage? _bankPassage;
  String? _sessionId;
  DateTime? _levelStartedAt;

  int _readNumber = 1;
  int _currentWordIndex = 0;
  int _attemptStage = 0;

  /// How many times the recogniser returned nothing usable for the current
  /// word. Capped so a genuinely silent child still moves on.
  int _unheardCount = 0;
  bool _showUnheard = false;
  static const int _maxUnheardRetries = 2;
  bool _showReveal = false;
  bool _showFeedback = false;
  bool _celebrating = false;
  bool _showRead2Prompt = false;
  DateTime? _readStartTime;
  DateTime? _wordShownAt;

  int _independentCount = 0;
  int _read1IndependentCount = 0;
  int _read1Accuracy = 0;
  double _read1Wcpm = 0;
  int _read2Accuracy = 0;

  /// Words missed (not read correctly first time) during the read in
  /// progress, and a saved copy per read so they can be shown at the end.
  final List<String> _currentMissed = [];
  List<String> _read1Missed = [];
  List<String> _read2Missed = [];
  double _read2Wcpm = 0;
  bool _passed = false;
  bool _showSuccessModal = false;

  final _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _silenceTimer;
  DateTime? _recordingStartedAt;
  bool _stopping = false;

  /// Keep capturing for a moment after the stop request. Measured from real
  /// recordings: the attempts that transcribed WRONG still had 57-82% of
  /// their peak energy in the final frames (the child was mid-word when
  /// recording stopped), while every correct one had faded to 3-7%. Losing a
  /// word's final consonant makes it unrecognisable, and the transcriber then
  /// returns a hallucinated stock phrase ("Thank you.", "Good.") which was
  /// scored as a wrong answer even though the word was read correctly.
  static const Duration _tailCapture = Duration(milliseconds: 450);

  /// Also guarantee a usable clip length — one real recording contained no
  /// speech at all because it was stopped almost immediately.
  static const Duration _minRecording = Duration(milliseconds: 1100);
  String? _recordingPath;
  bool _listening = false;
  bool _analyzing = false;

  /// True once analysing has run long enough to be worth explaining — the
  /// speech server spins down when idle, so the first word can wait on it.
  bool _slowAnalyze = false;
  Timer? _slowAnalyzeTimer;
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
    _slowAnalyzeTimer?.cancel();
    _recorder.dispose();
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
            'screen': 'beat-your_score_level_select', // change per game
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
          'screen': 'beat-your_score_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load Beat Your Score: $e';
        _phase = _Phase.levelSelect;
        context.read<CompanionController>().updateScreenContext({
          'screen': 'beat-your_score_level_select', // change per game
          'description': 'Child is choosing a level, no round started yet.',
        });
      });
    }
  }

  // ── Level / passage flow ─────────────────────────────────────

  Future<void> _startLevel(int level) async {
    _levelStartedAt = DateTime.now();
    if (level > _unlockedLevel || _childId == null || _activityId == null) {
      return;
    }

    // Which passage the child read last time. This used to be recovered
    // from the attempt's `skill_tag`, which meant a passage id was sitting
    // in the skill column — the Recommendation Engine would have ranked it
    // as a skill. `word_id` is where a passage's identity already belongs.
    final recentPassageIds = await ActivityService.recentWordIds(
      childId: _childId!,
      activityId: _activityId!,
      levelNumber: level,
    );
    final passage = await _pickPassage(level, recentPassageIds);

    final sessionId = await ActivityService.startSession(
      childId: _childId!,
      activityId: _activityId!,
      levelNumber: level,
      totalRounds: passage.words.length,
    );

    if (!mounted) return;
    setState(() {
      _selectedLevel = level;
      _passage = passage;
      _sessionId = sessionId;
      _readNumber = 1;
      _currentWordIndex = 0;
      _independentCount = 0;
      _currentMissed.clear();
      _read1Missed = [];
      _read2Missed = [];
      _passed = false;
      _celebrating = false;
      _showRead2Prompt = false;
      _showSuccessModal = false;
      _readStartTime = DateTime.now();
      _phase = _Phase.playing;
    });
    _showNextWord();
  }

  /// Passages come from the shared `words` table (content_type 'sentence'),
  /// linked per level through `activity_words` — the same shared-content
  /// pattern Monster Names uses.
  ///
  /// The local bank in beat_your_score_data.dart is kept as a fallback for
  /// the case where the seed hasn't been run yet or the fetch fails, so the
  /// game never dead-ends on a network or setup problem. The two are the
  /// same 24 passages, so a fallback round is indistinguishable to the child.
  Future<Passage> _pickPassage(int level, Set<String> excludeWordIds) async {
    final fromDb = await ActivityService.fetchPassages(
      activityId: _activityId!,
      levelNumber: level,
    );

    if (fromDb.isNotEmpty) {
      var options =
          fromDb.where((p) => !excludeWordIds.contains(p.wordId)).toList();
      if (options.isEmpty) options = fromDb;
      options.shuffle();
      final chosen = options.first;
      _passageWordId = chosen.wordId;
      _bankPassage = chosen;

      // Name the words in THIS passage that can actually be sounded out, so
      // "no audio" can be told apart from "no audio for the word you tried".
      final playable = <String>[];
      for (int i = 0; i < chosen.wordRows.length; i++) {
        final w = chosen.wordRows[i];
        if (w.hasSoundAudio || w.hasWordAudio) {
          playable.add('${w.text}'
              '(${w.hasSoundAudio ? "sounds" : ""}'
              '${w.hasSoundAudio && w.hasWordAudio ? "+" : ""}'
              '${w.hasWordAudio ? "word" : ""})');
        }
      }
      debugPrint('[BeatYourScore] passage ${chosen.passageId}: '
          '${chosen.wordRows.length} words, '
          '${playable.isEmpty ? "NONE have audio" : "audio on ${playable.join(", ")}"}');

      return Passage(id: chosen.passageId, text: chosen.text);
    }

    debugPrint('[BeatYourScore] no passages in DB for level $level — '
        'falling back to local content');
    _passageWordId = null;
    _bankPassage = null;
    // The local bank has no `word_id`s to exclude by, so a fallback round
    // may repeat the last passage. That only happens when the seed hasn't
    // run or the fetch failed, where finishing the round matters more.
    return BeatYourScoreBank.pick(level, excludeId: null);
  }

  void _showNextWord() {
    context.read<CompanionController>().updateScreenContext({
      'screen': 'beat_your_score',
      'level': _selectedLevel,
      'readNumber': _readNumber,
      'word': _currentTargetWord,
      'wordIndex': _currentWordIndex + 1,
    });
    setState(() {
      _attemptStage = 0;
      _unheardCount = 0;
      _showUnheard = false;
      _showReveal = false;
      _showFeedback = false;
      _wordShownAt = DateTime.now();
    });
  }

  Future<void> _finishRead() async {
    final words = _passage!.words;
    final accuracy = ((_independentCount / words.length) * 100).round();
    final elapsedMs =
        DateTime.now().difference(_readStartTime ?? DateTime.now()).inMilliseconds;
    final minutes = (elapsedMs / 60000).clamp(1 / 60, double.infinity);
    final wcpm = _independentCount / minutes;

    // One good passage is enough to advance: 95%+ on the first read unlocks
    // the next level immediately. If the first read falls short, the child is
    // shown exactly which words tripped them up and gets a second attempt at
    // the same passage — 95% on that second read also unlocks.
    final reachedThreshold = accuracy >= _advanceThreshold;

    if (_readNumber == 1) {
      _read1IndependentCount = _independentCount;
      _read1Accuracy = accuracy;
      _read1Wcpm = wcpm;
      _read1Missed = List<String>.from(_currentMissed);

      await ActivityService.completeSession(
        sessionId: _sessionId!,
        correctCount: _independentCount,
        totalRounds: words.length,
        score: _independentCount,
        passedOverride: reachedThreshold,
      );

      // Unlock (when earned), then recompute what to practise next — in
      // that order, so the recommendation never runs against a stale
      // unlocked level. finishSession is a no-op on the unlock when the
      // threshold wasn't reached, but still refreshes: a read that fell
      // short is exactly when the suggestion should change.
      await ActivityService.finishSession(
        childId: _childId!,
        activityId: _activityId!,
        levelNumber: _selectedLevel!,
        passed: reachedThreshold,
      );

      final unlockedNow = await ActivityService.getUnlockedLevelSafe(
        childId: _childId!,
        activityId: _activityId!,
        fallback: _unlockedLevel,
      );
      if (!mounted) return;
      setState(() {
        _passed = reachedThreshold;
        _unlockedLevel = unlockedNow;
        _celebrating = true;
      });
    } else {
      _read2Accuracy = accuracy;
      _read2Wcpm = wcpm;
      _read2Missed = List<String>.from(_currentMissed);

      // A strong second attempt unlocks too, if the first read didn't already.
      await ActivityService.finishSession(
        childId: _childId!,
        activityId: _activityId!,
        levelNumber: _selectedLevel!,
        passed: !_passed && reachedThreshold,
      );
      if (!_passed && reachedThreshold) {
        await ActivityService.markSessionPassed(sessionId: _sessionId!);
      }

      final unlockedNow = await ActivityService.getUnlockedLevelSafe(
        childId: _childId!,
        activityId: _activityId!,
        fallback: _unlockedLevel,
      );

      if (!mounted) return;
      setState(() {
        if (!_passed && reachedThreshold) _passed = true;
        _unlockedLevel = unlockedNow;
        _celebrating = true;
      });
    }
  }

  void _onCelebrationFinished() {
    if (!mounted) return;
    if (_readNumber == 1) {
      setState(() {
        _celebrating = false;
        _showRead2Prompt = true;
      });
    } else {
      setState(() {
        _celebrating = false;
        _phase = _Phase.levelDone;
        _showSuccessModal = true;
      });
    }
  }

  void _startRead2() {
    setState(() {
      _readNumber = 2;
      _currentWordIndex = 0;
      _independentCount = 0;
      _currentMissed.clear();
      _showRead2Prompt = false;
      _readStartTime = DateTime.now();
    });
    _showNextWord();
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
        '${dir.path}/beat_your_score_${DateTime.now().millisecondsSinceEpoch}.m4a';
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

      debugPrint('[BeatYourScore] recording started, path=$_recordingPath');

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

    debugPrint('[BeatYourScore] recording stopped, path=$path');

    if (path == null) {
      _submitAnswer('');
      return;
    }

    if (!kIsWeb) {
      final file = File(path);
      final exists = await file.exists();
      final size = exists ? await file.length() : -1;
      debugPrint('[BeatYourScore] recorded file exists=$exists size=${size}b');
    }

    setState(() => _analyzing = true);
    // The speech server sleeps when idle, so the FIRST word after opening a
    // game can wait on a cold start. Say so rather than showing a spinner
    // that looks identical to a hang.
    _slowAnalyzeTimer?.cancel();
    _slowAnalyzeTimer = Timer(const Duration(seconds: 6), () {
      if (mounted && _analyzing) setState(() => _slowAnalyze = true);
    });

    void finish() {
      _slowAnalyzeTimer?.cancel();
      setState(() {
        _analyzing = false;
        _slowAnalyze = false;
      });
    }

    try {
      final transcription = await PhonicsApiService.transcribeAudio(path);
      debugPrint('[BeatYourScore] transcription: "$transcription"');
      if (!mounted) return;
      finish();
      _submitAnswer(transcription);
    } catch (e) {
      debugPrint('[BeatYourScore] transcription FAILED: $e');
      if (!mounted) return;
      finish();
      // Treated as an unheard recording rather than a wrong answer: the
      // child read the word, the server just didn't answer in time.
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

  String get _currentTargetWord =>
      _passage!.words[_currentWordIndex].replaceAll(RegExp(r"[^a-zA-Z']"), '');

  void _submitAnswer(String spoken) {
    final target = _currentTargetWord;
    // Pass the whole passage so a mishearing is only credited to this word
    // when no other word in the passage fits it better.
    final correct = PassageWordChecker.isCorrect(
      target,
      spoken,
      vocabulary: _passage!.words,
    );

    debugPrint(
        '[BeatYourScore] target="$target" heard="$spoken" stage=$_attemptStage correct=$correct');

    // The recogniser returned filler rather than a word — the recording
    // wasn't usable, which is not the same as the child misreading. Ask for
    // it again instead of marking it wrong, up to a small cap so a silent
    // child still moves on.
    if (!correct &&
        _unheardCount < _maxUnheardRetries &&
        PassageWordChecker.isUnintelligible(spoken)) {
      debugPrint('[BeatYourScore] unusable recording, asking again '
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
        // First miss: spell it out sound by sound (w - a - s), never the
        // whole word — blending it is still the child's job.
        setState(() => _attemptStage = 1);
        _playSoundOutHint();
      }
    } else {
      if (correct) {
        _finalizeWord(mastery: _Mastery.assisted, spoken: spoken);
      } else {
        setState(() => _showReveal = true);
        _playWholeWord();
        // Hold long enough for the spoken word to finish before moving on.
        final hold = _bankPassage?.wordAt(_currentWordIndex)?.hasWordAudio ??
            false
            ? const Duration(milliseconds: 2200)
            : const Duration(milliseconds: 1200);
        Future.delayed(hold, () {
          if (!mounted) return;
          _finalizeWord(mastery: _Mastery.revealed, spoken: spoken);
        });
      }
    }
  }

  /// First miss: play the word's sounds in order — w, a, s — from the shared
  /// phoneme bank, without ever saying the whole word. The child still has to
  /// blend it, which is the skill being practised.
  Future<void> _playSoundOutHint() async {
    final target = _currentTargetWord;
    final word = _bankPassage?.wordAt(_currentWordIndex);

    // The curated breakdown always wins. Only when a word has none do we
    // fall back to mapping its letters onto the shared phoneme recordings —
    // see LetterSounds for why that ordering matters.
    var sounds = word?.sounds ?? const <WordSound>[];
    if (sounds.isEmpty) {
      sounds = LetterSounds.forWord(target, await ActivityService.fetchPhonemes());
    }

    if (sounds.isEmpty) {
      debugPrint('[BeatYourScore] no sounds available for "$target" — '
          'text hint only');
      return;
    }

    final atIndex = _currentWordIndex;
    await WordAudioService.soundOut(
      // audioUrl omitted on purpose: soundOut would otherwise finish by
      // saying the whole word, which is the NEXT stage's job.
      BankWord(
        wordId: word?.wordId ?? '',
        text: target,
        skillTag: '',
        sounds: sounds,
      ),
      shouldContinue: () =>
      mounted &&
          _currentWordIndex == atIndex &&
          _attemptStage == 1 &&
          !_showFeedback,
    );
  }

  /// Second miss: say the whole word, then the flow moves on.
  Future<void> _playWholeWord() async {
    final word = _bankPassage?.wordAt(_currentWordIndex);
    if (word == null || !word.hasWordAudio) {
      debugPrint('[BeatYourScore] no recording for "$_currentTargetWord" — '
          'showing it only');
      return;
    }
    await WordAudioService.play(word.audioUrl);
  }

  void _finalizeWord({required _Mastery mastery, required String spoken}) {
    final target = _currentTargetWord;
    final word = _bankPassage?.wordAt(_currentWordIndex);
    final responseTimeMs = _wordShownAt == null
        ? 0
        : DateTime.now().difference(_wordShownAt!).inMilliseconds;
    final independent = mastery == _Mastery.independent;
    final masteryTag = switch (mastery) {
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
      // The skill being practised is reading a passage fluently. Which
      // passage it was lives in `word_id` (and the word in `target_text`).
      skillTag: SkillTags.readingFluency,
      targetText: target,
      wasCorrect: independent,
      selectedAnswer:
      'r$_readNumber:$masteryTag:${spoken.isEmpty ? "(no answer)" : spoken}',
      responseTimeMs: responseTimeMs,
      wordId: _passageWordId,
    );

    if (independent) {
      _independentCount++;
    } else if (!_currentMissed.contains(target)) {
      // Anything that needed a hint or a reveal is one to practise again.
      _currentMissed.add(target);
    }

    setState(() {
      _showReveal = false;
      _showFeedback = true;
    });

    Future.delayed(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      final words = _passage!.words;
      if (_currentWordIndex >= words.length - 1) {
        _finishRead();
      } else {
        setState(() => _currentWordIndex++);
        _showNextWord();
      }
    });
  }

  String _skillTagForWord(BankWord? word) {
    if (word == null || word.skillTag.isEmpty) {
      return SkillTags.multisyllabicDecode;
    }

    return word.skillTag;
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
            colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A), Color(0xFFFFF7ED)],
          ),
        ),
        child: SafeArea(
          child: switch (_phase) {
            _Phase.loading => const Center(
              child: CircularProgressIndicator(color: Color(0xFFD97706)),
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
              child: Icon(Icons.arrow_back, color: Color(0xFFD97706)),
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
        _buildHeader('Beat Your Score'),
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
                      'Read the passage to help her find her way home!',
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
                    stopAssets: const [_girlAsset, _girlAsset, _girlAsset],
                    travelerLabel: 'You',
                    destinationAsset: _homeAsset,
                    destinationLabel: 'Home',
                    destinationReachedLabel: "She's home safe!",
                    destinationWidth: 108,
                    destinationHeight: 108,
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
    if (_celebrating) {
      return Column(
        children: [
          _buildHeader('Level $_selectedLevel'),
          Expanded(
            child: Center(
              child: PassageFreedAnimation(
                characterAsset: _girlAsset,
                destinationAsset: _homeAsset,
                travelerAsset: warriorAsset,
                onFinished: _onCelebrationFinished,
              ),
            ),
          ),
        ],
      );
    }

    if (_showRead2Prompt) {
      return Column(
        children: [
          _buildHeader('Level $_selectedLevel'),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildArrivedAtHome(),
                    const SizedBox(height: 16),
                    Text('You got her home!',
                        style: gameFont(size: 22, weight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      '$_read1Accuracy% accuracy on your own',
                      style: gameFont(size: 16, weight: FontWeight.w700, color: const Color(0xFFD97706)),
                    ),
                    const SizedBox(height: 10),
                    if (_passed) ...[
                      Text(
                        _unlockedLevel > _selectedLevel!
                            ? 'Level ${_selectedLevel! + 1} unlocked!'
                            : (_selectedLevel! >= ActivityService.maxLevel
                            ? 'You finished every level!'
                            : 'Great reading! A few more strong reads will unlock Level ${_selectedLevel! + 1}.'),
                        textAlign: TextAlign.center,
                        style: gameFont(
                            size: 16,
                            weight: FontWeight.w700,
                            color: const Color(0xFF059669)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Want to read it again to beat your score?',
                        textAlign: TextAlign.center,
                        style: gameFont(size: 15, color: const Color(0xFF6B7280)),
                      ),
                    ] else ...[
                      // Didn't reach 95% — show exactly which words to work on
                      // and invite a second attempt, which can still unlock.
                      _buildMissedWords(_read1Missed),
                      const SizedBox(height: 10),
                      Text(
                        _read1Missed.isEmpty
                            ? 'Read it once more to reach 95%!'
                            : 'Try those words again — reach 95% and you unlock the next level!',
                        textAlign: TextAlign.center,
                        style: gameFont(size: 15, color: const Color(0xFF6B7280))
                            .copyWith(height: 1.4),
                      ),
                    ],
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _startRead2,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 28, vertical: 14),
                      ),
                      child: Text(_passed ? 'Read Again' : 'Try Again',
                          style: gameFont(
                              size: 16,
                              weight: FontWeight.w700,
                              color: Colors.white)),
                    ),
                    if (_passed) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => setState(() {
                          _showRead2Prompt = false;
                          _phase = _Phase.levelDone;
                          _showSuccessModal = true;
                        }),
                        child: Text('Done for now',
                            style: gameFont(
                                size: 15, color: const Color(0xFF6B7280))),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    final passage = _passage!;
    final words = passage.words;

    return Column(
      children: [
        _buildHeader('Level $_selectedLevel · Read $_readNumber'),
        const SizedBox(height: 10),
        _buildFlowerTrail(words.length),
        const SizedBox(height: 10),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildCharacterPortrait(),
                    const SizedBox(height: 16),
                    Container(
                      padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: _buildPassageText(words),
                    ),
                    const SizedBox(height: 18),
                    if (_showReveal) _buildRevealCaption(),
                    if (_slowAnalyze) _buildSlowAnalyzeCaption(),
                    if (_showUnheard && !_showReveal) _buildUnheardCaption(),
                    if (_attemptStage == 1 && !_showReveal && !_showUnheard)
                      _buildHintCaption(),
                    const SizedBox(height: 8),
                    if (!_showFeedback && !_showReveal) _buildMicButton(),
                    if (_showFeedback) _buildWordFeedback(),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Lists the words the child didn't get on their own, so they know
  /// exactly what to practise on the next attempt.
  Widget _buildMissedWords(List<String> missed) {
    if (missed.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        Text(
          missed.length == 1
              ? 'Practise this word:'
              : 'Practise these ${missed.length} words:',
          style: gameFont(
              size: 14,
              weight: FontWeight.w700,
              color: const Color(0xFFB45309)),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: missed
              .map(
                (w) => Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(10),
                border:
                Border.all(color: const Color(0xFFF59E0B), width: 2),
              ),
              child: Text(
                w,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF92400E),
                ),
              ),
            ),
          )
              .toList(),
        ),
      ],
    );
  }

  /// The house with both the rescuer and the girl standing in front of
  /// it — used wherever the story needs to show they made it home
  /// together, not just the house alone.
  Widget _buildArrivedAtHome({double homeSize = 170}) {
    return SizedBox(
      width: homeSize,
      height: homeSize + homeSize * 0.22,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            top: 0,
            child: SizedBox(
              width: homeSize,
              height: homeSize,
              child: const Image(
                image: AssetImage(_homeAsset),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: homeSize * 0.14,
            child: SizedBox(
              width: homeSize * 0.22,
              height: homeSize * 0.29,
              child: const Image(
                image: AssetImage(warriorAsset),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            right: homeSize * 0.16,
            child: SizedBox(
              width: homeSize * 0.22,
              height: homeSize * 0.29,
              child: const Image(
                image: AssetImage(_girlAsset),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Shows the rescuer alongside the girl throughout the reading session —
  /// the "help" is visibly present the whole time, not just implied.
  Widget _buildCharacterPortrait() {
    return AnimatedScale(
      scale: _showFeedback ? 1.08 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: 48,
            height: 66,
            child: Image(
              image: AssetImage(warriorAsset),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),
          ),
          SizedBox(width: 10),
          SizedBox(
            width: 48,
            height: 66,
            child: Image(
              image: AssetImage(_girlAsset),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowerTrail(int wordCount) {
    return SizedBox(
      height: 26,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: List.generate(wordCount, (i) {
            final bloomed = i < _currentWordIndex ||
                (i == _currentWordIndex && _showFeedback);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: SizedBox(
                width: 18,
                height: 20,
                child: Image(
                  image: AssetImage(
                      bloomed ? _flowerOpenAsset : _flowerClosedAsset),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildPassageText(List<String> words) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 10,
      children: List.generate(words.length, (i) {
        final isCurrent = i == _currentWordIndex;
        final isDone = i < _currentWordIndex;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(
              horizontal: isCurrent ? 10 : 3, vertical: isCurrent ? 4 : 2),
          decoration: isCurrent
              ? BoxDecoration(
            color: const Color(0xFFFEF3C7),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFF59E0B), width: 2),
          )
              : null,
          child: Text(
            words[i],
            style: TextStyle(
              fontSize: 22,
              fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
              color: isDone ? const Color(0xFFB4A08A) : const Color(0xFF1E1B4B),
            ),
          ),
        );
      }),
    );
  }

  /// Shown when the recording came back unusable. Deliberately blames the
  /// microphone, not the child — they may well have read it perfectly.
  /// Shown when the first word of a session is waiting on the speech server
  /// waking up, so a long pause reads as "nearly ready" and not as a freeze.
  Widget _buildSlowAnalyzeCaption() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Text('Just waking up the listener…',
              style: gameFont(
                  size: 14,
                  weight: FontWeight.w700,
                  color: const Color(0xFF6B7280))),
          const SizedBox(height: 2),
          Text('This only takes a moment the first time',
              style: gameFont(size: 12, color: const Color(0xFF9CA3AF))),
        ],
      ),
    );
  }

  Widget _buildUnheardCaption() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
    final chunks = GraphemeChunker.chunk(_currentTargetWord);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Text(
            'Sound it out:',
            style: gameFont(size: 13, weight: FontWeight.w600, color: const Color(0xFFB45309)),
          ),
          const SizedBox(height: 4),
          Text(
            chunks.join(' - '),
            style: gameFont(size: 18, weight: FontWeight.w800, color: const Color(0xFF92400E)),
          ),
        ],
      ),
    );
  }

  Widget _buildRevealCaption() {
    final chunks = GraphemeChunker.chunk(_currentTargetWord);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Text(
            "That's a tricky one! It's:",
            style: gameFont(size: 14, weight: FontWeight.w700, color: const Color(0xFF6B7280)),
          ),
          const SizedBox(height: 4),
          Text(
            chunks.join(' - '),
            style: gameFont(size: 18, weight: FontWeight.w800, color: const Color(0xFF92400E)),
          ),
        ],
      ),
    );
  }

  Widget _buildMicButton() {
    return GestureDetector(
      onTap: _analyzing ? null : _handleMicTap,
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _listening ? const Color(0xFFEF4444) : const Color(0xFFD97706),
          boxShadow: [
            BoxShadow(
              color: (_listening ? const Color(0xFFEF4444) : const Color(0xFFD97706))
                  .withValues(alpha: 0.35 + (_soundLevel / 30).clamp(0.0, 0.35)),
              blurRadius: 16 + _soundLevel,
              spreadRadius: 2,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: _analyzing
            ? const SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
              strokeWidth: 3, color: Colors.white),
        )
            : Icon(
          _listening ? Icons.stop : Icons.mic,
          color: Colors.white,
          size: 32,
        ),
      ),
    );
  }

  /// Always positive — a flower blooms no matter which mastery tier the
  /// word landed in, per the design doc's "never a hard fail" rule.
  /// Accuracy itself is only shown at the end (level-complete screen), not
  /// per word, so it doesn't distract from reading.
  Widget _buildWordFeedback() {
    return Column(
      children: [
        const Icon(Icons.local_florist, color: Color(0xFFD97706), size: 32),
        const SizedBox(height: 4),
        Text('A step closer!', style: gameFont(size: 15, weight: FontWeight.w700)),
      ],
    );
  }

  Widget _buildLevelDone() {
    final accuracyDiff = _read2Accuracy - _read1Accuracy;
    final wcpmDiff = _read2Wcpm - _read1Wcpm;
    final comparison = accuracyDiff > 0
        ? 'Your accuracy went from $_read1Accuracy% to $_read2Accuracy% — nice work!'
        : wcpmDiff > 2
        ? 'You read a little quicker this time!'
        : 'Great focus on both reads!';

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
                        _buildArrivedAtHome(homeSize: 160),
                        const SizedBox(height: 16),
                        Text('$_read1Accuracy% on your first read',
                            style: gameFont(size: 22, weight: FontWeight.w700)),
                        if (_readNumber >= 2) ...[
                          const SizedBox(height: 4),
                          Text('$_read2Accuracy% on your second read',
                              style: gameFont(
                                  size: 15, color: const Color(0xFF9CA3AF))),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          _readNumber >= 2 ? comparison : 'Great reading!',
                          textAlign: TextAlign.center,
                          style: gameFont(size: 15, color: const Color(0xFF6B7280)),
                        ),
                        if (_passed) ...[
                          const SizedBox(height: 12),
                          Text(
                            _unlockedLevel > _selectedLevel!
                                ? 'Level ${_selectedLevel! + 1} unlocked!'
                                : (_selectedLevel! >= ActivityService.maxLevel
                                ? 'You finished every level!'
                                : 'Great reading! A few more strong reads will unlock Level ${_selectedLevel! + 1}.'),
                            textAlign: TextAlign.center,
                            style: gameFont(
                                size: 17,
                                weight: FontWeight.w700,
                                color: const Color(0xFF059669)),
                          ),
                        ] else ...[
                          const SizedBox(height: 14),
                          _buildMissedWords(
                              _readNumber >= 2 ? _read2Missed : _read1Missed),
                          const SizedBox(height: 12),
                          Text(
                            'Read a passage with 95% accuracy to unlock the next level.',
                            textAlign: TextAlign.center,
                            style: gameFont(size: 14, color: const Color(0xFF9CA3AF))
                                .copyWith(height: 1.4),
                          ),
                        ],
                        const SizedBox(height: 28),
                        ElevatedButton(
                          onPressed: () => _startLevel(_selectedLevel!),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD97706),
                          ),
                          child: Text('Next Passage',
                              style: gameFont(size: 16, weight: FontWeight.w700, color: Colors.white)),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => setState(() {
                            _selectedLevel = null;
                            _phase = _Phase.levelSelect;
                            context.read<CompanionController>().updateScreenContext({
                              'screen': 'beat-your_score_level_select', // change per game
                              'description': 'Child is choosing a level, no round started yet.',
                            });
                          }),
                          child: Text('Back to Levels',
                              style: gameFont(size: 15, color: const Color(0xFF6B7280))),
                        ),
                        const SizedBox(height: 24),
                        ActivityResultReport(
                          key: ValueKey(_sessionId),
                          sessionId: _sessionId,
                          activityName: 'Beat Your Score',
                          levelNumber: _selectedLevel,
                          accuracyPercent: _readNumber >= 2 ? _read2Accuracy : _read1Accuracy,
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
          title: 'Passage Complete!',
          message:
          'Read 1: $_read1Accuracy% independent accuracy. $comparison',
          pointsEarned: _read1IndependentCount * 10,
          onClose: () {
            setState(() {
              _showSuccessModal = false;
            });
          },
        ),
      ],
    );
  }
}
