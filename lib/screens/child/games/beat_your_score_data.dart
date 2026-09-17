// lib/screens/child/beat_your_score_data.dart
//
// Passage content for "Beat Your Score" (activity #7, Reading/Decoding).
// There's no passages table in the shared schema (the phoneme/word-bank
// update only covers single-word content), so passage text lives here as
// local content, the same way Monster Names' word list did before its own
// DB migration. Progress (sessions, attempts, level unlocking) still goes
// entirely through the existing shared activity_* tables — see
// ActivityService.
//
// Each level has several distinct passages so a replay doesn't always show
// the same one (BeatYourScoreScreen avoids repeating the immediately-prior
// passage, mirroring Monster Names' no-repeat-last-session logic).
//
// Passage LENGTH matters for the 95%-to-advance rule: accuracy is measured
// per word, so a 16-word passage would need a flawless read to reach 95%
// (15/16 = 93.75%). Level 1 is therefore kept at 18-20 words, where 19/20
// lands exactly on 95% and one slip is still survivable. Longer levels get
// more slack automatically.

class Passage {
  final String id;
  final String text;

  const Passage({required this.id, required this.text});

  /// Display/spoken word tokens, in order, punctuation kept for display.
  List<String> get words =>
      text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
}

class BeatYourScoreBank {
  BeatYourScoreBank._();

  /// Level 1 (5-6): 18-20 words of simple CVC words and common sight
  /// words — nothing longer than a short, decodable syllable.
  static const List<Passage> _level1 = [
    Passage(
      id: 'l1_p1',
      text: 'Sam has a red bag. The bag is on the mat. '
          'A big cat sat on it for a nap.',
    ),
    Passage(
      id: 'l1_p2',
      text: 'The big cat had a nap on the rug. '
          'Then it got up and ran to sit in the sun.',
    ),
    Passage(
      id: 'l1_p3',
      text: 'Dad has a big van. The van is red. '
          'He can fit ten big bags in it and one box.',
    ),
    Passage(
      id: 'l1_p4',
      text: 'A dog ran to the man. The dog can jump and sit. '
          'The man pats him and gets a lick.',
    ),
    Passage(
      id: 'l1_p5',
      text: 'Mom got a hat. The hat is on top of the box. '
          'It is not red but it is fun.',
    ),
    Passage(
      id: 'l1_p6',
      text: 'The sun is hot. Ben ran to get wet. '
          'He had fun in the big tub with his wet pup.',
    ),
    Passage(
      id: 'l1_p7',
      text: 'Kim has a pet hen. The hen sat in the pen. '
          'It can not get out of the big pen.',
    ),
    Passage(
      id: 'l1_p8',
      text: 'The bus is big. It can fit ten kids. '
          'The kids sit and nap on it in the hot sun.',
    ),
  ];

  /// Level 2 (7-8): 22-26 words, blends and digraphs, broader vocabulary
  /// and a few common multisyllable words.
  static const List<Passage> _level2 = [
    Passage(
      id: 'l2_p1',
      text: 'Sam carried his red bag through the park. He stopped when he '
          'heard a small dog barking behind the tall green fence.',
    ),
    Passage(
      id: 'l2_p2',
      text: 'The children raced across the playground and climbed up the tall '
          'slide together. Then they sat down to share a snack in the shade.',
    ),
    Passage(
      id: 'l2_p3',
      text: 'A gentle breeze moved through the trees while the birds sang near '
          'the pond. A frog splashed into the water and swam under a rock.',
    ),
    Passage(
      id: 'l2_p4',
      text: 'Maya packed her lunch box and waited by the window for the yellow '
          'bus. She smiled when she spotted it turning slowly around the corner.',
    ),
    Passage(
      id: 'l2_p5',
      text: 'The old bridge creaked as the farmer walked his sheep across it '
          'slowly. He whistled a tune while the sheep pushed close to his legs.',
    ),
    Passage(
      id: 'l2_p6',
      text: 'During the storm, the lights flickered and thunder rumbled over '
          'the quiet town. Rain splashed against every window until the clouds '
          'drifted away.',
    ),
    Passage(
      id: 'l2_p7',
      text: 'Jake found a shiny shell near the rocks and placed it inside his '
          'pocket. He planned to show his friend the smooth pink stripes on it.',
    ),
    Passage(
      id: 'l2_p8',
      text: 'The kitten chased a paper ball until it rolled beneath the wooden '
          'chair. She crouched down, flicked her tail, and then pounced on it '
          'again.',
    ),
  ];

  /// Level 3 (9-10): 32-35 words of connected text with multisyllable
  /// vocabulary and a natural storytelling flow.
  static const List<Passage> _level3 = [
    Passage(
      id: 'l3_p1',
      text: 'When Sam reached the old garden gate, he heard a strange noise '
          'behind the bushes. He hesitated for a moment, then carefully pushed '
          'the branches aside and discovered a frightened kitten hiding '
          'underneath.',
    ),
    Passage(
      id: 'l3_p2',
      text: 'The explorers followed the narrow trail deeper into the forest, '
          'searching for the hidden waterfall. Although the path became steeper '
          'and the air grew colder, they continued climbing until they heard '
          'rushing water ahead.',
    ),
    Passage(
      id: 'l3_p3',
      text: 'Although the weather had turned unexpectedly cold, the villagers '
          'continued preparing for the harvest festival. They arranged lanterns '
          'along every street, practiced their music, and shared enormous bowls '
          'of soup beside the bonfire.',
    ),
    Passage(
      id: 'l3_p4',
      text: 'Elena carefully balanced the telescope on the windowsill, hoping '
          'to glimpse the distant comet before sunrise. She adjusted the focus '
          'repeatedly, scribbled notes in her journal, and waited patiently '
          'while the sky slowly brightened.',
    ),
    Passage(
      id: 'l3_p5',
      text: 'The old lighthouse keeper climbed the spiral staircase every '
          'evening to make certain the beacon was burning. Sailors depended on '
          'that steady light, and he refused to disappoint them, however '
          'exhausted he happened to feel.',
    ),
    Passage(
      id: 'l3_p6',
      text: 'A curious raccoon investigated the campsite while the exhausted '
          'travelers slept beside the crackling fire. It examined every '
          'backpack, rattled a metal container, and eventually wandered into '
          'the darkness carrying a stolen biscuit.',
    ),
    Passage(
      id: 'l3_p7',
      text: 'The scientist adjusted her instruments carefully, recording every '
          'measurement before the experiment could begin. Her assistant checked '
          'the calculations again, because a single mistake might ruin months '
          'of extremely delicate laboratory work.',
    ),
    Passage(
      id: 'l3_p8',
      text: 'Despite the crowded stadium, the young gymnast remained focused, '
          'remembering every movement she had practiced. When the music finally '
          'started, she performed her routine flawlessly and the audience '
          'responded with tremendous applause.',
    ),
  ];

  static List<Passage> forLevel(int level) => switch (level) {
    1 => _level1,
    2 => _level2,
    _ => _level3,
  };

  /// Picks a passage for [level], avoiding [excludeId] (the previous
  /// passage) when there's another option available.
  static Passage pick(int level, {String? excludeId}) {
    final pool = forLevel(level);
    final options =
    excludeId == null ? pool : pool.where((p) => p.id != excludeId).toList();
    final source = options.isEmpty ? pool : options;
    return source[(DateTime.now().microsecondsSinceEpoch) % source.length];
  }
}
