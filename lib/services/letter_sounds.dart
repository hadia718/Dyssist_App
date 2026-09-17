// lib/services/letter_sounds.dart
//
// Sounds a word out letter by letter when the shared `word_phonemes` table
// has no curated breakdown for it.
//
// IMPORTANT — this is a FALLBACK, never a replacement. `word_phonemes` is
// hand-curated centrally precisely because English spelling is irregular: a
// letter-by-letter rule gets "cat" right (/k/ /æ/ /t/) but gets "was" wrong
// (it says /w/ /æ/ /s/ when the word is really /w/ /ɒ/ /z/). Teaching a
// dyslexic child a wrong sound is worse than teaching them none, so this is
// only ever used when there is no curated breakdown to use instead, and the
// curated one always wins when it exists.
//
// The sounds themselves are real recordings from the shared `phonemes`
// table — only the letter-to-sound MAPPING is derived here.

import 'package:flutter/foundation.dart' show debugPrint;

import 'activity_service.dart';

class LetterSounds {
  LetterSounds._();

  /// Letter groups mapped to the IPA symbols they spell, longest group first
  /// so "sh" is matched before "s".
  ///
  /// A few groups spell TWO sounds — "x" is /k/+/s/, "qu" is /k/+/w/ — so the
  /// value is a list. The inventory has no single 'ks' or 'kw' symbol, and
  /// without this those words would map to nothing and stay silent.
  static const Map<String, List<String>> _graphemes = {
    // three letters
    'igh': ['aɪ'],
    // two letters, consonants
    'sh': ['ʃ'], 'ch': ['tʃ'], 'th': ['θ'], 'wh': ['w'], 'ck': ['k'],
    'ph': ['f'], 'ng': ['ŋ'], 'qu': ['k', 'w'], 'gh': ['f'],
    // two letters, vowels
    'ee': ['iː'], 'ea': ['iː'], 'oo': ['uː'], 'ai': ['eɪ'], 'ay': ['eɪ'],
    'oa': ['əʊ'], 'ow': ['aʊ'], 'ou': ['aʊ'], 'oi': ['ɔɪ'], 'oy': ['ɔɪ'],
    'ie': ['aɪ'], 'ue': ['uː'], 'aw': ['ɔː'], 'au': ['ɔː'], 'ew': ['j', 'uː'],
    // r-controlled vowels
    'ar': ['ɑː'], 'or': ['ɔː'], 'er': ['ɜː'], 'ir': ['ɜː'], 'ur': ['ɜː'],
    // single letters
    'a': ['æ'], 'b': ['b'], 'c': ['k'], 'd': ['d'], 'e': ['ɛ'], 'f': ['f'],
    'g': ['ɡ'], 'h': ['h'], 'i': ['ɪ'], 'j': ['dʒ'], 'k': ['k'], 'l': ['l'],
    'm': ['m'], 'n': ['n'], 'o': ['ɒ'], 'p': ['p'], 'q': ['k'], 'r': ['r'],
    's': ['s'], 't': ['t'], 'u': ['ʌ'], 'v': ['v'], 'w': ['w'],
    'x': ['k', 's'], 'y': ['j'], 'z': ['z'],
  };

  /// Alternatives to try when the first symbol isn't in the inventory —
  /// different transcription conventions for the same sound.
  static const Map<String, List<String>> _alternates = {
    'iː': ['i', 'iy'],
    'uː': ['u', 'uw'],
    'ɔː': ['ɔ', 'ɔr', 'aw'],
    'ɑː': ['ɑ', 'ɑr'],
    'ɜː': ['ɜ', 'ər', 'ə'],
    'əʊ': ['oʊ', 'o'],
    'aʊ': ['aw'],
    'eɪ': ['ei', 'e'],
    'aɪ': ['ai'],
    'ɔɪ': ['oi'],
    'juː': ['ju', 'uː', 'u'],
    'ɡ': ['g'],
    'ɒ': ['ɔ', 'a'],
    'ʌ': ['ə'],
    'ɛ': ['e'],
    'θ': ['ð'],
    'r': ['ɹ'],
  };

  /// Splits [word] into letter groups, longest match first.
  static List<String> chunk(String word) {
    final w = word.toLowerCase().replaceAll(RegExp(r"[^a-z]"), '');
    final out = <String>[];
    int i = 0;
    while (i < w.length) {
      // Silent final "e": "cake", "home". Skip it rather than voicing it.
      if (i == w.length - 1 && w[i] == 'e' && w.length > 2) {
        final prev = w[i - 1];
        if (!'aeiou'.contains(prev)) break;
      }
      String? hit;
      for (final len in const [3, 2, 1]) {
        if (i + len <= w.length) {
          final piece = w.substring(i, i + len);
          if (_graphemes.containsKey(piece)) {
            hit = piece;
            break;
          }
        }
      }
      if (hit == null) {
        i++;
        continue;
      }
      out.add(hit);
      i += hit.length;
    }
    return out;
  }

  /// Builds a playable sound sequence for [word] from the shared phoneme
  /// inventory. Returns an empty list if too few letters could be mapped —
  /// better to stay silent than to sound out half a word.
  static List<WordSound> forWord(
      String word,
      Map<String, WordSound> phonemes,
      ) {
    if (phonemes.isEmpty) return const [];
    final pieces = chunk(word);
    if (pieces.isEmpty) return const [];

    final sounds = <WordSound>[];
    var covered = 0;
    for (int i = 0; i < pieces.length; i++) {
      final piece = pieces[i];
      final wanted = _graphemes[piece];
      if (wanted == null) continue;

      var gotAll = true;
      final forThisPiece = <WordSound>[];
      for (final symbol in wanted) {
        WordSound? found = phonemes[ActivityService.normalizeIpa(symbol)];
        if (found == null) {
          for (final alt in (_alternates[symbol] ?? const <String>[])) {
            found = phonemes[ActivityService.normalizeIpa(alt)];
            if (found != null) break;
          }
        }
        if (found == null || found.bestUrl == null) {
          gotAll = false;
          break;
        }
        forThisPiece.add(WordSound(
          position: sounds.length + forThisPiece.length + 1,
          grapheme: piece,
          ipaSymbol: found.ipaSymbol,
          displayLabel: found.displayLabel,
          isElongatable: found.isElongatable,
          isolatedUrl: found.isolatedUrl,
          heldUrl: found.heldUrl,
        ));
      }
      if (!gotAll) continue;
      sounds.addAll(forThisPiece);
      covered++;
    }

    // Every letter group must have a sound; a partial spell-out would say a
    // different word than the one on screen.
    if (covered < pieces.length) {
      debugPrint('[LetterSounds] "$word": only $covered/'
          '${pieces.length} letter groups have a sound — skipping');
      return const [];
    }
    debugPrint('[LetterSounds] "$word" -> '
        '${sounds.map((s) => '${s.grapheme}:${s.ipaSymbol}').join(' ')}');
    return sounds;
  }
}
