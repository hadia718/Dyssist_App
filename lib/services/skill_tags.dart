// lib/services/skill_tags.dart
//
// The controlled vocabulary for `activity_attempts.skill_tag`, and the one
// place the performance bands ("struggling", "mastered") are defined.
//
// Both Adaptive Difficulty and the Recommendation Engine import this file,
// and the Python backend mirrors it in ran_api/recommendation.py. If a tag,
// a window or a threshold changes, it changes here first and in the
// matching SQL registry (supabase_scripts/recommendation_engine_migration.sql).
//
// Why this exists: before it, `skill_tag` was free text and had drifted into
// four different kinds of value — real skills ('counting'), content ids
// ('compound_butterfly', a passage UUID), events ('book_completed') and
// empty strings. Ranking "weakest skill" over that would have told a parent
// their child is weak at a UUID.
//
// ── The two granularities ────────────────────────────────────────────────
//   tag     — everything the maths keys off. Never shown to a parent raw.
//   domain  — grouping for headline copy ("phonics", "writing").
//
// ── Naming rule ──────────────────────────────────────────────────────────
//   <domain-ish>_<skill>, lowercase snake_case, naming a *teachable skill*.
//   Never a word, a passage, a level or an event.
//     decoding_digraph_sh  ✓
//     compound_butterfly   ✗  (that's a word — use morphologyCompound and
//                              let the word live in `target_text`)

/// One entry in the skill registry, mirroring a row of the `skill_tags` table.
class SkillTag {
  /// The stored value. This is what goes in `activity_attempts.skill_tag`.
  final String tag;

  /// Parent-facing wording. The only form a parent ever sees.
  final String displayName;

  /// Coarse grouping, used for summary copy — never for the maths.
  final String domain;

  const SkillTag(this.tag, this.displayName, this.domain);
}

/// Performance bands and windows. Shared by both features and the backend.
///
/// These are deliberately separate from [ActivityService.passPercent], which
/// decides whether a single *session* unlocked the next level. A game may
/// apply a stricter pass rule of its own (Monster Names does); that must
/// never change what "struggling" means, or the same 78% would read as a
/// fail on the child's map and as "doing fine" on the parent's dashboard.
class SkillBands {
  SkillBands._();

  /// Below this, a skill is eligible to be recommended for practice.
  static const int strugglingBelow = 60;

  /// At or above this, a skill drops out of the recommendation pool.
  static const int masteredAtOrAbove = 85;

  /// Fewer attempts than this and we say nothing at all about the skill —
  /// it is never "weak" and never "mastered".
  static const int minAttempts = 8;

  /// How many recent attempts a skill accuracy is computed over.
  static const int skillWindow = 20;

  /// How many recent completed sessions a level accuracy is computed over.
  static const int levelWindow = 5;

  /// The machine-readable window label stored in `child_recommendations.metrics`
  /// and echoed by the API, so a popup can always say "out of what".
  static const String skillWindowLabel = 'last_20_attempts';

  /// Plain-English form of the window, for parent-facing text.
  static const String skillWindowPhrase = 'their last 20 tries at this skill';

  static const String bandStruggling = 'struggling';
  static const String bandDeveloping = 'developing';
  static const String bandMastered = 'mastered';
  static const String bandNoData = 'insufficient_data';

  /// Which band an accuracy falls in. [attemptsCounted] matters: too little
  /// evidence is its own answer, not a low score.
  static String bandFor(int accuracyPercent, int attemptsCounted) {
    if (attemptsCounted < minAttempts) return bandNoData;
    if (accuracyPercent < strugglingBelow) return bandStruggling;
    if (accuracyPercent >= masteredAtOrAbove) return bandMastered;
    return bandDeveloping;
  }
}

/// The registry. Games pass one of these constants; nothing writes a bare
/// string literal into `skill_tag` any more.
class SkillTags {
  SkillTags._();

