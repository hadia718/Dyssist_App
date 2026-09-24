-- =============================================================
--  Adaptive Difficulty + Recommendation Engine — shared contract
--  Run this in the Supabase SQL Editor, top to bottom, once.
--
--  Creates:
--    skill_tags             the controlled vocabulary (the registry)
--    skill_tag_aliases      legacy value -> canonical tag, for the backfill
--    skill_activity_map_canonical  view over the existing skill_activity_map
--    child_recommendations  the cache the dashboards read
--
--  Changes:
--    activity_attempts.skill_tag is backfilled onto the vocabulary, and
--    values that are not skills at all (passage UUIDs, '', 'book_completed')
--    are set to NULL so they are invisible to both features.
--
--  Mirrors lib/services/skill_tags.dart. If a tag or an alias changes, it
--  changes in both files.
-- =============================================================


-- ─────────────────────────────────────────────────────────────
--  1. The registry
-- ─────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS skill_tags (
    tag           TEXT PRIMARY KEY,
    -- Parent-facing wording. The only form a parent ever sees; the tag
    -- itself is never rendered raw.
    display_name  TEXT NOT NULL,
    -- Coarse grouping for summary copy ("phonics", "writing"). Used for
    -- headline text only, never for the maths.
    domain        TEXT NOT NULL,
    is_active     BOOLEAN NOT NULL DEFAULT TRUE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO skill_tags (tag, display_name, domain) VALUES
    -- Phonological awareness
    ('pa_sound_counting',            'counting the sounds in a word',          'phonological_awareness'),
    ('pa_sound_isolation',           'hearing the first and last sound',       'phonological_awareness'),
    ('pa_sound_deletion',            'taking a sound out of a word',           'phonological_awareness'),
    ('pa_sound_substitution',        'swapping one sound for another',         'phonological_awareness'),
    ('pa_blending',                  'blending sounds into a word',            'phonological_awareness'),
    ('pa_rhyme',                     'rhyming words',                          'phonological_awareness'),

    -- Reading / decoding
    ('decoding_cvc',                 'three-sound words like "cat"',           'reading_decoding'),
    ('decoding_blend',               'letter blends like "bl" and "st"',       'reading_decoding'),
    ('decoding_chunk',               'spotting chunks inside a word',          'reading_decoding'),
    ('decoding_digraph_sh',          'the ''sh'' sound',                       'reading_decoding'),
    ('decoding_digraph_ch',          'the ''ch'' sound',                       'reading_decoding'),
    ('decoding_digraph_th',          'the ''th'' sound',                       'reading_decoding'),
    ('decoding_digraph_wh',          'the ''wh'' sound',                       'reading_decoding'),
    ('decoding_digraph_ck',          'the ''ck'' sound',                       'reading_decoding'),
    ('decoding_digraph_ng',          'the ''ng'' sound',                       'reading_decoding'),
    ('decoding_long_vowel',          'long vowel sounds',                      'reading_decoding'),
    ('decoding_syllables',           'breaking words into syllables',          'reading_decoding'),
    ('decoding_passage_fluency',     'reading a whole passage smoothly',       'reading_decoding'),

    -- Spelling / encoding
    ('spelling_sound_to_letter',     'writing the letters for a sound',        'spelling_encoding'),
    ('spelling_pattern',             'common spelling patterns',               'spelling_encoding'),

    -- Morphology
    ('morphology_compound',          'compound words like "sunflower"',        'morphology'),
    ('morphology_prefix',            'prefixes like "un-" and "re-"',          'morphology'),
    ('morphology_suffix',            'suffixes like "-ful" and "-less"',       'morphology'),
    ('morphology_stacked_affix',     'words with both a prefix and a suffix',  'morphology'),

    -- Sight words
    ('sight_word_recall',            'reading tricky words on sight',          'sight_word_recognition'),
    ('sight_word_reversal',          'letters that flip, like b and d',        'sight_word_recognition'),
    ('sight_word_letter_swap',       'letters in the wrong order',             'sight_word_recognition'),
    ('sight_word_similar_shape',     'words that look alike',                  'sight_word_recognition'),

    -- Handwriting
    ('handwriting_capital_formation',   'forming capital letters',                  'handwriting'),
    ('handwriting_lowercase_formation', 'forming lowercase letters',                'handwriting'),
    ('handwriting_tricky_pair',         'letter pairs that are easy to mix up',     'handwriting'),
    ('handwriting_harder_letter',       'the harder letter shapes',                 'handwriting'),
    ('handwriting_joining',             'joining letters up',                       'handwriting'),
    ('handwriting_word_writing',        'writing whole words',                      'handwriting'),
    ('handwriting_sentence_writing',    'writing whole sentences',                  'handwriting'),

    -- Comprehension & vocabulary
    ('comprehension_cloze',          'choosing the word that fits the sentence', 'comprehension'),
    ('comprehension_odd_one_out',    'finding the word that doesn''t belong',    'comprehension'),
    ('vocab_category_sort',          'sorting words into groups',                'vocabulary'),
    ('vocab_word_web',               'linking related words',                    'vocabulary')
ON CONFLICT (tag) DO UPDATE
    SET display_name = EXCLUDED.display_name,
        domain       = EXCLUDED.domain;


-- ─────────────────────────────────────────────────────────────
--  2. Legacy value -> canonical tag
--
--  Only exact, whole-value matches live here. The prefix families
--  ('compound_%', 'prefix_%', 'chunk_%' …) are handled by the backfill
--  below, because listing one row per word is exactly the mess this
--  migration exists to remove.
-- ─────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS skill_tag_aliases (
    legacy_value  TEXT PRIMARY KEY,
    tag           TEXT REFERENCES skill_tags(tag) ON DELETE CASCADE
    -- NULL tag = "this was never a skill"; the backfill nulls those rows out.
);

INSERT INTO skill_tag_aliases (legacy_value, tag) VALUES
    ('counting',                 'pa_sound_counting'),
    ('isolation',                'pa_sound_isolation'),
    ('deletion',                 'pa_sound_deletion'),
    ('final_deletion',           'pa_sound_deletion'),
    ('blend_initial_deletion',   'pa_sound_deletion'),
    ('bridge_deletion_initial',  'pa_sound_deletion'),
    ('bridge_deletion_final',    'pa_sound_deletion'),
    ('internal_deletion',        'pa_sound_deletion'),
    ('substitution',             'pa_sound_substitution'),
    ('blending',                 'pa_blending'),

    -- 'scan' and 'scanning' were the same skill under two names.
    ('scan',                     'decoding_chunk'),
    ('scanning',                 'decoding_chunk'),
    ('structural_scan',          'decoding_chunk'),
    ('word_level',               'decoding_chunk'),

    ('rhyme_general',            'pa_rhyme'),
    ('cvc_full_support',         'decoding_cvc'),
    ('cloze_comprehension',      'comprehension_cloze'),

    ('capital_formation',        'handwriting_capital_formation'),
    ('lowercase_formation',      'handwriting_lowercase_formation'),
    ('tricky_pair',              'handwriting_tricky_pair'),
    ('harder_letter',            'handwriting_harder_letter'),
    ('joining',                  'handwriting_joining'),
    ('word_writing',             'handwriting_word_writing'),
    ('word_bridge',              'handwriting_word_writing'),
    ('sentence_writing',         'handwriting_sentence_writing'),

    ('reversal',                 'sight_word_reversal'),
    ('letter_swap',              'sight_word_letter_swap'),
    ('similar_shape',            'sight_word_similar_shape'),

    -- Not skills. Kept here so the intent is recorded rather than implied.
    ('book_completed',           NULL),
    ('general',                  NULL),
    ('none',                     NULL),
    ('n/a',                      NULL)
ON CONFLICT (legacy_value) DO UPDATE SET tag = EXCLUDED.tag;


-- ─────────────────────────────────────────────────────────────
--  3. Which activity teaches which skill
--
--  Uses the EXISTING skill_activity_map (skill_tag, activity_id,
--  activity_code, level_number). Its rows are kept as they are; the games
--  it did not cover yet go in skill_activity_map_extra. Old rows use
--  older names (cvc_short_a, rhyme_en, digraph_sh …), so the engine reads
--  both through skill_activity_map_canonical, a view created in
--  step 6 once canonical_skill_tag() exists.
-- ─────────────────────────────────────────────────────────────

-- skill_activity_map is an existing VIEW (not insertable), so the games
-- it does not cover live in this small table. The engine reads both.
CREATE TABLE IF NOT EXISTS skill_activity_map_extra (
    tag            TEXT NOT NULL REFERENCES skill_tags(tag) ON DELETE CASCADE,
    activity_code  TEXT NOT NULL,
    level_number   INTEGER NOT NULL DEFAULT 1 CHECK (level_number BETWEEN 1 AND 3),
    PRIMARY KEY (tag, activity_code)
);

INSERT INTO skill_activity_map_extra (tag, activity_code, level_number)
SELECT v.tag, v.code, v.lvl
  FROM (VALUES
    ('pa_sound_counting',              'sound_detective',   1),
    ('pa_sound_isolation',             'sound_detective',   1),
    ('pa_sound_deletion',              'sound_detective',   2),
    ('pa_sound_substitution',          'sound_detective',   3),
    ('pa_blending',                    'sound_smash',       1),
    ('pa_rhyme',                       'rhyme_match',       1),

    ('decoding_cvc',                   'sound_smash',       1),
    ('decoding_cvc',                   'monster_names',     1),
    ('decoding_blend',                 'sound_smash',       2),
    ('decoding_chunk',                 'pattern_detective', 1),
    ('decoding_digraph_sh',            'sound_smash',       2),
    ('decoding_digraph_sh',            'pattern_detective', 1),
    ('decoding_digraph_ch',            'sound_smash',       2),
    ('decoding_digraph_ch',            'pattern_detective', 1),
    ('decoding_digraph_th',            'sound_smash',       2),
    ('decoding_digraph_th',            'pattern_detective', 1),
    ('decoding_digraph_wh',            'pattern_detective', 1),
    ('decoding_digraph_ck',            'pattern_detective', 1),
    ('decoding_digraph_ng',            'pattern_detective', 1),
    ('decoding_long_vowel',            'monster_names',     2),
    ('decoding_syllables',             'pattern_detective', 2),
    ('decoding_passage_fluency',       'beat_your_score',   1),

    ('spelling_sound_to_letter',       'sound_to_spell',    1),
    ('spelling_pattern',               'sound_to_spell',    2),

    ('morphology_compound',            'word_vines',        1),
    ('morphology_prefix',              'word_machine',      1),
    ('morphology_suffix',              'word_machine',      1),
    ('morphology_stacked_affix',       'word_machine',      3),

    ('sight_word_recall',              'sight_word_flash',  1),
    ('sight_word_reversal',            'sight_word_flash',  1),
    ('sight_word_letter_swap',         'sight_word_flash',  1),
    ('sight_word_similar_shape',       'sight_word_flash',  1),

    ('handwriting_joining',            'letter_trace',      3),

    ('comprehension_odd_one_out',      'odd_one_out',       1),
    ('vocab_category_sort',            'word_vines',        1),
    ('vocab_word_web',                 'word_vines',        2)
  ) AS v(tag, code, lvl)
ON CONFLICT (tag, activity_code) DO UPDATE SET level_number = EXCLUDED.level_number;


-- ─────────────────────────────────────────────────────────────
--  4. The only new table: the recommendation cache
--
--  One current row per child. Written only by the recommendation backend,
--  on session completion. Dashboards read it and never recompute.
-- ─────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS child_recommendations (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    child_id       UUID NOT NULL UNIQUE REFERENCES children(id) ON DELETE CASCADE,

    -- 'ok' | 'insufficient_data' | 'all_mastered'. The two non-'ok' values
    -- are normal states with their own cards, not errors.
    status         TEXT NOT NULL DEFAULT 'ok'
                   CHECK (status IN ('ok', 'insufficient_data', 'all_mastered')),

    -- Null whenever status <> 'ok'.
    skill_tag      TEXT REFERENCES skill_tags(tag) ON DELETE SET NULL,
    activity_code  TEXT,
    level_number   INTEGER CHECK (level_number BETWEEN 1 AND 3),

    reason_short   TEXT,
    reason_detail  TEXT,

    -- The numbers behind the recommendation: accuracy, attempts_counted,
    -- window, last_attempt_at, and the full ranked list. This is what makes
    -- the "Why?" explanation auditable — every figure in the popup has to
    -- be traceable to here, and none may be invented by the model.
    metrics        JSONB NOT NULL DEFAULT '{}'::jsonb,

    computed_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_child_recommendations_child
    ON child_recommendations (child_id);


-- ─────────────────────────────────────────────────────────────
--  5. Row Level Security
--
--  The registry tables are reference data — readable by any signed-in user,
--  writable only by the service role (which bypasses RLS).
-- ─────────────────────────────────────────────────────────────

ALTER TABLE skill_tags          ENABLE ROW LEVEL SECURITY;
ALTER TABLE skill_tag_aliases   ENABLE ROW LEVEL SECURITY;
ALTER TABLE skill_activity_map_extra ENABLE ROW LEVEL SECURITY;
ALTER TABLE child_recommendations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Read skill registry" ON skill_tags;
CREATE POLICY "Read skill registry" ON skill_tags
    FOR SELECT TO authenticated USING (TRUE);

DROP POLICY IF EXISTS "Read skill aliases" ON skill_tag_aliases;
CREATE POLICY "Read skill aliases" ON skill_tag_aliases
    FOR SELECT TO authenticated USING (TRUE);

-- A parent reads their own child's recommendation. Nobody writes from the
-- app — the backend writes with the service role key, which bypasses RLS.
-- One writer per table, as per Rule 3 of the shared contract.
DROP POLICY IF EXISTS "Parents read own child recommendation" ON child_recommendations;
CREATE POLICY "Parents read own child recommendation" ON child_recommendations
    FOR SELECT TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM children c
            WHERE c.id = child_recommendations.child_id
              AND c.parent_id = auth.uid()
        )
    );


