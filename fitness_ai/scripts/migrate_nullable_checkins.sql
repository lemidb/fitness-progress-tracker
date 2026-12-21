-- Make workout session check-ins optional so an unrecorded check-in is stored as NULL
-- instead of a fabricated 8/8/8. Run once in the Supabase SQL Editor BEFORE deploying
-- the API version that sends NULL check-ins (otherwise workout logging returns 503).
-- Existing CHECK constraints (value BETWEEN 1 AND 10) already allow NULL and are kept.

BEGIN;

ALTER TABLE public.workout_sessions
    ALTER COLUMN mood DROP NOT NULL,
    ALTER COLUMN mood DROP DEFAULT,
    ALTER COLUMN energy DROP NOT NULL,
    ALTER COLUMN energy DROP DEFAULT,
    ALTER COLUMN sleep_quality DROP NOT NULL,
    ALTER COLUMN sleep_quality DROP DEFAULT;

COMMIT;

-- OPTIONAL, review before running: historical rows cannot distinguish a genuine 8/8/8
-- check-in from the old server default. If you accept losing genuine 8/8/8 check-ins,
-- this clears the likely-fabricated values so recovery guidance stops treating them as real:
--
-- UPDATE public.workout_sessions
-- SET mood = NULL, energy = NULL, sleep_quality = NULL
-- WHERE mood = 8 AND energy = 8 AND sleep_quality = 8;
