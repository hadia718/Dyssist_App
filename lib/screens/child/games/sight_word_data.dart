// lib/screens/child/sight_word_data.dart
//
// Content for "Sight Word Flash / Star Catcher" (activity #10).
//
// The WORDS themselves live in the shared `words`/`activity_words` tables —
// see supabase_scripts/sight_word_flash_seed.sql. What lives here is the two
// pieces of per-word presentation the schema has nowhere to put:
//
//   * which part of the word is irregular (the bit marked with a heart,
//     because it doesn't make the sound you would expect);
//   * the decoy words that fall alongside it.
//
// Decoys would properly belong in `activity_word_options`, but the developer
// instructions say that table is owned centrally and must not be inserted
// into, so they stay app-side until it is populated. They are keyed by the
// word text, so moving them later is a straight swap.
//
// Decoy rules from the design doc: same LENGTH as the target, and the same
// starting letter so the child can't shortcut on word shape. The one
// deliberate exception is the reversal type — the doc's own example is
// was/saw, where reversing necessarily changes the first letter.

/// The three ways a sight word gets confused. The round rotates through them
/// so a child can't settle into spotting one kind of difference.
enum ConfusionType {
  /// was / saw — the letters run the other way.
  reversal,

  /// was / has — one letter swapped.
  swap,

  /// from / form — same letters, similar overall shape.
  shape,
}

extension ConfusionTypeName on ConfusionType {
  /// Stored on a miss so a teacher can see WHICH kind of confusion tripped
  /// the child, not just that they missed.
  String get tag => switch (this) {
    ConfusionType.reversal => 'reversal',
    ConfusionType.swap => 'letter_swap',
    ConfusionType.shape => 'similar_shape',
  };
}

class SightWord {
  final String text;

  /// Where the irregular part starts, and how many letters it covers. This
  /// is the bit that gets the heart: "was" marks the a, "through" marks the
  /// ough. -1 means nothing is marked.
  final int trickyStart;
  final int trickyLength;

  final List<String> reversalDecoys;
  final List<String> swapDecoys;
  final List<String> shapeDecoys;

  const SightWord(
      this.text, {
        this.trickyStart = -1,
        this.trickyLength = 1,
        this.reversalDecoys = const [],
        this.swapDecoys = const [],
        this.shapeDecoys = const [],
      });

  List<String> decoysFor(ConfusionType type) => switch (type) {
    ConfusionType.reversal => reversalDecoys,
    ConfusionType.swap => swapDecoys,
    ConfusionType.shape => shapeDecoys,
  };

  /// Every decoy this word has, used as a backstop when one type runs short.
  List<String> get allDecoys =>
      [...reversalDecoys, ...swapDecoys, ...shapeDecoys];

  bool isTricky(int index) =>
      trickyStart >= 0 &&
          index >= trickyStart &&
          index < trickyStart + trickyLength;
}

class SightWordBank {
  SightWordBank._();

  /// Level 1 (5-6). Two stars fall per test.
  static const List<SightWord> level1 = [
    SightWord('a',
        reversalDecoys: ['e'], swapDecoys: ['o', 'u'], shapeDecoys: ['c']),
    SightWord('is',
        trickyStart: 1, // the s says /z/
        reversalDecoys: ['si'],
        swapDecoys: ['in', 'it', 'if'],
        shapeDecoys: ['iz', 'ls']),
    SightWord('was',
        trickyStart: 1, // the a says /o/
        reversalDecoys: ['saw'],
        swapDecoys: ['has', 'wax', 'wag'],
        shapeDecoys: ['war', 'wan']),
    SightWord('my',
        trickyStart: 1, // the y says /igh/
        reversalDecoys: ['ym'],
        swapDecoys: ['me', 'ma'],
        shapeDecoys: ['ny', 'mv']),
    SightWord('to',
        trickyStart: 1, // the o says /oo/
        reversalDecoys: ['ot'],
        swapDecoys: ['ta', 'ti'],
        shapeDecoys: ['tu', 'te']),
    SightWord('no',
        reversalDecoys: ['on'],
        swapDecoys: ['na', 'ne'],
        shapeDecoys: ['nu', 'ni']),
    SightWord('he',
        reversalDecoys: ['eh'],
        swapDecoys: ['ha', 'ho'],
        shapeDecoys: ['hi', 'hu']),
    SightWord('she',
        reversalDecoys: ['ehs'],
        swapDecoys: ['sho', 'sha'],
        shapeDecoys: ['seh', 'sne']),
    SightWord('go',
        reversalDecoys: ['og'],
        swapDecoys: ['ga', 'gi'],
        shapeDecoys: ['ge', 'gu']),
    SightWord('up',
        reversalDecoys: ['pu'],
        swapDecoys: ['us', 'un'],
        shapeDecoys: ['ub', 'ap']),
  ];