-- ─────────────────────────────────────────────────────────────
--  6. Backfill activity_attempts.skill_tag onto the vocabulary
--
--  IMPORTANT: this touches activity_attempts ONLY.
--
--  activity_words.skill_tag is deliberately left alone — it doubles as
--  content-linking machinery that several games read at runtime
--  (letter_trace keys its per-level category targets off it,
--  pattern_detective looks up 'chunk_th' rows, beat_your_score carries
--  passage ids there). Rewriting it would break those games. Going
--  forward, ActivityService.logAttempt canonicalises on the way in, so
--  attempts land canonical without the content column having to change.
--
--  Open decision #3 was "remap or exclude the junk". This remaps what
--  carries real signal (the per-word compound tags, the duplicate scan
--  names) and nulls out what never did (passage UUIDs, '', events).
-- ─────────────────────────────────────────────────────────────

-- Keep a copy of the original values so this is reversible.
CREATE TABLE IF NOT EXISTS activity_attempts_skill_tag_backup AS
    SELECT id, skill_tag AS original_skill_tag, now() AS backed_up_at
    FROM activity_attempts
    WHERE FALSE;

INSERT INTO activity_attempts_skill_tag_backup (id, original_skill_tag, backed_up_at)
    SELECT a.id, a.skill_tag, now()
    FROM activity_attempts a
    WHERE NOT EXISTS (
        SELECT 1 FROM activity_attempts_skill_tag_backup b WHERE b.id = a.id
    );

