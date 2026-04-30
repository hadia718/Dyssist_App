-- =============================================================
--  Writing Assessments Table
--  Run this in Supabase SQL Editor
-- =============================================================

CREATE TABLE IF NOT EXISTS writing_assessments (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    -- Who took the assessment
    parent_id           UUID REFERENCES profiles(id) ON DELETE CASCADE,
    child_id            UUID REFERENCES children(id) ON DELETE SET NULL,
    child_name          TEXT,
    child_age           INTEGER,

    -- Model prediction
    prediction          TEXT NOT NULL CHECK (prediction IN ('dyslexic', 'normal')),
    dyslexia_probability FLOAT NOT NULL,
    risk_level          TEXT NOT NULL,
    risk_color          TEXT,

    -- 7 extracted features (stored as JSON)
    features            JSONB,
    feature_flags       JSONB,
    flagged_count       INTEGER DEFAULT 0,

    -- Explanation
    summary             TEXT,

    -- Image metadata
    image_quality       TEXT DEFAULT 'good',
    image_url           TEXT,  -- optional: Supabase Storage URL if image is saved

    created_at          TIMESTAMPTZ DEFAULT now()
);

-- ── Row Level Security ────────────────────────────────────────

ALTER TABLE writing_assessments ENABLE ROW LEVEL SECURITY;

-- Parents can only see and manage their own records
CREATE POLICY "Parents can manage own writing assessments"
    ON writing_assessments
    FOR ALL
    USING (auth.uid() = parent_id);

-- ── Indexes ───────────────────────────────────────────────────

CREATE INDEX IF NOT EXISTS idx_writing_assessments_parent_id
    ON writing_assessments (parent_id);

CREATE INDEX IF NOT EXISTS idx_writing_assessments_child_id
    ON writing_assessments (child_id);

CREATE INDEX IF NOT EXISTS idx_writing_assessments_created_at
    ON writing_assessments (created_at DESC);

-- ── Verification query ────────────────────────────────────────
-- Run this to confirm the table was created:
-- SELECT column_name, data_type FROM information_schema.columns
-- WHERE table_name = 'writing_assessments';