  // ── Game-level tags used by the GitHub game screens ───────────────
  // Older, finer-grained names some games still pass. They are not in the
  // registry; canonicalize() maps them onto registry tags when saved.
  static const String blendBl                = 'blend_bl';
  static const String blendTr                = 'blend_tr';
  static const String categoryAnimal         = 'category_animal';
  static const String categoryClothing       = 'category_clothing';
  static const String categoryFruit          = 'category_fruit';
  static const String categoryVehicle        = 'category_vehicle';
  static const String clozeContext           = 'cloze_context';
  static const String clozeSemantic          = 'cloze_semantic';
  static const String clozeTense             = 'cloze_tense';
  static const String cvcFullSupport         = 'cvc_full_support';
  static const String cvcShortA              = 'cvc_short_a';
  static const String cvcShortE              = 'cvc_short_e';
  static const String cvcShortI              = 'cvc_short_i';
  static const String cvcShortO              = 'cvc_short_o';
  static const String cvcShortU              = 'cvc_short_u';
  static const String decodingSingleSyllable = 'decoding_single_syllable';
  static const String digraphCh              = 'digraph_ch';
  static const String digraphSh              = 'digraph_sh';
  static const String digraphTh              = 'digraph_th';
  static const String digraphWh              = 'digraph_wh';
  static const String letterFormation        = 'letter_formation';
  static const String multisyllabicDecode    = 'multisyllabic_decode';
  static const String phonemeBlending        = 'phoneme_blending';
  static const String phonemeIsolation       = 'phoneme_isolation';
  static const String phonemeSegmentation    = 'phoneme_segmentation';
  static const String ranPatternDetection    = 'ran_pattern_detection';
  static const String rhymeAt                = 'rhyme_at';
  static const String rhymeEn                = 'rhyme_en';
  static const String rhymeIp                = 'rhyme_ip';
  static const String rhymeOg                = 'rhyme_og';
  static const String rhymeUn                = 'rhyme_un';
  static const String sentenceSlot           = 'sentence_slot';
  static const String sightWordRecognition   = 'sight_word_recognition';
  static const String soundBasedWriting      = 'sound_based_word_writing';
  static const String vowelTeamOo            = 'vowel_team_oo';
  static const String vowelTeamAy            = 'vowel_team_ay';
  static const String chunkIngEnding         = 'chunk_ing';
  static const String patternWordMatching    = 'pattern_word_matching';

  // ── Phonological awareness ──────────────────────────────────────────
  static const String paSoundCounting = 'pa_sound_counting';
  static const String paSoundIsolation = 'pa_sound_isolation';
  static const String paSoundDeletion = 'pa_sound_deletion';
  static const String paSoundSubstitution = 'pa_sound_substitution';
  static const String paBlending = 'pa_blending';
  static const String paRhyme = 'pa_rhyme';
  static const String paSegmentation = 'pa_segmentation';

  // ── Reading / decoding ──────────────────────────────────────────────
  static const String decodingCvc = 'decoding_cvc';
  static const String decodingBlend = 'decoding_blend';
  static const String decodingChunk = 'decoding_chunk';
  static const String decodingDigraphSh = 'decoding_digraph_sh';
  static const String decodingDigraphCh = 'decoding_digraph_ch';
  static const String decodingDigraphTh = 'decoding_digraph_th';
  static const String decodingDigraphWh = 'decoding_digraph_wh';
  static const String decodingDigraphCk = 'decoding_digraph_ck';
  static const String decodingDigraphNg = 'decoding_digraph_ng';
  static const String decodingLongVowel = 'decoding_long_vowel';
  static const String decodingSyllables = 'decoding_syllables';
  static const String readingFluency = 'reading_fluency';
  static const String orthographicWordMatching = 'orthographic_word_matching';

  // ── Spelling / encoding ─────────────────────────────────────────────
  static const String spellingSoundToLetter = 'spelling_sound_to_letter';
  static const String spellingPattern = 'spelling_pattern';

  // ── Morphology ──────────────────────────────────────────────────────
  static const String morphologyCompound = 'morphology_compound';
  static const String morphologyPrefix = 'morphology_prefix';
  static const String morphologySuffix = 'morphology_suffix';
  static const String morphologyStackedAffix = 'morphology_stacked_affix';

  // ── Sight words ─────────────────────────────────────────────────────
  static const String sightWordRecall = 'sight_word_recall';
  static const String sightWordReversal = 'sight_word_reversal';
  static const String sightWordLetterSwap = 'sight_word_letter_swap';
  static const String sightWordSimilarShape = 'sight_word_similar_shape';

  // ── Handwriting ─────────────────────────────────────────────────────
  static const String handwritingCapitalFormation =
      'handwriting_capital_formation';
  static const String handwritingLowercaseFormation =
      'handwriting_lowercase_formation';
  static const String handwritingTrickyPair = 'handwriting_tricky_pair';
  static const String handwritingHarderLetter = 'handwriting_harder_letter';
  static const String handwritingJoining = 'handwriting_joining';
  static const String handwritingWordWriting = 'handwriting_word_writing';
  static const String handwritingSentenceWriting =
      'handwriting_sentence_writing';