-- The same rules as SkillTags.canonicalize() in Dart, in the same order.
-- STABLE, not IMMUTABLE: it reads skill_tags and skill_tag_aliases, so its
-- result changes when the registry does.
CREATE OR REPLACE FUNCTION canonical_skill_tag(raw TEXT)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v      TEXT;
    chunk  TEXT;
    mapped TEXT;
BEGIN
    IF raw IS NULL THEN RETURN NULL; END IF;
    v := lower(btrim(raw));
    IF v = '' THEN RETURN NULL; END IF;

    -- A level is not part of a skill's identity: 'decoding_cvc:L2'.
    v := regexp_replace(v, ':l[0-9]+$', '');

    -- Namespace prefix: 'sight_word:reversal'.
    IF v LIKE 'sight_word:%' THEN
        v := substring(v FROM length('sight_word:') + 1);
        IF v = '' THEN RETURN 'sight_word_recall'; END IF;
    END IF;

    IF v = '' THEN RETURN NULL; END IF;

    -- A passage UUID is not a skill.
    IF v ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
        RETURN NULL;
    END IF;

    -- Already canonical.
    IF EXISTS (SELECT 1 FROM skill_tags WHERE tag = v) THEN
        RETURN v;
    END IF;

    -- Exact alias (including the deliberate NULLs for non-skills).
    -- Uses PL/pgSQL's built-in FOUND, which is true whenever a row matched,
    -- even when that row's tag is NULL.
    SELECT a.tag INTO mapped
      FROM skill_tag_aliases a WHERE a.legacy_value = v;
    IF FOUND THEN RETURN mapped; END IF;

    -- Prefix families.
    IF v LIKE 'compound\_%'  THEN RETURN 'morphology_compound';       END IF;
    IF v LIKE 'stacked\_%'   THEN RETURN 'morphology_stacked_affix';  END IF;
    IF v LIKE 'prefix\_%'    THEN RETURN 'morphology_prefix';         END IF;
    IF v LIKE 'suffix\_%'    THEN RETURN 'morphology_suffix';         END IF;
    IF v LIKE 'rhyme\_%'     THEN RETURN 'pa_rhyme';                  END IF;
    IF v LIKE 'cloze\_%'     THEN RETURN 'comprehension_cloze';       END IF;
    IF v LIKE 'cvc%'         THEN RETURN 'decoding_cvc';              END IF;
    IF v LIKE 'blend\_%'     THEN RETURN 'decoding_blend';            END IF;
    IF v LIKE 'category\_%'  THEN RETURN 'vocab_category_sort';       END IF;
    IF v LIKE 'word\_web\_%' THEN RETURN 'vocab_word_web';            END IF;
    IF v LIKE 'sight\_word\_%' THEN RETURN 'sight_word_recall';       END IF;

    IF v LIKE 'chunk\_%' OR v LIKE 'digraph\_%' THEN
        chunk := substring(v FROM position('_' IN v) + 1);
        RETURN CASE chunk
            WHEN 'sh' THEN 'decoding_digraph_sh'
            WHEN 'ch' THEN 'decoding_digraph_ch'
            WHEN 'th' THEN 'decoding_digraph_th'
            WHEN 'wh' THEN 'decoding_digraph_wh'
            WHEN 'ck' THEN 'decoding_digraph_ck'
            WHEN 'ng' THEN 'decoding_digraph_ng'
            ELSE 'decoding_chunk'
        END;
    END IF;

    -- Odd One Out builds '<sentence-prefix>_slot_03'.
    IF v LIKE '%\_slot\_%' THEN RETURN 'comprehension_odd_one_out'; END IF;

    -- Unrecognised: content or an event, not a skill. Dropping it is the
    -- point — an unknown value ranked as a weakness is how a parent ends up
    -- being told their child is weak at a UUID.
    RETURN NULL;
