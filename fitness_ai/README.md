# Fitness AI API

FastAPI is the business API for Fitness AI. Supabase Auth provides registered-user identity, and Supabase PostgreSQL stores the exercise catalog, workout sessions, exercise entries, and individual sets. Mobile clients authenticate with Supabase, then send the Supabase access token to this API. The API derives user ownership from the validated token; clients must not send a `user_id` for workout operations.

The MVP uses manual, Supabase-backed calendar events. Google Calendar synchronization is deferred and not exposed to the mobile app.

## Local Setup

Use Python 3.12 and the existing project environment on Windows:

```powershell
myenv312\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
```

Configure `.env` with:

- `SUPABASE_URL`: project URL.
- `SUPABASE_ANON_KEY`: Supabase public/anon key used to validate access tokens.
- `DATABASE_URL`: Supabase PostgreSQL connection string using `postgresql+asyncpg`. For Supabase's transaction pooler, use SSL as shown in `.env.example`; the API disables the asyncpg statement cache itself.

Before starting the API, run [`scripts/migrate_supabase_workouts.sql`](scripts/migrate_supabase_workouts.sql) once in the Supabase SQL Editor. It preserves existing workout/history tables under `legacy_*` names, creates normalized session/log/set tables, and removes direct anonymous/authenticated table access. It does not delete Supabase Auth users. Review and back up the legacy tables before later dropping them.

Then run [`scripts/migrate_supabase_calendar.sql`](scripts/migrate_supabase_calendar.sql) once. It preserves unowned legacy calendar rows in a locked-down `legacy_calendar_events` table, creates the UUID-owned calendar and connection tables, and installs owner-scoped RLS. Existing legacy events are intentionally not assigned to a user because their ownership cannot be established reliably.

Run [`scripts/migrate_user_training_profiles.sql`](scripts/migrate_user_training_profiles.sql) to create the UUID-owned profile-preferences table and owner policy used by training recommendations.

Run [`scripts/migrate_nullable_checkins.sql`](scripts/migrate_nullable_checkins.sql) once **before deploying** the API version that stores unrecorded check-ins as `NULL`; until it is applied, workout logging without a full mood/energy/sleep check-in fails with `503`. Its optional, commented-out backfill clears historical `8/8/8` rows that were likely server defaults.

Manually run [`scripts/migrate_account_deletion.sql`](scripts/migrate_account_deletion.sql) in the Supabase SQL Editor for your project to audit references to `auth.users` and make every application-owned public foreign key that references it cascade on account deletion; adding the file to this repository does not apply it to Supabase. Configure `SUPABASE_SERVICE_ROLE_KEY` on the server only; it is used exclusively by the authenticated account-deletion endpoint. `DELETE /api/v1/auth/account` removes the signed-in user's Auth identity and data. A mobile client may first offer `GET /api/v1/workout/export`; exporting is optional and independent of deletion.

