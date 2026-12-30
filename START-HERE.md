# 🚀 START HERE — 3 steps

Ye zip poora project hai: Django backend + Flutter app + demo data + photos + screenshots.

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

Database (`db.sqlite3`), 77 photos aur compiled web app zip ke andar already hain —
isliye `runserver` ke baad turant chalega. (Seed commands optional hain: `python manage.py seed_demo && python manage.py seed_growth && python manage.py apply_real_photos`.)

Ab browser kholo 👉 **http://localhost:8000**
Login: **9999999999 / demo1234**

---

## Step 3 — Flutter app (optional, agar app ko modify karna ho)

```bash
cd mobile
flutter pub get
flutter run -d chrome            # browser mein, hot reload ke saath
flutter run                      # Android emulator / USB phone pe
```

Phone pe chalane ka poora guide: `docs/MOBILE.md`
APK banana ho to:

```bash
cd mobile
flutter build apk --release      # → build/app/outputs/flutter-apk/app-release.apk
```

---

## Kya kya andar hai

| Path | Kya hai |
|---|---|
| `backend/` | Django REST API + `db.sqlite3` (demo data) + `media/` (photos) + `webapp/` (compiled app) |
| `mobile/` | Flutter app ka poora source (`android/`, `ios/`, `web/`, `lib/`) |
| `.vscode/` | F5 launch configs + ready-made tasks (seed, tests, APK build) |
| `docs/` | `API.md`, `MOBILE.md`, `VSCODE.md`, `DEPLOYMENT.md`, 24 screenshots |
| `scripts/` | `api_smoke_test.py` (55 checks), `reset_demo_state.py`, `serve_for_phone.sh` |
| `tests/` | `e2e_web_test.py` — Playwright browser test (24 checks) |

Useful URLs jab backend chal raha ho:
- App → http://localhost:8000/
- API → http://localhost:8000/api/v1/
- Swagger → http://localhost:8000/api/docs/
- Admin → http://localhost:8000/admin/  (`7000000000 / admin1234`)

Demo logins: customer `9999999999`, partner `8800000000`, rider `9000000001` — sabka password `demo1234`.

---

## VS Code shortcuts

`Ctrl+Shift+D` → **Run and Debug** → *Backend · Django* ya *Run everything* (backend + Chrome app ek saath).
`Ctrl+Shift+P` → *Tasks: Run Task* → seed, smoke test, Playwright test, APK build.

Detail: `docs/VSCODE.md`.
