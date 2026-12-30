# Deploy to Render + share the app with users

## 0. What you get
| URL | What it is |
|---|---|
| `https://<your-app>.onrender.com/` | **Public website** (landing page, live phone preview) |
| `…/features/` | Full feature list — all four roles |
| `…/download/` | APK download page (button → `/download/file/`) |
| `…/support/` | Demo logins + troubleshooting |
| `…/privacy/`, `…/terms/` | Legal pages |
| `…/app/` | **The Flutter web app** — the same build as the phone, deep links work (`/app/restaurant/spicy-bites`, `/app/cart`, `/app/partner`, `/app/rider`) |
| `…/admin/` | Admin control room (`7000000000` / `admin1234`) |
| `…/api/v1/…` | REST API · docs at `…/api/docs/` |

On a phone the browser opens `/app/` full-screen; on a laptop it is shown inside a
412-px phone frame. Users can also "Add to home screen" from `/app/` (it is a PWA).

---

## 1. Push the project to GitHub
```powershell
cd C:\Users\adars\Downloads\zomato-clone
git init
git add .
git commit -m "zomato clone v21"
git branch -M main
git remote add origin https://github.com/<your-username>/zomato-clone.git
git push -u origin main
```
(`.gitignore` already excludes `.venv`, `build/`, `db.sqlite3` and `*.log`.)

## 2. Create the Render service
1. Open <https://dashboard.render.com> → **New ▸ Blueprint**.
2. Pick the repo → Render reads `render.yaml` automatically
   (web service **zomato-clone** + free Postgres **zomato-db**).
3. Click **Apply**. First build ≈ 5–8 min (installs deps, `collectstatic`,
   `migrate`, `seed_demo`).
4. Open the service URL — the app and the admin both work.

Manual alternative (no blueprint):
| Field | Value |
|---|---|
| Environment | Python 3 |
| Root Directory | `backend` |
| Build Command | `./build.sh` |
| Start Command | `gunicorn config.wsgi:application --bind 0.0.0.0:$PORT --workers 2 --timeout 120` |
| Env vars | `DEBUG=0`, `SECRET_KEY=<random>`, `ALLOWED_HOSTS=*`, `SEED_ON_DEPLOY=1`, `OTP_DEBUG_RETURN=1`, `DATABASE_URL=<from the Postgres instance>` |

## 3. Point the phone app at Render (2 options)

**A. Build an APK that already uses Render**
```powershell
cd C:\Users\adars\Downloads\zomato-clone\mobile
flutter pub get
flutter clean
flutter build apk --release --dart-define=API_BASE_URL=https://<your-app>.onrender.com/api/v1
```
The APK lands in `build\app\outputs\flutter-apk\app-release.apk`.

**B. Keep `flutter run` for development** (in-app server switcher still works —
Account ▸ Server, or the `API_BASE_URL` dart-define above).

## 4. Publish the APK for users
```powershell
copy C:\Users\adars\Downloads\zomato-clone\mobile\build\app\outputs\flutter-apk\app-release.apk C:\Users\adars\Downloads\zomato-clone\backend\downloads\zomato.apk
cd C:\Users\adars\Downloads\zomato-clone
git add backend/downloads/zomato.apk
git commit -m "publish apk"
git push
```
Render redeploys in ~2 min → **https://&lt;your-app&gt;.onrender.com/download** gives every
user a one-tap install (`zomato-clone.apk`). Android will ask to allow
"Install unknown apps" once.

## 5. Admin content on the live server
`https://<your-app>.onrender.com/admin/`
* Restaurants / menus / banners / coupons — add or delete from the panel.
* Every change is live in the app immediately (no rebuild needed).
* Login: `7000000000` / `admin1234` — **change this password after the first login.**

## 6. Notes
* Free Render web services sleep after 15 min idle → the first request takes
  ~30 s to wake up (the app shows its skeleton meanwhile).
* Render's disk is ephemeral: images you upload in the admin are lost on a new
  deploy. The seeded demo photos live in `backend/media` inside the repo, so
  they always come back.
* Free Postgres expires after 90 days — upgrade or re-create the DB if you keep
  the demo online longer.
