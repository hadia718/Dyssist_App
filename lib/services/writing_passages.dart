// lib/services/writing_passages.dart
//
// Grade-matched writing tasks for the Writing Quest (from Final_Passages.docx).
//
//  * Dictation : the child HEARS each sentence in short chunks and writes it.
//  * Copying   : the child reads a short passage and copies it by hand.
//
// Which set a child gets is decided by [WritingPassages.resolveGradeBand]:
// the `grade` column of the `children` table is used when it is filled in,
// otherwise the grade is estimated from the child's `age`.

enum WritingTask { dictation, copying }

/// Passage sets exist for Grade 1, Grade 2, Grades 3–4 and Grade 5.
enum GradeBand { grade1, grade2, grade3to4, grade5 }

class WritingPassages {
  WritingPassages._();

  // ── Grade / age → band ───────────────────────────────────────────

  /// Pulls a grade number out of whatever is stored in `children.grade`:
  /// 3, "3", "Grade 3", "grade3", "3rd", "Class 4" … → 3.
  /// Returns null for empty / unrecognised values.
  static int? parseGrade(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toInt();
    final s = raw.toString().trim().toLowerCase();
    if (s.isEmpty) return null;
    final m = RegExp(r'\d+').firstMatch(s);
    if (m != null) return int.tryParse(m.group(0)!);
    // Pre-school words → treat as the first passage set.
    if (RegExp(r'^(k|kg|kindergarten|pre|nursery|prep)').hasMatch(s)) return 1;
    return null;
  }

  /// Rough US-style age → grade (age 6 ≈ Grade 1). Used only when the child
  /// has no grade saved.
  static int gradeFromAge(int age) => (age - 5).clamp(1, 5);

  static GradeBand bandForGrade(int grade) {
    if (grade <= 1) return GradeBand.grade1;
    if (grade == 2) return GradeBand.grade2;
    if (grade <= 4) return GradeBand.grade3to4;
    return GradeBand.grade5; // 5 and above
  }

  /// [child] is a row from the `children` table (may be null / partial).
  /// Grade wins over age; with neither, Grade 2 is a safe middle default.
  static GradeBand resolveGradeBand(Map<String, dynamic>? child) {
    final grade = parseGrade(child?['grade']);
    if (grade != null && grade > 0) return bandForGrade(grade);
    final age = (child?['age'] as num?)?.toInt();
    if (age != null) return bandForGrade(gradeFromAge(age));
    return GradeBand.grade2;
  }

  static String bandLabel(GradeBand b) => switch (b) {
        GradeBand.grade1 => 'Grade 1',
        GradeBand.grade2 => 'Grade 2',
        GradeBand.grade3to4 => 'Grades 3–4',
        GradeBand.grade5 => 'Grade 5',
      };

  // ── Dictation ────────────────────────────────────────────────────
  // Each sentence is a list of chunks. The app reads one chunk, waits,
  // then reads the next, so the child can write it down.

  static const Map<GradeBand, List<List<String>>> dictation = {
    GradeBand.grade1: [
      ['The cat', 'is on the mat.'],
      ['A dog', 'has a red ball.'],
      ['The boy', 'has a big bag.'],
      ['The girl', 'has a blue pen.'],
      ['They all', 'go home.'],
    ],
    GradeBand.grade2: [
      ['The little dog', 'ran in the park.'],
      ['A girl', 'had a green book.'],
      ['The boy', 'kicked the red ball.'],
      ['Two ducks', 'swam in the pond.'],
      ['Then they', 'went back home.'],
    ],
    GradeBand.grade3to4: [
      ['In the morning,', 'the children walked', 'to school.'],
      ['The teacher', 'gave them', 'a short story.'],
      ['A boy read', 'the first page', 'to his class.'],
      ['His friend', 'wrote the words', 'in a book.'],
      ['After school,', 'they played', 'in the park.'],
    ],
    GradeBand.grade5: [
      ['One morning,', 'the children went', 'to the school garden.'],
      ['They saw', 'a small bird', 'under a tree.'],
      ['The bird could not fly,', 'so they gave it', 'some water.'],
      ['Their teacher came', 'and put the bird', 'in a safe box.'],
      ['Later that day,', 'the bird felt better', 'and flew away.'],
    ],
  };

  // ── Copying ──────────────────────────────────────────────────────

  static const Map<GradeBand, String> copying = {
    GradeBand.grade1:
        'The little dog sat on a red mat. A cat was near the bed. The dog saw a '
        'fish in a dish. Then the cat ran to the door. At night, they both went '
        'to sleep.',
    GradeBand.grade2:
        'The little dog sat on a red mat. A cat was near the bed. The dog saw a '
        'fish in a dish. Then the cat ran to the door. At night, they both went '
        'to sleep.',
    GradeBand.grade3to4:
        'After school, a little boy walked home with his dog. The dog jumped '
        'over a small box and ran into the green grass. The boy called the dog '
        'back. It stopped near a bright light and waited for him.',
    GradeBand.grade5:
        'On Sunday, my sister and I walked through the park near our house. We '
        'heard a strange sound coming from a tree. A small bird was caught '
        'between two branches. We carefully helped it get free. It flew away, '
        'and we felt very happy.',
  };

  static List<List<String>> dictationFor(GradeBand b) => dictation[b]!;
  static String copyingFor(GradeBand b) => copying[b]!;

  /// Full sentence (chunks joined) — handy for TTS fallback and tests.
  static String sentence(List<String> chunks) => chunks.join(' ');
}
