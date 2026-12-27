# fitness-ai monorepo

The product is called **JemawLift** (permanent app ID `com.lemidb.jemawlift`). Folder, Dart package, Render service and OAuth callback names still say fitness-ai on purpose; don't rename them.

One Git repo. `origin` = github.com/lemidb/fitness-progress-tracker (backend's original repo).
`ui-archive` = old fitness-ai-ui repo, fetch-only (push disabled). Never push there.

| Path | What |
|---|---|
| `fitness_ai/` | FastAPI backend (Python 3.12, SQLAlchemy async + asyncpg, Supabase Auth/Postgres, Gemini) |
| `fitness_ai_ui/` | Flutter mobile app (Riverpod, go_router, dio, supabase_flutter, fl_chart) |
| `fitness_ai_ui/fitness-ai-ui/` | Legacy Vite/React web prototype, git-ignored, not used |

## Commands

Backend (run from `fitness_ai/`):
- venv: `myenv312\Scripts\Activate.ps1` · deps: `pip install -r requirements.txt`
- run: `myenv312\Scripts\python.exe -m uvicorn src.main:app --reload --host 0.0.0.0 --port 8000` (docs `/docs`, health `/health`)
- test: `myenv312\Scripts\python.exe -m pytest`
- deploy: Render via the root `render.yaml` (`rootDir: fitness_ai`, uses `requirements-render.txt`, as does the `Dockerfile`; keep shared pins equal in both requirements files); `Dockerfile` / `docker-compose.yml` for containers

Mobile (run from `fitness_ai_ui/`):
- `flutter pub get` · `flutter analyze` · `flutter test` · `flutter run`
- needs `fitness_ai_ui/.env` (bundled as an asset; copy from `.env.example`). `--dart-define` overrides it.

CI (`.github/workflows/ci.yml`): pytest, `flutter analyze` and `flutter test` on every PR and push to `main`.

Contract lock (`contracts/`): `fitness_ai/tests/test_contracts.py` snapshots `contracts/openapi.json` and generates `contracts/fixtures/*.json` from real route code; `fitness_ai_ui/test/contracts/` parses the same fixtures. After an intentional API change: `UPDATE_CONTRACTS=1` + that pytest file, then `flutter test`, and commit both.

## Backend map (`fitness_ai/src/`)
- `main.py`: app, CORS, routers mounted under `/api/v1`
- `api/pages.py`: public `/privacy` and `/delete-account` pages (Google Play links to them; contact from `support_email`, same address as the app's `supportEmail`). The policy people see is a copy at `https://jemawlift-privacy.pages.dev/` (Cloudflare Pages; the app's `privacyPolicyUrl`). Update them, the copy, and the Data safety form, when the data we collect or share changes
- `api/middleware/auth.py`: Supabase bearer token → `/auth/v1/user`; `get_current_user` returns user UUID
- `api/v1/routes/`
  - `auth.py`: `GET /auth/me`, `GET|PATCH /auth/profile` (training profile + username → Supabase metadata), `DELETE /auth/account` (service-role delete + legacy table cleanup)
  - `workout.py`: `POST /workout/log` (optional `session_id` appends to an open session), `GET /workout/history`, `GET /workout/export?format=json|csv`, `DELETE /workout/sessions/{id}`, `DELETE /workout/entries/{id}`, `GET /workout/progress/{exercise}`
  - `exercises.py`: `GET|POST /exercises`, `GET|DELETE /exercises/{id}` (custom exercise create/delete is API-only; the app has no UI for it)
  - `calendar.py`: `GET|POST /calendar/events` (Supabase table, no Google sync)
  - `ai.py`: `GET /ai/training-analysis`, `GET /ai/goal-recommendations`, `GET /ai/insights`, `POST /ai/form-checks` (Gemini; upload or YouTube URL; `GEMINI_MOCK_MODE` for non-prod) starts a background check, `GET /ai/form-checks/{id}` tells its state. Checks live in memory (`core/services/form_checks.py`), so run one worker. `POST /ai/analyze-form` is the old single-request version, for older installs
  - `google_oauth.py`: NOT mounted (deferred)
- `core/config.py`: env settings (debug and wildcard CORS are always off when `APP_ENV=production`; browser origins come from `CORS_ORIGINS`, public https only in production) · `core/services/strength.py`: the only 1RM formula · `core/models/*_schemas.py`: Pydantic contracts · `core/services/goal_recommendations.py`: rule-based recommendations
- Errors: raise `ApiError(ErrorCode.X)` from `core/errors.py` (status and safe text come from `ERROR_CATALOG`), never `HTTPException`. Responses are `{detail, code, request_id}`; `request_id` = `X-Request-ID` = `%(request_id)s` in logs. A new code also needs copy in the app's `apiErrorCopy` (locked by `contracts/fixtures/api_errors.json`)
- Log safety net: `core/log_safety.py` masks tokens, keys and emails in every log record and drops queries from the access log. `tests/test_log_hygiene.py` scans log calls, output and all committed files for secrets
- Logging: never log exception text, request bodies, emails or tokens; use `describe_db_error(exc)` from `data/database.py`. Database failures become `503` in `main.py`
- `data/database.py`: engine/session (Supabase pooler-safe) · `data/models/`: `exercises`, `workout_sessions`, `workout_logs`, `workout_sets`, `calendar_events`, `user_training_profiles`, …
- SQL: migrations are applied manually in the Supabase SQL editor: `scripts/migrate_*.sql`. `supabase-schema.sql` and `scripts/init.sql` are older/legacy schemas.
- tests: `tests/test_auth.py`, `test_workout_contract.py`, `test_phase2_contracts.py`, `test_goal_recommendations.py`, `test_database_config.py`, `test_release_hardening.py` (401/IDOR on every route, log hygiene, production config), `test_error_contract.py`

## Mobile map (`fitness_ai_ui/lib/`)
- `main.dart` (dotenv + Supabase init) → `app/account_scope.dart` (root ProviderScope, replaced on sign-out and account change so no cached data crosses accounts; an expired session keeps it for the same user) → `app/app.dart` (MaterialApp.router, light/dark/system via `themeModeProvider`)
- `app/router.dart`: auth redirect; 5 shell tabs (`app/shell_screen.dart`, rail at ≥800dp) `/` dashboard, `/workout`, `/history`, `/progress` (ProgressScreen), `/profile`; pushed routes `/ai-labs` (from Dashboard + Progress app bar), `/calendar`, `/onboarding`, `/recommendations`, `/signin`, `/signup`. The router is built once and re-runs redirects only when the signed-in user ID changes; an expired session returns to its location via `/signin?from=`
- `core/providers.dart`: config, auth repo/session, `fitnessApiProvider`, theme mode (SharedPreferences)
- Auth: `core/auth/auth_state.dart` (`authStateControllerProvider` follows Supabase auth events; never set the user by hand, call `signOut()` on it). Google OAuth: `core/auth/google_sign_in.dart`; its callback `com.example.fitnessaiui://login-callback` must match `AndroidManifest.xml`, `Info.plist` and Supabase Redirect URLs
- Units: profile `unit_system` is the only source. `core/formatting/units.dart` (`Units`: kg/lb, cm/ft-in, `formatWeight`/`formatVolume`, `tabular()` for numbers); `unitsProvider` in `features/profile/application/profile_provider.dart`. API values stay kg/cm; convert only at display/input
- Insights: `features/ai_labs/{data/exercise_insights_dtos,application/exercise_insights_provider,presentation/exercise_insights_card}.dart`, shown on Progress and per entry in Log Workout; renders only what `history_status` allows
- Form Check: `AiLabsRepository.analyzeForm` starts a check and polls until it is done or failed. `features/ai_labs/{data/form_check,presentation/{ai_labs_screen,clip_player,analyzing_card,form_animation,form_result_view}}.dart`; `ClipPlayer` plays files (`video_player`) and YouTube links (`youtube_player_iframe`). Feedback starting with `[m:ss]` (asked for in the `ai.py` prompt) becomes a tap-to-seek time. `FormAnimation.forExercise` matches names strictly; unknown variations get the generic scan
- Workout data: call `refreshWorkoutData(ref)` (`features/workout/application/workout_refresh.dart`) after any save or delete. Dashboard uses `recentWorkoutsProvider`; `workoutHistoryProvider` carries the History filters
- Google Play: listing text, images and form answers are in `store/` (`play-console-guide.md`); `tool/store_screenshots.ps1` redraws the screenshots from real screens with sample data
- Android release: signing from git-ignored `android/key.properties` (debug key if absent); cleartext HTTP only in debug/profile, so release needs an https `API_BASE_URL`; `AppConfig.problem` stops a release with an http/local URL, and any build holding a Supabase server key, at `SetupErrorApp`
- Theme quirk: filled/outlined buttons default to `Size.fromHeight(54)` (infinite width); give them an explicit `minimumSize` inside a `Row`
- Errors: `core/errors/error_messages.dart` `userMessage(error, action:, unconfirmed:)` is the only source of error text; never show an exception or server text (a test scans for it). Log the original with `logError` (debug tools only, redacted); `core/errors/error_log.dart` is the only file that may log and `fitness_api.dart` the only one that may create an HTTP client (`test/core/log_hygiene_test.dart`). Show each failure once: inline, `InlineError` in bottom sheets, or `showErrorSnackBar`
- `core/network/fitness_api.dart`: the only HTTP client (token refresh, `mapDioError` → `AppException` with `code`, `statusCode`, `requestId`); repositories use its typed methods or `getJson`/`postJson`
- `theme/app_theme.dart`: color tokens + `lightTheme`/`darkTheme` (already wired)
- `features/<name>/{application,data,presentation}`: auth, onboarding, dashboard, workout, history (+ export sheet), progress, ai_labs, recommendations, calendar, exercises, profile (settings, theme toggle, delete account)
- tests: `test/contracts/` (fixtures), `test/core/` (errors, payload, units), `test/features/{auth,ai_labs,profile,onboarding,workout,layout}/`; layout tests pump screens at 320dp and fail on any overflow

## Rules
- Leave Sign In / Sign Up screens (`features/auth/`) alone unless asked.
- Never commit `.env`, `credentials/`, or service-role/Gemini keys. Server-only keys never go in Flutter.
- Schema changes go in a new `fitness_ai/scripts/migrate_*.sql` and are applied by hand in Supabase.