END;
$$;

-- Non-skills become NULL, and the app now inserts NULL for them too
-- (SkillTags.canonicalize), so the column must allow it.
ALTER TABLE activity_attempts
    ALTER COLUMN skill_tag DROP NOT NULL;

UPDATE activity_attempts
   SET skill_tag = canonical_skill_tag(skill_tag)
 WHERE skill_tag IS DISTINCT FROM canonical_skill_tag(skill_tag);

-- From here on the column only ever holds a registry tag or NULL.
ALTER TABLE activity_attempts
    DROP CONSTRAINT IF EXISTS activity_attempts_skill_tag_fkey;
ALTER TABLE activity_attempts
    ADD CONSTRAINT activity_attempts_skill_tag_fkey
    FOREIGN KEY (skill_tag) REFERENCES skill_tags(tag) ON DELETE SET NULL;

-- The Recommendation Engine's hot path: newest attempts for one child,
-- filtered by skill.
CREATE INDEX IF NOT EXISTS idx_activity_attempts_skill_tag
    ON activity_attempts (skill_tag, attempted_at DESC)
    WHERE skill_tag IS NOT NULL;

-- The existing skill_activity_map, seen through the vocabulary. Several
-- old tags collapse onto one (cvc_short_a/e/i/o/u -> decoding_cvc), so keep
-- the lowest level per (tag, activity). Lower level = tried first.
CREATE OR REPLACE VIEW skill_activity_map_canonical AS
SELECT u.tag,
       u.activity_code,
       MIN(u.level_number) AS min_level,
       MIN(u.level_number) AS priority
  FROM (
        SELECT canonical_skill_tag(m.skill_tag) AS tag, m.activity_code, m.level_number
          FROM skill_activity_map m
        UNION ALL
        SELECT e.tag, e.activity_code, e.level_number
          FROM skill_activity_map_extra e
       ) u
 WHERE u.tag IS NOT NULL
 GROUP BY 1, 2;