Phase 2 server configuration may include `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_OAUTH_CLIENT_SECRET` (if required by the OAuth client), `GOOGLE_CALENDAR_ID` (defaults to `primary`), `GEMINI_API_KEY`, `GEMINI_MODEL` (defaults to `gemini-3.8-flash`), and `GEMINI_FALLBACK_MODEL` (defaults to `gemini-3.5-flash-lite`). Form analysis requests use low thinking overhead and make up to three retries, taking turns between the two models, when Google is busy or has retired one of them. If there is no answer after 45 seconds, the fallback model is asked as well and the first answer is used. Never put these values in Flutter. To enable live form analysis, create a Gemini API key in [Google AI Studio](https://aistudio.google.com/apikey), enable the Gemini API for the associated Google project, set `GEMINI_API_KEY` in the backend `.env`, and restart FastAPI. Check both models are available to that key/project if Google returns a model-not-found or permission error. For quota-independent endpoint testing, set `GEMINI_MOCK_MODE=true` in a non-production environment; responses are explicitly labeled as mock and this option is rejected in production. Calendar sync requires Google Calendar read access; live form analysis returns `503` until the Gemini key is configured.

The app checks database connectivity at startup. It does not create or migrate production tables automatically.

```powershell
myenv312\Scripts\python.exe -m uvicorn src.main:app --reload --host 0.0.0.0 --port 8000
```

Swagger UI is available at `http://localhost:8000/docs` in development; health is at `http://localhost:8000/health`.

## Docker

Set the same Supabase values in `.env`, then run:

```powershell
docker compose up --build -d
```

Compose no longer starts a second PostgreSQL database. Redis is retained for the deferred worker phase.

## Public MVP Deployment (Render)

The repository includes [`render.yaml`](../render.yaml) at the repository root (with `rootDir: fitness_ai`), which configures a native Python web service with `/health` checks and a lean dependency list in [`requirements-render.txt`](requirements-render.txt). Connect the GitHub repository to Render, select **New → Blueprint**, and create the service from the `main` branch. Set these values in the Render service environment:

- Required for API startup and authenticated MVP routes: `DATABASE_URL` (Supabase PostgreSQL connection string, pooler URL with SSL as appropriate), `SUPABASE_URL`, and `SUPABASE_ANON_KEY` (Supabase public/anon key used only to verify access tokens). Set `SUPABASE_SERVICE_ROLE_KEY` on the server to enable permanent account deletion; never expose it to the mobile app.
- Required for AI video analysis: `GEMINI_API_KEY` from Google AI Studio. `GEMINI_MODEL` defaults to `gemini-3.8-flash` and can be changed if another supported model is enabled for the key/project.
- Optional: `CORS_ORIGINS`, a comma-separated list of browser origins. The mobile app needs none. In production an empty value allows no browser origin, and only public `https://` origins count (`*` and localhost are ignored).
- Google Calendar sync is deferred, so no `GOOGLE_*` value is needed.
- Runtime values already set by the Blueprint: `APP_ENV=production`, `APP_DEBUG=false`, `PYTHON_VERSION=3.12.10`. Render supplies `PORT`; do not set it manually.

Apply all five `scripts/migrate_*.sql` files in the Supabase SQL Editor before expecting database-backed routes to work. `OPENAI_API_KEY`, `GOOGLE_CREDENTIALS_FILE`, `GOOGLE_TOKEN_FILE`, `GOOGLE_SERVICE_ACCOUNT_FILE`, and `REDIS_URL` are not needed for the currently exposed MVP API routes. Set secrets only in Render's environment settings; never commit `.env`, OAuth JSON, Supabase credentials, or Gemini keys.

Render Free is for demos, not production: services spin down after 15 minutes without traffic and can take about a minute to wake; the filesystem is ephemeral; the free instance has 512 MB RAM. No uploaded workout video is retained by this API, but use short/compressed clips for free-tier reliability. Supabase remains the persistent database. A free Supabase project may also pause when inactive. Verify current provider limits and terms before distributing broadly.

After deploy, test `https://<service-name>.onrender.com/health`, then configure Flutter's `API_BASE_URL` to that HTTPS origin. The first request after idle may be slow because the service is waking.

## Test on a Phone Over Wi-Fi

Start the local API listening on all interfaces:

```powershell
myenv312\Scripts\python.exe -m uvicorn src.main:app --reload --host 0.0.0.0 --port 8000
```

Find the development computer's IPv4 address on the same Wi-Fi network (`ipconfig` on Windows), then use `http://<computer-lan-ip>:8000` as the Flutter `API_BASE_URL` on a physical phone. Allow Python/Uvicorn through Windows Defender Firewall on the private network if prompted. Confirm the API first from the phone browser at `/health`. Android Emulator uses `http://10.0.2.2:8000`; iOS Simulator normally uses `http://127.0.0.1:8000`. Do not use a LAN address for production; installed-app testing outside your Wi-Fi should use the Render HTTPS URL.

## Authentication

Sign up and sign in through the Supabase client SDK in the mobile app (email/password or Google provider). Pass the current Supabase access token on API requests:

```http
Authorization: Bearer <supabase-access-token>
```

`GET /api/v1/auth/me` validates the token with Supabase Auth and returns the authenticated profile. FastAPI does not issue or refresh authentication tokens.

`DELETE /api/v1/auth/account` permanently deletes the identity represented by the active bearer token, along with its account-owned PostgreSQL data. It accepts no user ID. The client can optionally call `GET /api/v1/workout/export` first to let the user save their workout data.

`GET /api/v1/auth/profile` returns the signed-in user's goal and preferences with safe defaults. `PATCH /api/v1/auth/profile` updates only supplied fields; send `null` to clear nullable fields. Fields include goal, age (13–120), biological sex (`male`, `female`, `other`, `prefer_not_to_say`), height in cm (50–300), bodyweight in kg (20–300), unit system, weekly training days (1–7), experience, training style, session duration (15–300 minutes), equipment, muscle preferences/exclusions, avoided exercises, and injury notes. The request also accepts `sex`, `preferred_split`, and `limitations` as aliases. User ownership always comes from the verified token.

## Core API

- `GET /api/v1/exercises?search=bench&muscle_group=chest`: authenticated exercise catalog search.
- `GET /api/v1/exercises/{exercise_id}`: retrieve a catalog exercise.
- `POST /api/v1/exercises`: create a private exercise visible only to its owner. API-only for now: the mobile app has no screen for it yet.
- `DELETE /api/v1/exercises/{exercise_id}`: delete an owned custom exercise (`204 No Content`); shared master rows are immutable.
- `POST /api/v1/workout/log`: log one exercise or an entire session in one transaction. Pass `session_id` to append entries to an owned session (404 if not found). A first-ever entry for an exercise is reported with `is_pr: false` and `prev_max_kg: null`.
- `GET /api/v1/workout/history?days=90&exercise=Bench&limit=50&offset=0`: user-scoped sessions, with per-set data nested under exercise entries for collapsible history.
- `DELETE /api/v1/workout/sessions/{session_id}`: delete an owned session and its entries/sets (`204 No Content`).
- `DELETE /api/v1/workout/entries/{entry_id}`: delete one owned entry and its sets; deleting a session's last entry deletes the session (`204 No Content`).
- `GET /api/v1/workout/export?format=json|csv`: export all owned sessions, entries, and sets.
- `GET /api/v1/workout/progress/{exercise}?days=365`: per-set-derived weight, volume, 1RM trends, and PRs.
- `GET /api/v1/calendar/events?days_ahead=7`: list owned events for 7, 14, or 30 days; optional `start_at` and `end_at` allow an explicit range.
- `POST /api/v1/calendar/events`: create a manual event using `title`, `start`, `end`, optional `description`/`location`, `type`, `estimated_duration_min`, and `estimated_volume`.
- Google Calendar sync and connection-status routes are deferred and not mounted (they return `404`).
- `GET /api/v1/ai/insights?exercise={exercise_id}`: conservative 1RM/next-session estimates from the caller's logged sets. `history_status` is `no_history`, `no_load_history`, `limited_history`, or `ok`; `next_session` is `null` unless loaded history exists, and the trend projection needs three loaded entries. Warm-ups are general muscle-group guidance. Recovery readiness is `unknown` unless the latest session recorded energy and sleep.
- `POST /api/v1/ai/analyze-form`: multipart form with `exercise` and exactly one of `video` (video file, up to 100 MB) or `video_url` (public YouTube URL). If the exercise cannot be clearly seen, the response is `422` with no score. Private/unlisted videos are not readable by Gemini; upload a local video exported from the phone instead. Uploaded files are deleted from Gemini after analysis and are not stored by FastAPI. Returned coaching feedback is model-generated and is not medical advice.
- `GET /api/v1/ai/training-analysis?days=365&limit=200`: user-scoped longitudinal analysis including every logged set's reps, load, RPE, volume, and estimated 1RM, plus session summaries, exercise trends, and general progression/recovery guidance. Results are bounded to at most 500 sessions per request; `truncated=true` signals that the requested window exceeded the session limit.
- `GET /api/v1/ai/goal-recommendations?days=56`: user-scoped `do` and `dont` actions based on the saved profile and actual logged sessions, entries, sets, RPE, and session recovery metrics. The additive `profile_context` returns the inputs used and a raw BMI calculation when height and bodyweight exist; BMI is not classified or presented as a diagnosis. Each item reports its rule, evidence/reasoning, and actionable/clear/insufficient-data status. Unknown equipment fails closed for exercise-specific advice. Injury notes add `caution` items after the data-driven ones (they never change `overall_status`) and exclude keyword-matching movements from the plan.

Example log request. Parent exercise entries store only total sets and total reps; weights exist only on individual sets:

```json
{
  "entries": [
    {
      "exercise": "Bench Press",
      "exercise_id": "ex-bench-press",
      "exercise_type": "strength",
      "muscle_group": "chest",
      "rpe": 7.5,
      "sets": [
        { "reps": 8, "weight_kg": 60.0, "rpe": 7.0 },
        { "reps": 6, "weight_kg": 65.5, "rpe": 8.0 }
      ]
    }
  ],
  "session_metadata": {
    "energy": 7,
    "sleep_quality": 8,
    "notes": "Morning session"
  }
}
```

Check-in fields (`mood`, `energy`, `sleep_quality`) are optional; omitted values are stored as `NULL` ("not recorded"), never as a default score.

The user ID comes from the bearer token and is intentionally absent from the request body. The database applies transactional parent/child constraints and user ownership constraints.

## Verification

```powershell
myenv312\Scripts\python.exe -m pytest tests -q
```

## API Contract Lock

`tests/test_contracts.py` snapshots the OpenAPI schema to `../contracts/openapi.json` and generates real response fixtures in `../contracts/fixtures/`. The Flutter app's `test/contracts/contract_fixtures_test.dart` parses the same fixtures into its DTOs. After an intentional API change:

```powershell
$env:UPDATE_CONTRACTS = "1"; myenv312\Scripts\python.exe -m pytest tests/test_contracts.py; Remove-Item Env:UPDATE_CONTRACTS
cd ..\fitness_ai_ui; flutter test
```

Commit the regenerated `contracts/` files together with the matching Flutter DTO changes.
