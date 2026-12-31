# 🧑‍💻 Open the project in VS Code

Everything is pre-wired: open the folder, install the recommended extensions, press F5.

```
zomato-clone/
├── .vscode/          ← launch configs, tasks, recommended extensions (already set up)
├── backend/          ← Django REST API + serves the compiled web app + media
├── mobile/           ← Flutter app (android/, ios/, web/)
├── docs/             ← API.md, MOBILE.md, DEPLOYMENT.md, screenshots
├── scripts/          ← api_smoke_test.py, reset_demo_state.py, serve_for_phone.sh
└── tests/            ← Playwright browser E2E
```

---

## 1. Open it

1. Unzip `zomato-clone.zip` anywhere (no spaces in the path is safest).
2. VS Code → **File → Open Folder…** → pick the `zomato_clone` folder.
3. VS Code will offer the recommended extensions (bottom-right popup, or `Ctrl+Shift+X`):
   **Flutter**, **Dart**, **Python**, **Django**.

## 2. One-time setup

```bash
# terminal 1 — backend
cd backend
python3 -m venv .venv
source .venv/bin/activate           # Windows: .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env
python3 manage.py migrate
# Add real content through Django admin; production never auto-seeds.

# terminal 2 — flutter deps
cd mobile
flutter pub get
```

The local database, images and web build are included for development. For an old
seeded database, use `python manage.py remove_seed_demo` (dry-run first) instead of
`flush`; never seed a production database.

## 3. Run it (F5)

`Run and Debug` panel (`Ctrl+Shift+D`) → pick a config:

| Config | What it does |
|---|---|
| **Backend · Django (0.0.0.0:8000)** | API + web app on http://localhost:8000 |
| **App · Chrome (web)** | Flutter app in a browser, hot reload |
| **App · Android emulator** | `10.0.2.2:8000` baked in |
| **App · Phone over USB** | pair with `adb reverse tcp:8000 tcp:8000` |
| **Run everything** | backend + Chrome app together |

Then open <http://localhost:8000> and use email OTP login.

## 4. Tasks (`Ctrl+Shift+P` → *Tasks: Run Task*)

`backend: migrate` · `backend: tests (system check)` · `api: smoke test` ·
`ui: Playwright browser test` · `flutter: analyze + test` ·
`flutter: rebuild web into Django` · `flutter: build release APK`

## 5. Where to touch what

| I want to change… | File |
|---|---|
| Colours / typography | `mobile/lib/core/theme/` |
| Home screen rails (Gold strip, budget/healthy, dine-out) | `mobile/lib/features/home/home_screen.dart` |
| Routes | `mobile/lib/core/router.dart` |
| API base URL logic (incl. in-app server switcher) | `mobile/lib/core/config.dart` |
| Pricing (delivery, platform, rain, surge, Gold) | `backend/orders/services.py`, `backend/config/settings.py` |
| Gold / dine-out / gifts / referral / support | `backend/growth/` |
| Targeted old-seed cleanup | `backend/core/management/commands/remove_seed_demo.py` |
| API docs | `docs/API.md` + `/api/docs/` (Swagger) |

## 6. Mobile APK

A local, debug-signed test APK is included as `backend/downloads/zomato.apk` and
linked from `/download/`. It is not a production release or a Play Store build.
Install it on an Android phone for testing, then use the in-app **Server** switcher
for a local development server. Use a private release keystore before distribution.

Rebuild it yourself any time:

```bash
cd mobile
flutter build apk --release --dart-define=EMAIL_ONLY_AUTH=true   # → build/app/outputs/flutter-apk/app-release.apk
```

Play Store release needs a keystore + `flutter build appbundle`, see `docs/DEPLOYMENT.md`.

## 7. Handy extensions / settings already included

`.vscode/extensions.json`, `launch.json`, `tasks.json`, `settings.json` are committed,
so a teammate opening the same folder gets the same F5 configs and tasks.
