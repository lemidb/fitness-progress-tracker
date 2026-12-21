# fitness-ai monorepo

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
- deploy: Render via `render.yaml` (uses `requirements-render.txt`); `Dockerfile` / `docker-compose.yml` for containers

Mobile (run from `fitness_ai_ui/`):
- `flutter pub get` · `flutter analyze` · `flutter test` · `flutter run`
- needs `fitness_ai_ui/.env` (bundled as an asset; copy from `.env.example`). `--dart-define` overrides it.

Contract lock (`contracts/`): `fitness_ai/tests/test_contracts.py` snapshots `contracts/openapi.json` and generates `contracts/fixtures/*.json` from real route code; `fitness_ai_ui/test/contracts/` parses the same fixtures. After an intentional API change: `UPDATE_CONTRACTS=1` + that pytest file, then `flutter test`, and commit both.

## Backend map (`fitness_ai/src/`)
- `main.py`: app, CORS, routers mounted under `/api/v1`
- `api/middleware/auth.py`: Supabase bearer token → `/auth/v1/user`; `get_current_user` returns user UUID
- `api/v1/routes/`
  - `auth.py`: `GET /auth/me`, `GET|PATCH /auth/profile` (training profile + username → Supabase metadata), `DELETE /auth/account` (service-role delete + legacy table cleanup)
  - `workout.py`: `POST /workout/log` (optional `session_id` appends to an open session), `GET /workout/history`, `GET /workout/export?format=json|csv`, `DELETE /workout/sessions/{id}`, `DELETE /workout/entries/{id}`, `GET /workout/progress/{exercise}`
  - `exercises.py`: `GET|POST /exercises`, `GET|DELETE /exercises/{id}`
  - `calendar.py`: `GET|POST /calendar/events` (Supabase table, no Google sync)
  - `ai.py`: `GET /ai/training-analysis`, `GET /ai/goal-recommendations`, `GET /ai/insights`, `POST /ai/analyze-form` (Gemini; upload or YouTube URL; `GEMINI_MOCK_MODE` for non-prod)
  - `google_oauth.py`: NOT mounted (deferred)
- `core/config.py`: env settings · `core/models/*_schemas.py`: Pydantic contracts · `core/services/goal_recommendations.py`: rule-based recommendations
- `data/database.py`: engine/session (Supabase pooler-safe) · `data/models/`: `exercises`, `workout_sessions`, `workout_logs`, `workout_sets`, `calendar_events`, `user_training_profiles`, …
- SQL: migrations are applied manually in the Supabase SQL editor: `scripts/migrate_*.sql`. `supabase-schema.sql` and `scripts/init.sql` are older/legacy schemas.
- tests: `tests/test_auth.py`, `test_workout_contract.py`, `test_phase2_contracts.py`, `test_goal_recommendations.py`, `test_database_config.py`

## Mobile map (`fitness_ai_ui/lib/`)
- `main.dart` (dotenv + Supabase init) → `app/app.dart` (MaterialApp.router, light/dark/system via `themeModeProvider`)
- `app/router.dart`: auth redirect; shell tabs `/` dashboard, `/workout`, `/history`, `/progress` (→ AiLabsScreen), `/profile`; plus `/signin`, `/signup`, `/calendar`, `/onboarding`, `/recommendations`
- `core/providers.dart`: config, auth repo/session, `fitnessApiProvider`, weight unit, theme mode (SharedPreferences)
- `core/network/fitness_api.dart`: the only HTTP client (token refresh, `mapDioError` → `AppException` with `statusCode`); repositories use its typed methods or `getJson`/`postJson` · `core/network/api_error_parser.dart`: FastAPI error-body parsing
- `theme/app_theme.dart`: color tokens + `lightTheme`/`darkTheme` (already wired)
- `features/<name>/{application,data,presentation}`: auth, onboarding, dashboard, workout, history (+ export sheet), progress, ai_labs, recommendations, calendar, exercises, profile (settings, theme toggle, delete account)
- tests: `test/features/{ai_labs,profile}/`

## Rules
- Leave Sign In / Sign Up screens (`features/auth/`) alone unless asked.
- Never commit `.env`, `credentials/`, or service-role/Gemini keys. Server-only keys never go in Flutter.
- Schema changes go in a new `fitness_ai/scripts/migrate_*.sql` and are applied by hand in Supabase.
