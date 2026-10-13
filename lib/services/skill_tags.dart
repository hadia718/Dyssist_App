// lib/services/skill_tags.dart

class SkillDomains {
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

class SkillTagInfo {
  final String tag;
  final String displayName;
  final String domain;

  const SkillTagInfo({
    required this.tag,
    required this.displayName,
    required this.domain,
  });
}

class SkillTags {
  // 1. Phonology & Phonics
  static const String phonemeIsolation = 'phoneme_isolation';
  static const String phonemeSegmentation = 'phoneme_segmentation';
  static const String phonemeBlending = 'phoneme_blending';
  static const String digraphSh = 'digraph_sh';
  static const String digraphTh = 'digraph_th';
  static const String digraphCh = 'digraph_ch';
  static const String digraphWh = 'digraph_wh';
  static const String blendBl = 'blend_bl';
  static const String blendTr = 'blend_tr';
  static const String rhymeAt = 'rhyme_at';
  static const String rhymeOg = 'rhyme_og';
  static const String rhymeIp = 'rhyme_ip';
  static const String rhymeEn = 'rhyme_en';
  static const String rhymeUn = 'rhyme_un';
  static const String vowelTeamOo = 'vowel_team_oo';
  static const String vowelTeamAy = 'vowel_team_ay';
  static const String chunkIngEnding = 'chunk_ing_ending';

  // 2. Decoding & CVC
  static const String cvcShortA = 'cvc_short_a';
  static const String cvcShortE = 'cvc_short_e';
  static const String cvcShortI = 'cvc_short_i';
  static const String cvcShortO = 'cvc_short_o';
  static const String cvcShortU = 'cvc_short_u';
  static const String cvcFullSupport = 'cvc_full_support';
  static const String multisyllabicDecode = 'multisyllabic_decode';
  static const String decodingSingleSyllable = 'decoding_single_syllable';

  // 3. Vocabulary & Categories (Word Vines)
  static const String categoryFruit = 'category_fruit';
  static const String categoryAnimal = 'category_animal';
  static const String categoryVehicle = 'category_vehicle';
  static const String categoryClothing = 'category_clothing';
  static const String morphologyCompound = 'morphology_compound';
  static const String morphologyPrefix = 'morphology_prefix';
  static const String morphologySuffix = 'morphology_suffix';

  // 4. Comprehension & Cloze (Fill the Blank)
  static const String clozeContext = 'cloze_context';
  static const String clozeSemantic = 'cloze_semantic';
  static const String clozeTense = 'cloze_tense';
  static const String sentenceSlot = 'sentence_slot';

  // 5. Sight Words
  static const String sightWordRecognition = 'sight_word_recognition';
  static const String sightWordReversal = 'sight_word_reversal';

  // 6. Spelling & Handwriting
  static const String soundBasedWriting = 'sound_based_word_writing';
  static const String letterFormation = 'letter_formation';

  // 7. RAN / Pattern Detective
  static const String ranPatternDetection = 'ran_pattern_detection';
  static const String patternWordMatching = 'pattern_word_matching';

