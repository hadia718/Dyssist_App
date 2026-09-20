// lib/services/skill_tags.dart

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

  // 2. Decoding & CVC
  static const String cvcShortA = 'cvc_short_a';
  static const String cvcShortE = 'cvc_short_e';
  static const String cvcShortI = 'cvc_short_i';
  static const String cvcShortO = 'cvc_short_o';
  static const String cvcShortU = 'cvc_short_u';
  static const String cvcFullSupport = 'cvc_full_support';
  static const String multisyllabicDecode = 'multisyllabic_decode';

  // 3. Vocabulary & Categories (Word Vines)
  static const String categoryFruit = 'category_fruit';
  static const String categoryAnimal = 'category_animal';
  static const String categoryVehicle = 'category_vehicle';
  static const String categoryClothing = 'category_clothing';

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

  // Registry Mapping for Parent Dashboard & AI Explanations
  static final Map<String, SkillTagInfo> registry = {
    phonemeIsolation: SkillTagInfo(tag: phonemeIsolation, displayName: 'Sound Isolation', domain: 'phonology'),
    phonemeSegmentation: SkillTagInfo(tag: phonemeSegmentation, displayName: 'Sound Segmentation', domain: 'phonology'),
    phonemeBlending: SkillTagInfo(tag: phonemeBlending, displayName: 'Sound Blending', domain: 'phonology'),
    digraphSh: SkillTagInfo(tag: digraphSh, displayName: '"sh" Digraph', domain: 'phonics'),
    digraphTh: SkillTagInfo(tag: digraphTh, displayName: '"th" Digraph', domain: 'phonics'),
    digraphCh: SkillTagInfo(tag: digraphCh, displayName: '"ch" Digraph', domain: 'phonics'),
    cvcShortA: SkillTagInfo(tag: cvcShortA, displayName: 'Short "A" CVC Words', domain: 'decoding'),
    multisyllabicDecode: SkillTagInfo(tag: multisyllabicDecode, displayName: 'Multisyllabic Words', domain: 'decoding'),
    categoryFruit: SkillTagInfo(tag: categoryFruit, displayName: 'Fruit Categorization', domain: 'vocabulary'),
    categoryAnimal: SkillTagInfo(tag: categoryAnimal, displayName: 'Animal Categorization', domain: 'vocabulary'),
    categoryVehicle: SkillTagInfo(tag: categoryVehicle, displayName: 'Vehicle Categorization', domain: 'vocabulary'),
    categoryClothing: SkillTagInfo(tag: categoryClothing, displayName: 'Clothing Categorization', domain: 'vocabulary'),
    clozeContext: SkillTagInfo(tag: clozeContext, displayName: 'Contextual Fill-in-Blank', domain: 'comprehension'),
    sightWordRecognition: SkillTagInfo(tag: sightWordRecognition, displayName: 'Sight Words', domain: 'sight_words'),
    soundBasedWriting: SkillTagInfo(tag: soundBasedWriting, displayName: 'Sound-to-Spelling', domain: 'spelling'),
    letterFormation: SkillTagInfo(tag: letterFormation, displayName: 'Letter Trace & Handwriting', domain: 'handwriting'),
    ranPatternDetection: SkillTagInfo(tag: ranPatternDetection, displayName: 'Pattern Detection (RAN)', domain: 'ran'),
  };

  static String getDisplayName(String tag) {
    return registry[tag]?.displayName ?? tag.replaceAll('_', ' ');
  }
}