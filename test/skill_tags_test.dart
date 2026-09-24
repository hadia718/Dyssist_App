// Guards the controlled vocabulary.
//
// Both features and the backend key off `skill_tag`, so the value that lands
// in `activity_attempts` has to be a registry tag or nothing at all. These
// tests pin the cases that were actually wrong in the codebase before the
// vocabulary existed — a passage UUID in the skill column, one tag per word,
// two names for the same skill — because those are the ones that would
// otherwise creep back in and quietly tell a parent their child is weak at
// a UUID.
//
// The rules here are mirrored by canonical_skill_tag() in
// supabase_scripts/recommendation_engine_migration.sql. If one changes, both
// change, or a backfilled row and a freshly written one stop agreeing.

import 'package:flutter_test/flutter_test.dart';

import 'package:dyssist/services/skill_tags.dart';

void main() {
  group('canonicalize — values that are not skills', () {
    test('a passage UUID is dropped, not ranked', () {
      // beat_your_score used to write `_passage!.id` into skill_tag.
      expect(
        SkillTags.canonicalize('7c9e6679-7425-40de-944b-e07fc1f90ae7'),
        isNull,
      );
    });

    test('an empty or whitespace tag is dropped', () {
      expect(SkillTags.canonicalize(''), isNull);
      expect(SkillTags.canonicalize('   '), isNull);
      expect(SkillTags.canonicalize(null), isNull);
    });

    test('an event is not a skill', () {
      // Reading Time logs 'book_completed'. Kept as a skill it would sit at a
      // permanent 100% and crowd out everything real.
      expect(SkillTags.canonicalize('book_completed'), isNull);
    });

    test('an unrecognised value is dropped rather than guessed at', () {
      expect(SkillTags.canonicalize('whatever_this_is'), isNull);
    });
  });

  group('canonicalize — collapsing the drift', () {
    test("'scan' and 'scanning' were one skill under two names", () {
      expect(SkillTags.canonicalize('scan'), SkillTags.decodingChunk);
      expect(SkillTags.canonicalize('scanning'), SkillTags.decodingChunk);
    });

    test('one tag per word collapses to the skill the word teaches', () {
      // There were ~15 of these, where the skill is just "compound words".
      for (final w in ['compound_butterfly', 'compound_cupcake', 'compound_rainbow']) {
        expect(SkillTags.canonicalize(w), SkillTags.morphologyCompound,
            reason: '$w should not be its own skill');
      }
    });

    test('the five deletion sub-types are one measurable skill', () {
      for (final t in [
        'final_deletion',
        'blend_initial_deletion',
        'bridge_deletion_initial',
        'bridge_deletion_final',
        'internal_deletion',
      ]) {
        expect(SkillTags.canonicalize(t), SkillTags.paSoundDeletion);
      }
    });

    test('affix families collapse by kind', () {
      expect(SkillTags.canonicalize('prefix_un'), SkillTags.morphologyPrefix);
      expect(SkillTags.canonicalize('suffix_ness'), SkillTags.morphologySuffix);
      expect(SkillTags.canonicalize('stacked_un_able'),
          SkillTags.morphologyStackedAffix);
    });
  });

  group('canonicalize — composite forms built at the call site', () {
    test('a level is not part of a skill identity', () {
      // sound_to_spell writes '<tag>:L2'. The same skill at two levels is
      // still one skill, or the window never fills.
      expect(SkillTags.canonicalize('decoding_cvc:L2'), SkillTags.decodingCvc);
      expect(SkillTags.canonicalize('decoding_cvc:l3'), SkillTags.decodingCvc);
    });

    test('a namespace prefix is stripped', () {
      // star_catcher writes 'sight_word:<confusion type>'.
      expect(SkillTags.canonicalize('sight_word:reversal'),
          SkillTags.sightWordReversal);
      expect(SkillTags.canonicalize('sight_word:letter_swap'),
          SkillTags.sightWordLetterSwap);
    });

    test('odd_one_out slot tags map to the skill, not the sentence', () {
      expect(SkillTags.canonicalize('the_cat_sat_slot_03'),
          SkillTags.comprehensionOddOneOut);
    });

    test('chunks worth measuring get their own tag; the rest pool', () {
      expect(SkillTags.canonicalize('chunk_sh'), SkillTags.decodingDigraphSh);
      expect(SkillTags.canonicalize('chunk_th'), SkillTags.decodingDigraphTh);
      // A rare chunk on its own would never reach the 8-attempt minimum.
      expect(SkillTags.canonicalize('chunk_ought'), SkillTags.decodingChunk);
    });
  });

  group('canonicalize — stability', () {
    test('is idempotent: canonical in, canonical out', () {
      for (final tag in SkillTags.registry.keys) {
        expect(SkillTags.canonicalize(tag), tag,
            reason: '$tag must survive a second pass unchanged');
      }
    });

    test('case and padding do not create a second version of a skill', () {
      expect(SkillTags.canonicalize('  Prefix_Un  '),
          SkillTags.morphologyPrefix);
    });

    test('every result is a registered tag', () {
      const inputs = [
        'counting', 'isolation', 'substitution', 'rhyme_general',
        'cvc_full_support', 'cloze_comprehension', 'capital_formation',
        'tricky_pair', 'harder_letter', 'joining', 'word_bridge',
        'sentence_writing', 'category_animals', 'word_web_food',
        'chunk_ing', 'compound_snowman', 'sight_word:similar_shape',
      ];
      for (final raw in inputs) {
        final tag = SkillTags.canonicalize(raw);
        expect(tag, isNotNull, reason: '$raw lost its mapping');
        expect(SkillTags.isRegistered(tag), isTrue,
            reason: '$raw mapped to "$tag", which is not in the registry');
      }
    });
  });

  group('registry', () {
    test('no tag is ever shown raw', () {
      for (final entry in SkillTags.registry.entries) {
        expect(entry.value.displayName, isNotEmpty);
        expect(entry.value.displayName, isNot(contains('_')),
            reason: '${entry.key} has a machine-looking display name');
      }
    });

    test('an unknown tag still renders as words, never as a key', () {
      expect(SkillTags.displayName('some_unknown_tag'), 'some unknown tag');
      expect(SkillTags.displayName(null), 'this skill');
    });
  });

  group('SkillBands', () {
    test('the boundaries are where the contract puts them', () {
      // < 60 struggling, 60-84 developing, >= 85 mastered.
      expect(SkillBands.bandFor(59, 20), SkillBands.bandStruggling);
      expect(SkillBands.bandFor(60, 20), SkillBands.bandDeveloping);
      expect(SkillBands.bandFor(84, 20), SkillBands.bandDeveloping);
      expect(SkillBands.bandFor(85, 20), SkillBands.bandMastered);
    });

    test('thin evidence is its own answer, not a low score', () {
      // 0% off 7 attempts must not read as "struggling" — that is how a new
      // child gets labelled on no evidence.
      expect(SkillBands.bandFor(0, 7), SkillBands.bandNoData);
      expect(SkillBands.bandFor(100, 7), SkillBands.bandNoData);
      expect(SkillBands.bandFor(0, 8), SkillBands.bandStruggling);
    });

    test('the session pass mark is not a skill band', () {
      // passPercent (70) governs level unlocking only. If it leaked into the
      // bands, the same 78% would be a fail on the map and "fine" on the
      // dashboard — the exact contradiction the contract forbids.
      expect(SkillBands.bandFor(78, 20), SkillBands.bandDeveloping);
    });
  });
}
