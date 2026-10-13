// lib/screens/child/word_machine_data.dart
//
// Word content for "Word Machine" (activity #8, Reading/Decoding).
//
// The three levels are three different jobs, and the finished word gets more
// complex at every step:
//
//   Level 1  Two small word-blocks, BOTH given. Drag them together and they
//            make one bigger word.            sun + flower -> sunflower
//
//   Level 2  One piece is already in place. Three blocks sit below and only
//            one finishes the word.           un + happy -> unhappy
//
//   Level 3  Nothing is placed. Three empty spaces, and FIVE blocks below —
//            two of them don't belong.        un + break + able
//
// Every piece that isn't an ordinary word carries a plain meaning label and a
// picture ("less = without any"), so a block is never a bare letter cluster.

import '../../../services/skill_tags.dart';

class WordPart {
  final String text;
  final String emoji;

  /// Plain-language meaning, shown under a prefix/suffix so it is never just
  /// letters. Null for ordinary words, whose picture speaks for itself.
  final String? hint;

  const WordPart(this.text, this.emoji, {this.hint});

  /// Changer pieces are drawn differently from whole-word pieces.
  bool get isAffix => hint != null;
}

class MachineWord {
  final List<WordPart> parts;

  /// The finished word and its picture.
  final String full;
  final String fullEmoji;

  /// What the joined word means, in a child's words.
  final String meaning;

  /// Level 2 only: which piece is taken out for the child to find.
  final int choosePartIndex;

  /// Level 2 only: the two wrong-but-plausible blocks shown beside the right
  /// one. Always real pieces the child meets elsewhere, never nonsense.
  final List<WordPart> distractors;

  final String skillTag;

  const MachineWord({
    required this.parts,
    required this.full,
    required this.fullEmoji,
    required this.meaning,
    required this.skillTag,
    this.choosePartIndex = 0,
    this.distractors = const [],
  });

  List<String> get partTexts => parts.map((p) => p.text).toList();
}

// ── Changer pieces, defined once and reused ─────────────────────────────

const _unPre = WordPart('un', '🚫', hint: 'not / undo it');
const _rePre = WordPart('re', '🔁', hint: 'do it again');
const _disPre = WordPart('dis', '🙅', hint: 'the opposite');
const _prePre = WordPart('pre', '⏱️', hint: 'before');
const _erWho = WordPart('er', '🧍', hint: 'a person who');
const _fulEnd = WordPart('ful', '🫗', hint: 'full of');
const _lessEnd = WordPart('less', '🕳️', hint: 'without any');
const _nessEnd = WordPart('ness', '💭', hint: 'the feeling of');
const _lyEnd = WordPart('ly', '🎭', hint: 'in that way');
const _ableEnd = WordPart('able', '✅', hint: 'can be done');
const _mentEnd = WordPart('ment', '📦', hint: 'the thing itself');
const _ingEnd = WordPart('ing', '▶️', hint: 'happening now');
const _estEnd = WordPart('est', '🏆', hint: 'the most of all');

class WordMachineBank {
  WordMachineBank._();