  // ── Comprehension & vocabulary ──────────────────────────────────────
  static const String comprehensionCloze = 'comprehension_cloze';
  static const String comprehensionOddOneOut = 'comprehension_odd_one_out';
  static const String vocabCategorySort = 'vocab_category_sort';
  static const String vocabWordWeb = 'vocab_word_web';

  /// Domains, for grouping in summary copy only.
  static const String domainPhonological = 'phonological_awareness';
  static const String domainDecoding = 'reading_decoding';
  static const String domainSpelling = 'spelling_encoding';
  static const String domainMorphology = 'morphology';
  static const String domainSightWord = 'sight_word_recognition';
  static const String domainHandwriting = 'handwriting';
  static const String domainComprehension = 'comprehension';
  static const String domainVocabulary = 'vocabulary';

  /// Every registered skill, keyed by tag. Mirrors the `skill_tags` table.
  static const Map<String, SkillTag> registry = {
    paSoundCounting: SkillTag(
        paSoundCounting, 'counting the sounds in a word', domainPhonological),
    paSoundIsolation: SkillTag(
        paSoundIsolation, 'hearing the first and last sound', domainPhonological),
    paSoundDeletion: SkillTag(
        paSoundDeletion, 'taking a sound out of a word', domainPhonological),
    paSoundSubstitution: SkillTag(paSoundSubstitution,
        'swapping one sound for another', domainPhonological),
    paBlending:
        SkillTag(paBlending, 'blending sounds into a word', domainPhonological),
    paRhyme: SkillTag(paRhyme, 'rhyming words', domainPhonological),
    paSegmentation: SkillTag(paSegmentation, 'segmenting a word into sounds', domainPhonological),

    decodingCvc:
        SkillTag(decodingCvc, 'three-sound words like "cat"', domainDecoding),
    decodingBlend: SkillTag(
        decodingBlend, 'letter blends like "bl" and "st"', domainDecoding),
    decodingChunk: SkillTag(
        decodingChunk, 'spotting chunks inside a word', domainDecoding),
    decodingDigraphSh:
        SkillTag(decodingDigraphSh, "the 'sh' sound", domainDecoding),
    decodingDigraphCh:
        SkillTag(decodingDigraphCh, "the 'ch' sound", domainDecoding),
    decodingDigraphTh:
        SkillTag(decodingDigraphTh, "the 'th' sound", domainDecoding),
    decodingDigraphWh:
        SkillTag(decodingDigraphWh, "the 'wh' sound", domainDecoding),
    decodingDigraphCk:
        SkillTag(decodingDigraphCk, "the 'ck' sound", domainDecoding),
    decodingDigraphNg:
        SkillTag(decodingDigraphNg, "the 'ng' sound", domainDecoding),
    decodingLongVowel:
        SkillTag(decodingLongVowel, 'long vowel sounds', domainDecoding),
    decodingSyllables: SkillTag(
        decodingSyllables, 'breaking words into syllables', domainDecoding),
    readingFluency: SkillTag(readingFluency,
        'reading fluently, accurately and smoothly', 'fluency'),
    orthographicWordMatching: SkillTag(orthographicWordMatching,
        'matching the same written word across different forms', 'orthographic_processing'),

    spellingSoundToLetter: SkillTag(spellingSoundToLetter,
        'writing the letters for a sound', domainSpelling),
    spellingPattern:
        SkillTag(spellingPattern, 'common spelling patterns', domainSpelling),

    morphologyCompound: SkillTag(morphologyCompound,
        'compound words like "sunflower"', domainMorphology),
    morphologyPrefix: SkillTag(
        morphologyPrefix, 'prefixes like "un-" and "re-"', domainMorphology),
    morphologySuffix: SkillTag(morphologySuffix,
        'suffixes like "-ful" and "-less"', domainMorphology),
    morphologyStackedAffix: SkillTag(morphologyStackedAffix,
        'words with both a prefix and a suffix', domainMorphology),

    sightWordRecall: SkillTag(
        sightWordRecall, 'reading tricky words on sight', domainSightWord),
    sightWordReversal: SkillTag(
        sightWordReversal, 'letters that flip, like b and d', domainSightWord),
    sightWordLetterSwap: SkillTag(
        sightWordLetterSwap, 'letters in the wrong order', domainSightWord),
    sightWordSimilarShape: SkillTag(sightWordSimilarShape,
        'words that look alike', domainSightWord),

    handwritingCapitalFormation: SkillTag(handwritingCapitalFormation,
        'forming capital letters', domainHandwriting),
    handwritingLowercaseFormation: SkillTag(handwritingLowercaseFormation,
        'forming lowercase letters', domainHandwriting),
    handwritingTrickyPair: SkillTag(handwritingTrickyPair,
        'letter pairs that are easy to mix up', domainHandwriting),
    handwritingHarderLetter: SkillTag(handwritingHarderLetter,
        'the harder letter shapes', domainHandwriting),
    handwritingJoining:
        SkillTag(handwritingJoining, 'joining letters up', domainHandwriting),
    handwritingWordWriting:
        SkillTag(handwritingWordWriting, 'writing whole words', domainHandwriting),
    handwritingSentenceWriting: SkillTag(handwritingSentenceWriting,
        'writing whole sentences', domainHandwriting),

    comprehensionCloze: SkillTag(comprehensionCloze,
        'choosing the word that fits the sentence', domainComprehension),
    comprehensionOddOneOut: SkillTag(comprehensionOddOneOut,
        "finding the word that doesn't belong", domainComprehension),
    vocabCategorySort: SkillTag(
        vocabCategorySort, 'sorting words into groups', domainVocabulary),
    vocabWordWeb:
        SkillTag(vocabWordWeb, 'linking related words', domainVocabulary),
  };

