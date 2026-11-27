-- Per-user training goals and preference fields used by profile and recommendations.
BEGIN;

CREATE TABLE IF NOT EXISTS public.user_training_profiles (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    goal VARCHAR(24) CHECK (goal IS NULL OR goal IN ('hypertrophy', 'fat_loss', 'recomp', 'strength')),
    age INTEGER CHECK (age IS NULL OR age BETWEEN 13 AND 120),
    biological_sex VARCHAR(24) CHECK (biological_sex IS NULL OR biological_sex IN ('male', 'female', 'other', 'prefer_not_to_say')),
    height_cm NUMERIC(6, 2) CHECK (height_cm IS NULL OR height_cm BETWEEN 50 AND 300),
    weekly_training_days INTEGER CHECK (weekly_training_days IS NULL OR weekly_training_days BETWEEN 1 AND 7),
    experience_level VARCHAR(24) CHECK (experience_level IS NULL OR experience_level IN ('beginner', 'intermediate', 'advanced')),
    training_style VARCHAR(32) CHECK (training_style IS NULL OR training_style IN ('full_body', 'upper_lower', 'push_pull_legs', 'circuit', 'other')),
    session_duration_min INTEGER CHECK (session_duration_min IS NULL OR session_duration_min BETWEEN 15 AND 300),
    available_equipment JSONB NOT NULL DEFAULT '[]'::jsonb,
    preferred_muscle_groups JSONB NOT NULL DEFAULT '[]'::jsonb,
    avoid_muscle_groups JSONB NOT NULL DEFAULT '[]'::jsonb,
    avoid_exercises JSONB NOT NULL DEFAULT '[]'::jsonb,
    bodyweight_kg NUMERIC(7, 2) CHECK (bodyweight_kg IS NULL OR bodyweight_kg BETWEEN 20 AND 300),
    injury_notes TEXT,
    unit_system VARCHAR(16) NOT NULL DEFAULT 'metric' CHECK (unit_system IN ('metric', 'imperial')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Upgrade profile tables created by an earlier version of this migration.
ALTER TABLE public.user_training_profiles
    ADD COLUMN IF NOT EXISTS age INTEGER CHECK (age IS NULL OR age BETWEEN 13 AND 120),
    ADD COLUMN IF NOT EXISTS biological_sex VARCHAR(24)
        CHECK (biological_sex IS NULL OR biological_sex IN ('male', 'female', 'other', 'prefer_not_to_say')),
    ADD COLUMN IF NOT EXISTS height_cm NUMERIC(6, 2)
        CHECK (height_cm IS NULL OR height_cm BETWEEN 50 AND 300),
    ADD COLUMN IF NOT EXISTS training_style VARCHAR(32)
        CHECK (training_style IS NULL OR training_style IN ('full_body', 'upper_lower', 'push_pull_legs', 'circuit', 'other')),
    ADD COLUMN IF NOT EXISTS session_duration_min INTEGER
        CHECK (session_duration_min IS NULL OR session_duration_min BETWEEN 15 AND 300),
    ADD COLUMN IF NOT EXISTS injury_notes TEXT;

ALTER TABLE public.user_training_profiles ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS user_training_profiles_owner_access ON public.user_training_profiles;
CREATE POLICY user_training_profiles_owner_access ON public.user_training_profiles
    FOR ALL TO authenticated
    USING (user_id = (SELECT auth.uid()))
    WITH CHECK (user_id = (SELECT auth.uid()));
REVOKE ALL ON TABLE public.user_training_profiles FROM anon, authenticated;

COMMIT;