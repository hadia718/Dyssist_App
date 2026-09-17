// lib/screens/child/monster_names_data.dart
//
// Word content for the "Monster Names" decoding game. Words themselves now
// live in the shared `words`/`activity_words` tables (see
// ActivityService.pickSessionWords and
// supabase_scripts/monster_names_word_bank_seed.sql) rather than a
// hardcoded list here — this file just holds the per-round word type and
// the grapheme-chunking logic the tap-letter scaffold needs.
//
// Chunking for DISPLAY is done client-side: every word here is a
// single-syllable invented pattern (simple CVC, one blend/digraph, or one
// consonant cluster), so a small grapheme rule splits it into tap-able
// chunks without a round trip. The AUDIO for each chunk comes from the
// curated `word_phonemes` -> `phonemes` breakdown loaded with the word —
// see MonsterWord.soundForChunk, which reconciles the two splits.

import '../../../services/activity_service.dart';

class MonsterWord {
  final String wordId;
  final String targetWord;
  final String skillTag;

  /// The whole-word recording and the word's ordered sounds, straight from
  /// the shared bank. Either can be empty when that audio hasn't been
  /// recorded yet — the game simply stays quiet in that case.
  final String? audioUrl;
  final List<WordSound> sounds;

  const MonsterWord({
    required this.wordId,
    required this.targetWord,
    required this.skillTag,
    this.audioUrl,
    this.sounds = const [],
  });

  factory MonsterWord.fromBankWord(BankWord w) => MonsterWord(
    wordId: w.wordId,
    targetWord: w.text,
    skillTag: w.skillTag,
    audioUrl: w.audioUrl,
    sounds: w.sounds,
  );

  bool get hasWordAudio => audioUrl != null && audioUrl!.isNotEmpty;

  /// The sound for display chunk [chunkIndex] of [chunks].
  ///
  /// The curated `word_phonemes` breakdown and [GraphemeChunker] both split
  /// a word into graphemes, so normally they line up one-to-one. When they
  /// disagree — a curated split this app's simple digraph rule doesn't know
  /// about — fall back to matching on the letters themselves rather than
  /// confidently playing the wrong sound.
  WordSound? soundForChunk(int chunkIndex, List<String> chunks) {
    if (sounds.isEmpty || chunkIndex < 0 || chunkIndex >= chunks.length) {
      return null;
    }
    if (sounds.length == chunks.length) return sounds[chunkIndex];
    final letters = chunks[chunkIndex].toLowerCase();
    for (final s in sounds) {
      if (s.grapheme.toLowerCase() == letters) return s;
    }
    return null;
  }
}

/// Splits a word into tap-able grapheme chunks: known onset/coda digraphs
/// (sh/ch/th/wh/ck/ph) count as one two-letter chunk (one sound), every
/// other letter is its own chunk. This matches how the design doc itself
/// counts sounds (e.g. "SHUP is 3 sounds: sh-u-p").
class GraphemeChunker {
  GraphemeChunker._();

  static const _digraphs = {'sh', 'ch', 'th', 'wh', 'ck', 'ph'};
  static const _vowels = {'a', 'e', 'i', 'o', 'u'};

  static List<String> chunk(String word) {
    final w = word.toLowerCase();
    final chunks = <String>[];
    int i = 0;
    while (i < w.length) {
      final pair = i + 1 < w.length ? w.substring(i, i + 2) : '';
      if (_digraphs.contains(pair)) {
        chunks.add(pair);
        i += 2;
      } else {
        chunks.add(w[i]);
        i += 1;
      }
    }
    return chunks;
  }

  /// Index of the chunk containing the word's (first) vowel sound — the
  /// first thing withheld in the scaffold-fade, per the design doc ("the
  /// vowel is always the first thing withheld").
  static int vowelChunkIndex(List<String> chunks) {
    for (int i = 0; i < chunks.length; i++) {
      if (chunks[i].split('').any(_vowels.contains)) return i;
    }
    return chunks.length ~/ 2;
  }
}