  // Registry Mapping for Parent Dashboard & AI Explanations
  static final Map<String, SkillTagInfo> registry = {
    phonemeIsolation: SkillTagInfo(tag: phonemeIsolation, displayName: 'Sound Isolation', domain: SkillDomains.phonology),
    phonemeSegmentation: SkillTagInfo(tag: phonemeSegmentation, displayName: 'Sound Segmentation', domain: SkillDomains.phonology),
    phonemeBlending: SkillTagInfo(tag: phonemeBlending, displayName: 'Sound Blending', domain: SkillDomains.phonology),
    digraphSh: SkillTagInfo(tag: digraphSh, displayName: '"sh" Digraph', domain: SkillDomains.phonics),
    digraphTh: SkillTagInfo(tag: digraphTh, displayName: '"th" Digraph', domain: SkillDomains.phonics),
    digraphCh: SkillTagInfo(tag: digraphCh, displayName: '"ch" Digraph', domain: SkillDomains.phonics),
    cvcShortA: SkillTagInfo(tag: cvcShortA, displayName: 'Short "A" CVC Words', domain: SkillDomains.decoding),
    multisyllabicDecode: SkillTagInfo(tag: multisyllabicDecode, displayName: 'Multisyllabic Words', domain: SkillDomains.decoding),
    categoryFruit: SkillTagInfo(tag: categoryFruit, displayName: 'Fruit Categorization', domain: SkillDomains.vocabulary),
    categoryAnimal: SkillTagInfo(tag: categoryAnimal, displayName: 'Animal Categorization', domain: SkillDomains.vocabulary),
    categoryVehicle: SkillTagInfo(tag: categoryVehicle, displayName: 'Vehicle Categorization', domain: SkillDomains.vocabulary),
    categoryClothing: SkillTagInfo(tag: categoryClothing, displayName: 'Clothing Categorization', domain: SkillDomains.vocabulary),
    clozeContext: SkillTagInfo(tag: clozeContext, displayName: 'Contextual Fill-in-Blank', domain: SkillDomains.comprehension),
    sightWordRecognition: SkillTagInfo(tag: sightWordRecognition, displayName: 'Sight Words', domain: SkillDomains.sightWords),
    soundBasedWriting: SkillTagInfo(tag: soundBasedWriting, displayName: 'Sound-to-Spelling', domain: SkillDomains.spelling),
    letterFormation: SkillTagInfo(tag: letterFormation, displayName: 'Letter Trace & Handwriting', domain: SkillDomains.handwriting),
    ranPatternDetection: SkillTagInfo(tag: ranPatternDetection, displayName: 'Pattern Detection (RAN)', domain: SkillDomains.ran),
    digraphWh: SkillTagInfo(tag: digraphWh, displayName: '"wh" Digraph', domain: SkillDomains.phonics),
    blendBl: SkillTagInfo(tag: blendBl, displayName: '"bl" Blend', domain: SkillDomains.phonics),
    blendTr: SkillTagInfo(tag: blendTr, displayName: '"tr" Blend', domain: SkillDomains.phonics),
    rhymeAt: SkillTagInfo(tag: rhymeAt, displayName: '"-at" Rhyming Family', domain: SkillDomains.phonology),
    rhymeOg: SkillTagInfo(tag: rhymeOg, displayName: '"-og" Rhyming Family', domain: SkillDomains.phonology),
    rhymeIp: SkillTagInfo(tag: rhymeIp, displayName: '"-ip" Rhyming Family', domain: SkillDomains.phonology),
    rhymeEn: SkillTagInfo(tag: rhymeEn, displayName: '"-en" Rhyming Family', domain: SkillDomains.phonology),
    rhymeUn: SkillTagInfo(tag: rhymeUn, displayName: '"-un" Rhyming Family', domain: SkillDomains.phonology),
    cvcShortE: SkillTagInfo(tag: cvcShortE, displayName: 'Short "E" CVC Words', domain: SkillDomains.decoding),
    cvcShortI: SkillTagInfo(tag: cvcShortI, displayName: 'Short "I" CVC Words', domain: SkillDomains.decoding),
    cvcShortO: SkillTagInfo(tag: cvcShortO, displayName: 'Short "O" CVC Words', domain: SkillDomains.decoding),
    cvcShortU: SkillTagInfo(tag: cvcShortU, displayName: 'Short "U" CVC Words', domain: SkillDomains.decoding),
    cvcFullSupport: SkillTagInfo(tag: cvcFullSupport, displayName: 'CVC Words (Full Support)', domain: SkillDomains.decoding),
    decodingSingleSyllable: SkillTagInfo(tag: decodingSingleSyllable, displayName: 'Single-Syllable Decoding', domain: SkillDomains.decoding),
    morphologyCompound: SkillTagInfo(tag: morphologyCompound, displayName: 'Compound Words', domain: SkillDomains.vocabulary),
    morphologyPrefix: SkillTagInfo(tag: morphologyPrefix, displayName: 'Prefixes', domain: SkillDomains.vocabulary),
    morphologySuffix: SkillTagInfo(tag: morphologySuffix, displayName: 'Suffixes', domain: SkillDomains.vocabulary),
    clozeSemantic: SkillTagInfo(tag: clozeSemantic, displayName: 'Semantic Fill-in-Blank', domain: SkillDomains.comprehension),
    clozeTense: SkillTagInfo(tag: clozeTense, displayName: 'Verb Tense Fill-in-Blank', domain: SkillDomains.comprehension),
    sentenceSlot: SkillTagInfo(tag: sentenceSlot, displayName: 'Sentence Slot Completion', domain: SkillDomains.comprehension),
    sightWordReversal: SkillTagInfo(tag: sightWordReversal, displayName: 'Sight Word Reversals (b/d, was/saw)', domain: SkillDomains.sightWords),
    vowelTeamOo: SkillTagInfo(tag: vowelTeamOo, displayName: '"oo" Vowel Team', domain: SkillDomains.phonics),
    vowelTeamAy: SkillTagInfo(tag: vowelTeamAy, displayName: '"ay" Vowel Team', domain: SkillDomains.phonics),
    chunkIngEnding: SkillTagInfo(tag: chunkIngEnding, displayName: '"ing" Ending', domain: SkillDomains.phonics),
    patternWordMatching: SkillTagInfo(tag: patternWordMatching, displayName: 'Word Matching (RAN)', domain: SkillDomains.ran),
  };

  static String getDisplayName(String tag) {
    return registry[tag]?.displayName ?? tag.replaceAll('_', ' ');
  }
}