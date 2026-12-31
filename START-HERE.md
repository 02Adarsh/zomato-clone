# 🚀 START HERE — 3 steps

Ye project Django backend + Flutter app + photos + screenshots ke saath hai. Production par seeded demo accounts/passwords nahi hain.

---

## Step 1 — Unzip & open in VS Code

Zip ko kisi folder mein extract karo (path mein space na ho to best), phir:

**VS Code → File → Open Folder → `zomato_clone`**

Popup aayega recommended extensions ka → **Install** kar lo (Flutter, Dart, Python, Django).

---

## Step 2 — Backend chalao

### Windows (PowerShell) — ek command
```powershell
cd C:\Users\<you>\Downloads\zomato-clone
powershell -ExecutionPolicy Bypass -File scripts\run-backend.ps1
```
Ye script khud venv banata hai, dependencies install karta hai, migrate karta hai aur server start
karta hai — aur phone ke liye LAN URL bhi print karta hai. (Ya `scripts\run-backend.bat` pe
double-click kar do.)

**Manual steps** (agar script na chale; venv activate karne ki zaroorat nahi):
```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
copy .env.example .env
.\.venv\Scripts\python.exe manage.py migrate
.\.venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000
```
> Note: `Activate.ps1` pe PowerShell aksar error deta hai (execution policy) — upar wale
> tarike mein activate karne ki zaroorat hi nahi, seedha venv ka python use hota hai.

### macOS / Linux
```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
python3 manage.py migrate
python3 manage.py runserver 0.0.0.0:8000
```

Compiled web app zip ke andar hai. `db.sqlite3` sirf local development ke liye hai;
production database par blanket reset mat karo. Purane seeded data ke liye targeted
command: `python manage.py remove_seed_demo` (pehle dry-run, phir `--apply`).

Ab browser kholo 👉 **http://localhost:8000**
Login: open the app and use **email OTP** (production uses real email delivery).

---

## Step 3 — Flutter app (optional, agar app ko modify karna ho)

```bash
cd mobile
flutter pub get
flutter run -d chrome --dart-define=EMAIL_ONLY_AUTH=true
flutter run --dart-define=EMAIL_ONLY_AUTH=true   # Android emulator / USB phone pe
```

Phone pe chalane ka poora guide: `docs/MOBILE.md`
APK banana ho to:

```bash
cd mobile
flutter build apk --release --dart-define=EMAIL_ONLY_AUTH=true   # → build/app/outputs/flutter-apk/app-release.apk
```

---

## Kya kya andar hai

| Path | Kya hai |
|---|---|
| `backend/` | Django REST API + local `db.sqlite3` + `media/` (photos) + `webapp/` (compiled app) |
| `mobile/` | Flutter app ka poora source (`android/`, `ios/`, `web/`, `lib/`) |
| `.vscode/` | F5 launch configs + ready-made tasks (seed, tests, APK build) |
| `docs/` | `API.md`, `MOBILE.md`, `VSCODE.md`, `DEPLOYMENT.md`, 24 screenshots |
| `scripts/` | local run helpers; production cleanup is `manage.py remove_seed_demo` |
| `tests/` | `e2e_web_test.py` — email-only Playwright browser regression |

Useful URLs jab backend chal raha ho:
- App → http://localhost:8000/
- API → http://localhost:8000/api/v1/
- Swagger → http://localhost:8000/api/docs/
- Admin → http://localhost:8000/admin/  (create a superuser with `python manage.py createsuperuser`)

Production par demo accounts/passwords use nahi hote; real email OTP login use karo.

---

## VS Code shortcuts

`Ctrl+Shift+D` → **Run and Debug** → *Backend · Django* ya *Run everything* (backend + Chrome app ek saath).
`Ctrl+Shift+P` → *Tasks: Run Task* → migrate, tests, browser test, APK build.

Detail: `docs/VSCODE.md`.