-- ─────────────────────────────────────────────────────────────
--  7. Verification — run these after the migration
-- ─────────────────────────────────────────────────────────────

-- a) Anything still unmapped? Expect zero rows. Any row here is a tag a
--    game writes that the registry doesn't know about yet: add it to
--    skill_tags AND to lib/services/skill_tags.dart, then re-run step 6.
--
-- SELECT b.original_skill_tag, count(*) AS rows_dropped
--   FROM activity_attempts_skill_tag_backup b
--   JOIN activity_attempts a ON a.id = b.id
--  WHERE a.skill_tag IS NULL
--    AND b.original_skill_tag IS NOT NULL
--    AND b.original_skill_tag <> ''
--  GROUP BY 1 ORDER BY 2 DESC;

-- b) What the engine can now see, and whether each skill clears the
--    8-attempt minimum.
--
-- SELECT a.skill_tag, t.display_name, count(*) AS attempts
--   FROM activity_attempts a
--   JOIN skill_tags t ON t.tag = a.skill_tag
--  GROUP BY 1, 2 ORDER BY 3 DESC;

-- c) Every registered skill should be reachable through some activity.
--    Expect zero rows.
--
-- SELECT t.tag FROM skill_tags t
--  WHERE t.is_active
--    AND NOT EXISTS (SELECT 1 FROM skill_activity_map_canonical m WHERE m.tag = t.tag);