  /// Level 2 (7-8). Three stars fall.
  static const List<SightWord> level2 = [
    SightWord('they',
        trickyStart: 2,
        trickyLength: 2, // the ey says /ay/
        reversalDecoys: ['yeht'],
        swapDecoys: ['then', 'thay'],
        shapeDecoys: ['tehy', 'thye']),
    SightWord('were',
        trickyStart: 1,
        trickyLength: 2,
        reversalDecoys: ['erew'],
        swapDecoys: ['wore', 'ware'],
        shapeDecoys: ['wree', 'ewre']),
    SightWord('said',
        trickyStart: 1,
        trickyLength: 2, // the ai says /e/
        reversalDecoys: ['dias'],
        swapDecoys: ['sain', 'sald'],
        shapeDecoys: ['siad', 'sadi']),
    SightWord('could',
        trickyStart: 1,
        trickyLength: 3, // the oul says /oo/
        reversalDecoys: ['dluoc'],
        swapDecoys: ['cauld', 'coold'],
        shapeDecoys: ['cloud', 'colud']),
    SightWord('would',
        trickyStart: 1,
        trickyLength: 3,
        reversalDecoys: ['dluow'],
        swapDecoys: ['wauld', 'woold'],
        shapeDecoys: ['wolud', 'wuold']),
    SightWord('from',
        reversalDecoys: ['morf'],
        swapDecoys: ['fram', 'frim'],
        shapeDecoys: ['form', 'fmor']),
    SightWord('what',
        trickyStart: 0,
        trickyLength: 2, // the wh
        reversalDecoys: ['tahw'],
        swapDecoys: ['whot', 'whad'],
        shapeDecoys: ['waht', 'wtah']),
    SightWord('when',
        trickyStart: 0,
        trickyLength: 2,
        reversalDecoys: ['nehw'],
        swapDecoys: ['whan', 'whem'],
        shapeDecoys: ['wehn', 'wnhe']),
    SightWord('some',
        trickyStart: 1, // the o says /u/
        reversalDecoys: ['emos'],
        swapDecoys: ['sime', 'sone'],
        shapeDecoys: ['smoe', 'soem']),
    SightWord('come',
        trickyStart: 1,
        reversalDecoys: ['emoc'],
        swapDecoys: ['cume', 'cone'],
        shapeDecoys: ['cmoe', 'coem']),
  ];

  /// Level 3 (9-10). Three to four stars fall.
  static const List<SightWord> level3 = [
    SightWord('through',
        trickyStart: 3,
        trickyLength: 4, // ough
        reversalDecoys: ['hguorht'],
        swapDecoys: ['throagh', 'throuqh'],
        shapeDecoys: ['thorugh', 'thruogh']),
    SightWord('though',
        trickyStart: 2,
        trickyLength: 4,
        reversalDecoys: ['hguoht'],
        swapDecoys: ['thouqh', 'thaugh'],
        shapeDecoys: ['thoguh', 'tohugh']),
    SightWord('because',
        trickyStart: 2,
        trickyLength: 3, // cau
        reversalDecoys: ['esuaceb'],
        swapDecoys: ['becouse', 'becanse'],
        shapeDecoys: ['becuase', 'baecuse']),
    SightWord('people',
        trickyStart: 1,
        trickyLength: 2, // eo says /ee/
        reversalDecoys: ['elpoep'],
        swapDecoys: ['peaple', 'peopla'],
        shapeDecoys: ['poeple', 'pepole']),
    SightWord('enough',
        trickyStart: 2,
        trickyLength: 4,
        reversalDecoys: ['hguone'],
        swapDecoys: ['enougb', 'enouph'],
        shapeDecoys: ['enguoh', 'enuogh']),
    SightWord('friend',
        trickyStart: 2,
        trickyLength: 2, // ie says /e/
        reversalDecoys: ['dneirf'],
        swapDecoys: ['friond', 'frlend'],
        shapeDecoys: ['freind', 'friedn']),
    SightWord('again',
        trickyStart: 1,
        trickyLength: 2,
        reversalDecoys: ['niaga'],
        swapDecoys: ['agaln', 'agaen'],
        shapeDecoys: ['agian', 'aagin']),
    SightWord('always',
        trickyStart: 1,
        trickyLength: 2, // al says /or/
        reversalDecoys: ['syawla'],
        swapDecoys: ['alwoys', 'alwais'],
        shapeDecoys: ['alawys', 'alwyas']),
    SightWord('world',
        trickyStart: 1,
        trickyLength: 2, // or says /er/
        reversalDecoys: ['dlrow'],
        swapDecoys: ['worid', 'werld'],
        shapeDecoys: ['wrold', 'wolrd']),
    SightWord('above',
        trickyStart: 0, // the a says /uh/
        reversalDecoys: ['evoba'],
        swapDecoys: ['abovo', 'obove'],
        shapeDecoys: ['aboev', 'abvoe']),
  ];

  static List<SightWord> forLevel(int level) => switch (level) {
    1 => level1,
    2 => level2,
    _ => level3,
  };

  /// Looks a word up by its text, so the screen can pair a word fetched from
  /// the database with its heart marking and decoys.
  static SightWord? find(String text) {
    final t = text.toLowerCase();
    for (final level in [level1, level2, level3]) {
      for (final w in level) {
        if (w.text == t) return w;
      }
    }
    return null;
  }

  /// How many stars fall at each level, per the design doc.
  static int starsFor(int level) => switch (level) {
    1 => 2,
    2 => 3,
    _ => 4,
  };

  /// The catch window at each level: it starts generous and tightens toward
  /// the second value as the child sustains success.
  static (double start, double fastest) windowFor(int level) =>
      switch (level) {
        1 => (3.4, 2.4),
        2 => (2.8, 1.8),
        _ => (2.2, 1.4),
      };

  static const int roundLength = 10;
}
