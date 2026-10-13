BEGIN;

-- 1) Finalize the single real skill -> activity mapping table.
-- Drop the dependent view first; this is why dropping skill_activity_map
-- directly previously failed.
DROP VIEW IF EXISTS public.skill_activity_map_canonical;
DROP VIEW IF EXISTS public.skill_activity_map;

DO $$
BEGIN
  IF to_regclass('public.skill_activity_map_new') IS NOT NULL
     AND to_regclass('public.skill_activity_map') IS NULL THEN
    ALTER TABLE public.skill_activity_map_new RENAME TO skill_activity_map;
  END IF;
END $$;

-- 2) Persist the richer per-child/per-skill learner model.
CREATE TABLE IF NOT EXISTS public.child_skill_state (
  child_id uuid NOT NULL REFERENCES public.children(id) ON DELETE CASCADE,
  skill_tag text NOT NULL REFERENCES public.skill_tags(tag) ON UPDATE CASCADE,
  attempts_counted integer NOT NULL DEFAULT 0,
  raw_accuracy integer,
  mastery_score integer,
  independent_accuracy integer,
  hint_rate integer,
  median_response_time_ms integer,
  recent_accuracy integer,
  previous_accuracy integer,
  trend_delta integer,
  confidence double precision NOT NULL DEFAULT 0,
  band text NOT NULL DEFAULT 'insufficient_data',
  priority_score double precision NOT NULL DEFAULT 0,
  last_attempt_at timestamptz,
  error_profile jsonb NOT NULL DEFAULT '[]'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (child_id, skill_tag)
);

CREATE INDEX IF NOT EXISTS idx_child_skill_state_child_priority
  ON public.child_skill_state (child_id, priority_score DESC);
CREATE INDEX IF NOT EXISTS idx_child_skill_state_skill
  ON public.child_skill_state (skill_tag);

-- 3) Store gameplay/content grouping on attempts when the game has it.
-- This lets two children with the same headline accuracy still have different
-- error fingerprints (for example different rhyme families/categories/chunks).
ALTER TABLE public.activity_attempts
  ADD COLUMN IF NOT EXISTS content_key text;
CREATE INDEX IF NOT EXISTS idx_activity_attempts_content_key
  ON public.activity_attempts (content_key)
  WHERE content_key IS NOT NULL;

-- 4) Old mapping layers are no longer authoritative after the real table is live.
DROP TABLE IF EXISTS public.skill_activity_map_extra;
DROP TABLE IF EXISTS public.skill_tag_aliases;
DROP FUNCTION IF EXISTS public.canonical_skill_tag(text);

COMMIT;