  /// Parent-facing wording for [tag]. Falls back to a de-underscored form so
  /// an unregistered tag still renders as words rather than as a raw key —
  /// but note that unregistered tags never reach a parent, because the
  /// engine only ranks tags that are in the registry.
  /// Kept for the game screens that call the older name.
  static String getDisplayName(String tag) => displayName(tag);

  static String displayName(String? tag) {
    if (tag == null || tag.isEmpty) return 'this skill';
    final entry = registry[tag];
    if (entry != null) return entry.displayName;
    return tag.replaceAll('_', ' ');
  }

  static String? domainOf(String? tag) =>
      tag == null ? null : registry[tag]?.domain;

  static bool isRegistered(String? tag) =>
      tag != null && registry.containsKey(tag);

  // ── Canonicalisation ────────────────────────────────────────────────
  //
  // Several games derive their tag from `activity_words.skill_tag`, which
  // doubles as content-linking machinery (letter_trace keys its per-level
  // category targets off it; pattern_detective looks up 'chunk_th' rows;
  // beat_your_score carries passage ids there). Rewriting that column would
  // break those games, so instead the canonical form is applied on the way
  // *into* `activity_attempts` — see ActivityService.logAttempt — and the
  // same map is mirrored in SQL for the one-off backfill.
  //
  // Returns null for a value that is not a skill at all (a passage UUID, an
  // empty string, 'book_completed'). A null tag is simply invisible to the
  // Recommendation Engine rather than being ranked as a weakness.

  static const Map<String, String> _exactAliases = {
    // Sound Detective — the five deletion sub-types all teach one skill.
    'counting': paSoundCounting,
    'isolation': paSoundIsolation,
    'deletion': paSoundDeletion,
    'final_deletion': paSoundDeletion,
    'blend_initial_deletion': paSoundDeletion,
    'bridge_deletion_initial': paSoundDeletion,
    'bridge_deletion_final': paSoundDeletion,
    'internal_deletion': paSoundDeletion,
    'substitution': paSoundSubstitution,
    'blending': paBlending,

    // 'scan' and 'scanning' were the same thing under two names.
    'scan': decodingChunk,
    'scanning': decodingChunk,
    'structural_scan': decodingChunk,
    'word_level': decodingChunk,

    'rhyme_general': paRhyme,
    'phoneme_segmentation': paSegmentation,
    'decoding_passage_fluency': readingFluency,
    'ran_pattern_detection': orthographicWordMatching,
    'pattern_word_matching': orthographicWordMatching,
    'cvc_full_support': decodingCvc,
    'cloze_comprehension': comprehensionCloze,

    // Letter Trace categories.
    'capital_formation': handwritingCapitalFormation,
    'lowercase_formation': handwritingLowercaseFormation,
    'tricky_pair': handwritingTrickyPair,
    'harder_letter': handwritingHarderLetter,
    'joining': handwritingJoining,
    'word_writing': handwritingWordWriting,
    'word_bridge': handwritingWordWriting,
    'sentence_writing': handwritingSentenceWriting,

    // Star Catcher confusion types (also seen as 'sight_word:<type>').
    'reversal': sightWordRecall,
    'letter_swap': sightWordRecall,
    'similar_shape': sightWordRecall,
  };