  /// LEVEL 1 — two small words, both blocks given. Short, everyday compounds
  /// the child can already picture on their own.
  static const List<MachineWord> _level1 = [
    MachineWord(
      parts: [WordPart('sun', '☀️'), WordPart('flower', '🌷')],
      full: 'sunflower',
      fullEmoji: '🌻',
      meaning: 'a tall flower that turns to face the sun',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('rain', '🌧️'), WordPart('bow', '🎀')],
      full: 'rainbow',
      fullEmoji: '🌈',
      meaning: 'coloured stripes in the sky after rain',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('cup', '🥤'), WordPart('cake', '🍰')],
      full: 'cupcake',
      fullEmoji: '🧁',
      meaning: 'a little cake baked in a cup',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('snow', '❄️'), WordPart('man', '🧍')],
      full: 'snowman',
      fullEmoji: '⛄',
      meaning: 'a man built out of snow',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('star', '⭐'), WordPart('fish', '🐟')],
      full: 'starfish',
      fullEmoji: '🌟',
      meaning: 'a sea animal shaped like a star',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('foot', '🦶'), WordPart('ball', '🏐')],
      full: 'football',
      fullEmoji: '⚽',
      meaning: 'a ball game played with your feet',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('bed', '🛏️'), WordPart('room', '🚪')],
      full: 'bedroom',
      fullEmoji: '🛌',
      meaning: 'the room where your bed is',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('rain', '🌧️'), WordPart('coat', '🧥')],
      full: 'raincoat',
      fullEmoji: '🧥',
      meaning: 'a coat that keeps the rain off you',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('pan', '🍳'), WordPart('cake', '🍰')],
      full: 'pancake',
      fullEmoji: '🥞',
      meaning: 'a flat cake cooked in a pan',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('fire', '🔥'), WordPart('man', '🧍')],
      full: 'fireman',
      fullEmoji: '🧑‍🚒',
      meaning: 'a man who puts out fires',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('dog', '🐶'), WordPart('house', '🏠')],
      full: 'doghouse',
      fullEmoji: '🏚️',
      meaning: 'a little house for a dog',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('milk', '🥛'), WordPart('shake', '🥤')],
      full: 'milkshake',
      fullEmoji: '🥤',
      meaning: 'milk shaken up into a thick drink',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('tooth', '🦷'), WordPart('brush', '🖌️')],
      full: 'toothbrush',
      fullEmoji: '🪥',
      meaning: 'the brush you clean your teeth with',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('butter', '🧈'), WordPart('fly', '🪰')],
      full: 'butterfly',
      fullEmoji: '🦋',
      meaning: 'an insect with big coloured wings',
      skillTag: SkillTags.morphologyCompound,
    ),
    MachineWord(
      parts: [WordPart('sand', '🏖️'), WordPart('box', '📦')],
      full: 'sandbox',
      fullEmoji: '🏖️',
      meaning: 'a box of sand to play in',
      skillTag: SkillTags.morphologyCompound,
    ),
  ];

  /// LEVEL 2 — one piece is already placed; three blocks below, one is right.
  /// The words are longer than Level 1 and the joining piece now changes what
  /// the word MEANS, not just what it is.
  static const List<MachineWord> _level2 = [
    MachineWord(
      parts: [_unPre, WordPart('happy', '🙂')],
      full: 'unhappy',
      fullEmoji: '🙁',
      meaning: 'not happy',
      choosePartIndex: 0,
      distractors: [_rePre, _disPre],
      skillTag: SkillTags.morphologyPrefix,
    ),
    MachineWord(
      parts: [_unPre, WordPart('lock', '🔒')],
      full: 'unlock',
      fullEmoji: '🔓',
      meaning: 'undo the lock',
      choosePartIndex: 0,
      distractors: [_rePre, _prePre],
      skillTag: SkillTags.morphologyPrefix,
    ),
    MachineWord(
      parts: [_unPre, WordPart('kind', '😊')],
      full: 'unkind',
      fullEmoji: '😠',
      meaning: 'not kind',
      choosePartIndex: 0,
      distractors: [_disPre, _rePre],
      skillTag: SkillTags.morphologyPrefix,
    ),
    MachineWord(
      parts: [_rePre, WordPart('play', '▶️')],
      full: 'replay',
      fullEmoji: '🔁',
      meaning: 'play it one more time',
      choosePartIndex: 0,
      distractors: [_unPre, _disPre],
      skillTag: SkillTags.morphologyPrefix,
    ),
    MachineWord(
      parts: [_rePre, WordPart('fill', '🥤')],
      full: 'refill',
      fullEmoji: '🧃',
      meaning: 'fill it up again',
      choosePartIndex: 0,
      distractors: [_prePre, _unPre],
      skillTag: SkillTags.morphologyPrefix,
    ),
    MachineWord(
      parts: [_rePre, WordPart('build', '🧱')],
      full: 'rebuild',
      fullEmoji: '🏗️',
      meaning: 'build it again',
      choosePartIndex: 0,
      distractors: [_disPre, _unPre],
      skillTag: SkillTags.morphologyPrefix,
    ),
    MachineWord(
      parts: [_disPre, WordPart('like', '👍')],
      full: 'dislike',
      fullEmoji: '👎',
      meaning: 'the opposite of like',
      choosePartIndex: 0,
      distractors: [_rePre, _prePre],
      skillTag: SkillTags.morphologyPrefix,
    ),
    MachineWord(
      parts: [WordPart('teach', '🍎'), _erWho],
      full: 'teacher',
      fullEmoji: '👩‍🏫',
      meaning: 'a person who teaches',
      choosePartIndex: 1,
      distractors: [_estEnd, _ingEnd],
      skillTag: SkillTags.morphologySuffix,
    ),
    MachineWord(
      parts: [WordPart('farm', '🌾'), _erWho],
      full: 'farmer',
      fullEmoji: '👨‍🌾',
      meaning: 'a person who farms',
      choosePartIndex: 1,
      distractors: [_ingEnd, _lyEnd],
      skillTag: SkillTags.morphologySuffix,
    ),
    MachineWord(
      parts: [WordPart('paint', '🎨'), _erWho],
      full: 'painter',
      fullEmoji: '👨‍🎨',
      meaning: 'a person who paints',
      choosePartIndex: 1,
      distractors: [_estEnd, _fulEnd],
      skillTag: SkillTags.morphologySuffix,
    ),
    MachineWord(
      parts: [WordPart('help', '🤝'), _fulEnd],
      full: 'helpful',
      fullEmoji: '🙌',
      meaning: 'full of help',
      choosePartIndex: 1,
      distractors: [_lessEnd, _ingEnd],
      skillTag: SkillTags.morphologySuffix,
    ),
    MachineWord(
      parts: [WordPart('joy', '🎉'), _fulEnd],
      full: 'joyful',
      fullEmoji: '😄',
      meaning: 'full of joy',
      choosePartIndex: 1,
      distractors: [_lessEnd, _lyEnd],
      skillTag: SkillTags.morphologySuffix,
    ),
    MachineWord(
      parts: [WordPart('care', '❤️'), _lessEnd],
      full: 'careless',
      fullEmoji: '💔',
      meaning: 'without any care',
      choosePartIndex: 1,
      distractors: [_fulEnd, _nessEnd],
      skillTag: SkillTags.morphologySuffix,
    ),
    MachineWord(
      parts: [WordPart('hope', '🌟'), _lessEnd],
      full: 'hopeless',
      fullEmoji: '😞',
      meaning: 'without any hope',
      choosePartIndex: 1,
      distractors: [_fulEnd, _lyEnd],
      skillTag: SkillTags.morphologySuffix,
    ),
    MachineWord(
      parts: [WordPart('kind', '😊'), _nessEnd],
      full: 'kindness',
      fullEmoji: '🫶',
      meaning: 'the feeling of being kind',
      choosePartIndex: 1,
      distractors: [_lessEnd, _ableEnd],
      skillTag: SkillTags.morphologySuffix,
    ),
  ];

  /// LEVEL 3 — nothing placed. Three empty spaces, five blocks below (two of
  /// them belong to no part of this word). The longest, most stacked words.
  static const List<MachineWord> _level3 = [
    MachineWord(
      parts: [_unPre, WordPart('break', '🔨'), _ableEnd],
      full: 'unbreakable',
      fullEmoji: '🛡️',
      meaning: 'cannot be broken',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_unPre, WordPart('friend', '🧑‍🤝‍🧑'), _lyEnd],
      full: 'unfriendly',
      fullEmoji: '😒',
      meaning: 'not acting like a friend',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_unPre, WordPart('help', '🤝'), _fulEnd],
      full: 'unhelpful',
      fullEmoji: '🙅',
      meaning: 'not full of help',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_rePre, WordPart('use', '♻️'), _ableEnd],
      full: 'reusable',
      fullEmoji: '♻️',
      meaning: 'can be used again',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_unPre, WordPart('comfort', '🛋️'), _ableEnd],
      full: 'uncomfortable',
      fullEmoji: '😣',
      meaning: 'does not feel nice at all',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [WordPart('care', '❤️'), _fulEnd, _lyEnd],
      full: 'carefully',
      fullEmoji: '🧐',
      meaning: 'doing it full of care',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [WordPart('hope', '🌟'), _fulEnd, _lyEnd],
      full: 'hopefully',
      fullEmoji: '🤞',
      meaning: 'saying it full of hope',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [WordPart('thank', '🙏'), _fulEnd, _lyEnd],
      full: 'thankfully',
      fullEmoji: '😌',
      meaning: 'saying it full of thanks',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_disPre, WordPart('agree', '🤝'), _mentEnd],
      full: 'disagreement',
      fullEmoji: '😤',
      meaning: 'when people do not agree',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_rePre, WordPart('place', '📍'), _mentEnd],
      full: 'replacement',
      fullEmoji: '🔧',
      meaning: 'a new one put in its place',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_rePre, WordPart('fresh', '🧊'), _ingEnd],
      full: 'refreshing',
      fullEmoji: '🥤',
      meaning: 'makes you feel fresh again',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_disPre, WordPart('respect', '🎖️'), _fulEnd],
      full: 'disrespectful',
      fullEmoji: '😾',
      meaning: 'the opposite of full of respect',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_unPre, WordPart('teach', '🍎'), _ableEnd],
      full: 'unteachable',
      fullEmoji: '🚫',
      meaning: 'cannot be taught',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [_unPre, WordPart('kind', '😊'), _lyEnd],
      full: 'unkindly',
      fullEmoji: '😠',
      meaning: 'doing it in a not-kind way',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
    MachineWord(
      parts: [WordPart('play', '🪁'), _fulEnd, _lyEnd],
      full: 'playfully',
      fullEmoji: '🐕',
      meaning: 'doing it full of play',
      skillTag: SkillTags.morphologyStackedAffix,
    ),
  ];

  /// The extra blocks mixed into the Level 3 pile that belong to no part of
  /// the word. Real pieces the child meets elsewhere, so leaving them out is
  /// a real decision rather than spotting nonsense.
  static const List<WordPart> decoyParts = [
    _nessEnd,
    _estEnd,
    _ingEnd,
    _prePre,
    _erWho,
    _lessEnd,
    _disPre,
    _mentEnd,
  ];

  static List<MachineWord> forLevel(int level) => switch (level) {
    1 => _level1,
    2 => _level2,
    _ => _level3,
  };

  /// How many blocks sit in the tray, and how many spaces there are — this is
  /// what actually makes the three levels different to play.
  static int slotsFor(int level) => level == 3 ? 3 : 2;

  /// What this level is about, shown to the child.
  static String themeFor(int level) => switch (level) {
    1 => 'Join Two Words',
    2 => 'Find the Missing Piece',
    _ => 'Build the Whole Word',
  };

  static String blurbFor(int level) => switch (level) {
    1 => 'Two blocks join to make one bigger word',
    2 => 'One piece is placed — pick the block that finishes it',
    _ => 'Three spaces, five blocks — two of them do not belong',
  };

  /// 10 words per round, shuffled so repeat plays differ.
  static List<MachineWord> roundFor(int level) {
    final pool = List<MachineWord>.from(forLevel(level))..shuffle();
    return pool.take(10).toList();
  }

  static const int roundLength = 10;
}