  /// Digraph chunks worth measuring individually — the rest fold into the
  /// general "spotting chunks" skill, because one tag per chunk would
  /// splinter the evidence below [SkillBands.minAttempts] and make every
  /// chunk permanently "no data".
  static const Map<String, String> _chunkAliases = {
    'sh': decodingDigraphSh,
    'ch': decodingDigraphCh,
    'th': decodingDigraphTh,
    'wh': decodingDigraphWh,
    'ck': decodingDigraphCk,
    'ng': decodingDigraphNg,
  };

  /// Values that occupy the skill column but are not skills. These are
  /// dropped, not remapped.
  static const Set<String> _nonSkills = {
    'book_completed',
    'general',
    'none',
    'n/a',
  };

  static final RegExp _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  /// Normalises whatever a game produced into a registry tag, or null when
  /// the value does not describe a skill.
  ///
  /// Handles the composite forms games build at the call site:
  ///   'digraph_sh:L2'        → level suffix stripped
  ///   'sight_word:reversal'  → namespace prefix stripped
  static String? canonicalize(String? raw) {
    if (raw == null) return null;
    var v = raw.trim().toLowerCase();
    if (v.isEmpty) return null;

    // 'decoding_cvc:L2' — a level is not part of the skill's identity.
    final levelSuffix = RegExp(r':l\d+$');
    v = v.replaceFirst(levelSuffix, '');

    // 'sight_word:reversal' — namespace prefix.
    if (v.startsWith('sight_word:')) {
      v = v.substring('sight_word:'.length);
      if (v.isEmpty) return sightWordRecall;
    }

    if (v.isEmpty || _nonSkills.contains(v)) return null;
    if (_uuid.hasMatch(v)) return null;

    // Already canonical.
    if (registry.containsKey(v)) return v;

    final exact = _exactAliases[v];
    if (exact != null) return exact;

    // Prefix families. One tag per *word* ('compound_butterfly') was the
    // worst of the drift — ~15 tags where the skill is just "compound words".
    if (v.startsWith('compound_')) return morphologyCompound;
    if (v.startsWith('stacked_')) return morphologyStackedAffix;
    if (v.startsWith('prefix_')) return morphologyPrefix;
    if (v.startsWith('suffix_')) return morphologySuffix;
    if (v.startsWith('rhyme_')) return paRhyme;
    if (v.startsWith('cloze_')) return comprehensionCloze;
    if (v.startsWith('cvc')) return decodingCvc;
    if (v.startsWith('blend_')) return decodingBlend;
    if (v.startsWith('category_')) return vocabCategorySort;
    if (v.startsWith('word_web_')) return vocabWordWeb;
    if (v.startsWith('sight_word_')) return sightWordRecall;

    if (v.startsWith('chunk_')) {
      final chunk = v.substring('chunk_'.length);
      return _chunkAliases[chunk] ?? decodingChunk;
    }
    if (v.startsWith('digraph_')) {
      final chunk = v.substring('digraph_'.length);
      return _chunkAliases[chunk] ?? decodingChunk;
    }

    // Odd One Out builds '<sentence-prefix>_slot_03'.
    if (v.contains('_slot_')) return comprehensionOddOneOut;

    // Anything left is content or an event we don't recognise. Dropping it
    // is deliberate: an unknown value ranked as a weakness is exactly how a
    // parent ends up being told their child is weak at a UUID.
    return null;
  }
}

/// Coarse skill areas the game screens tag their content with. Mirrors the
/// class of the same name in the GitHub version of this file.
class SkillDomains {
  SkillDomains._();

  static const String phonology = 'phonology';
  static const String phonics = 'phonics';
  static const String decoding = 'decoding';
  static const String vocabulary = 'vocabulary';
  static const String comprehension = 'comprehension';
  static const String sightWords = 'sight_words';
  static const String spelling = 'spelling';
  static const String handwriting = 'handwriting';
  static const String ran = 'ran';

}