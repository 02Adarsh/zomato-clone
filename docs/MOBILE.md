# 📱 Running the app on a phone

Three ways, fastest first. Everything below assumes the backend is running
(`cd backend && python3 manage.py runserver 0.0.0.0:8000`).

---

## 0. Windows + Android phone — the 5-minute version

**Sabse pehle phone mein:** Settings → About phone → *Build number* 7 baar tap →
Developer options → **USB debugging ON**.

### Route A — USB cable (sabse reliable, firewall ka jhanjhat nahi)

```powershell
# 1. phone ko USB se jodo, phone pe "Allow USB debugging" → Allow
cd C:\Users\<you>\Downloads\zomato-clone\backend
.venv\Scripts\Activate.ps1
python manage.py runserver 0.0.0.0:8000          # Terminal 1 (chalta rehne do)

# 2. naya PowerShell window
cd C:\Users\<you>\Downloads\zomato-clone\mobile
adb reverse tcp:8000 tcp:8000                     # phone ka :8000 → PC ka :8000
flutter devices                                   # phone dikhna chahiye
flutter run                                       # app phone pe install + run
```

`adb` na mile to path add karo (Android Studio ke saath aata hai):

```powershell
$env:Path += ";$env:LOCALAPPDATA\Android\Sdk\platform-tools"
```

`flutter run` ke baad app login screen pe **"Server: … change"** pe tap karke
`localhost:8000` set kar sakte ho (adb reverse ki wajah se ye phone pe kaam karta hai).

### Route B — Wi-Fi (cable nahi chahiye)

```powershell
ipconfig                     # IPv4 Address note karo, e.g. 192.168.1.5
# backend 0.0.0.0:8000 pe chalta hona chahiye (Route A step 1)
```

Windows Firewall ka popup aaye to **Allow access** (private networks).

```powershell
cd C:\Users\<you>\Downloads\zomato-clone\mobile
flutter run --dart-define=API_BASE_URL=http://192.168.1.5:8000/api/v1
```

Check karne ka fast tareeka — phone ke browser mein kholo:
`http://192.168.1.5:8000/api/v1/health/` → `{"status": "ok" ...}` dikhe to phone
PC tak pahunch raha hai, app bhi chalega.

### Route C — APK bana ke install (Flutter app dobara build karne ki zaroorat nahi)

```powershell
cd C:\Users\<you>\Downloads\zomato-clone\mobile
flutter build apk --release
# → build\app\outputs\flutter-apk\app-release.apk
```

APK phone pe bhejo (USB/Drive), install karo, phir login screen pe
**"Server: … change"** → `192.168.1.5:8000` (PC ka IP). Isse IP badalne pe
dobara build nahi karna padta.

### Kuch na chale to

| Symptom | Fix |
|---|---|
| `flutter devices` phone nahi dikha raha | USB debugging ON? cable data-cable hai? `adb kill-server` phir `adb devices` (phone pe Allow) |
| App khulta hai par list khaali / `connection timeout` on `10.0.2.2:8000` | `10.0.2.2` sirf **emulator** ka alias hai. Real phone pe `localhost:8000` (USB + `adb reverse`) ya `192.168.x.x:8000` (Wi-Fi) chahiye — app ke login screen pe **Server: … change** se set kar do, ya `flutter run --dart-define=API_BASE_URL=http://localhost:8000/api/v1` |
| `BLASTBufferQueue` / `frame time is older` spam | Android + Impeller ka harmless rendering noise — app ka issue nahi |
| Images missing, text aa raha | App galat host se load hui — IP/URL wahi use karo jo API ke liye hai |
| `adb: command not found` | `$env:Path += ";$env:LOCALAPPDATA\Android\Sdk\platform-tools"` |
| `Your project's Gradle version (8.x) is lower than Flutter's minimum supported version` | Naya Flutter purane Gradle ke saath nahi chalta. `android/gradle/wrapper/gradle-wrapper.properties` mein `gradle-8.14-all.zip` karo (is repo mein already 8.14 hai), aur `android/settings.gradle` mein AGP `8.9.1` + Kotlin `2.1.0` |
| AGP 9 / `android.newDsl` warning | Ye sirf warning hai jab tak AGP 8.x hai; AGP 9 pe upgrade karne se pehle `android.newDsl=false` set karna padta hai |
| `Android Gradle Plugin version (8.x) is lower than Flutter's minimum` | `android/settings.gradle` mein AGP `8.13.2` (Flutter 2026 ka minimum 8.11.1) aur Gradle wrapper `8.14` rakho |
| Turant build chala ke dekhna hai | `flutter run --android-skip-build-dependency-validation` — version check bypass karta hai (temporary) |

---

## 1. Phone browser — 10 seconds, nothing to install

The compiled Flutter web build is already served by Django at `/`.

1. **Arena preview** (the sandbox already running): tap the live preview link above,
   or from your phone open the same URL. Then *Share → Add to Home Screen* — it launches
   full-screen like an app.
2. **On your own machine**, with the phone on the same Wi-Fi:

   ```bash
   ./scripts/serve_for_phone.sh       # prints http://192.168.x.x:8000
   ```

   Open that URL on the phone. Everything works: photos, Gold, dine-out, support chat.

This is a real Flutter build (CanvasKit/HTML renderer), not a mock — the phone pushes
and pulls the same Django API.

---

## 2. Android app (debug build — best for development)

Needs Flutter SDK + Android Studio (or just the Android SDK + a device with USB debugging).

### Option A — USB cable, zero IP juggling (recommended)

```bash
# 1. plug the phone in, accept the USB-debugging prompt
adb devices

# 2. forward the phone's :8000 to your computer's :8000
adb reverse tcp:8000 tcp:8000

# 3. run against localhost (the forward makes it work on the device)
cd mobile
flutter run --dart-define=API_BASE_URL=http://localhost:8000/api/v1
```

### Option B — Wi-Fi / LAN

```bash
./scripts/serve_for_phone.sh                    # note the IP it prints
cd mobile
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/v1
```

The debug/profile manifests allow cleartext for local `http://` development. The
main/release manifest sets `usesCleartextTraffic="false"`; use HTTPS for release
builds. For local LAN testing, use a debug build or a deliberate local-only override.

### Emulator

```bash
cd mobile && flutter run        # 10.0.2.2:8000 is picked automatically
```

`AppConfig.apiBaseUrl` already maps Android to `http://10.0.2.2:8000/api/v1`, so no
`--dart-define` is needed there.

---

## 3. Installable APK for the phone (no cable, no Flutter on the phone)

```bash
cd mobile
flutter build apk --release \
  --dart-define=EMAIL_ONLY_AUTH=true \
  --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/v1
# → build/app/outputs/flutter-apk/app-release.apk
```

Copy the APK to the phone (Drive/USB/`adb install -r app-release.apk`), install, open.
The phone must be on the same Wi-Fi as the backend, and the IP must be baked in at
build time (rebuild when your IP changes). For a build that works anywhere, deploy the
backend and use its public URL:

```bash
flutter build apk --release --dart-define=EMAIL_ONLY_AUTH=true --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1
```

If the APK complains about a missing SDK/JDK: `flutter doctor` tells you exactly what to
install. Google Play release additionally needs `flutter build appbundle` + a keystore.

---

## 4. iPhone

Needs macOS + Xcode (Apple requirement).

```bash
cd mobile
open ios/Runner.xcworkspace     # set your signing team once
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/v1
```

`ios/Runner/Info.plist` already allows local-network HTTP while developing
(`NSAppTransportSecurity`) — production uses HTTPS; only the local-networking development exception remains.

---

## Login

Production uses real email OTP login. In local development the console prints
the code; production never returns `debug_otp` and never seeds demo accounts.

---

## Checklist when the phone shows a blank screen

| Symptom | Cause | Fix |
|---|---|---|
| Blank/white page, no data | Phone can't reach the API | Open `http://<ip>:8000/api/v1/health/` in the phone browser |
| Works on computer, not phone | Using `localhost` in the build | Use the LAN IP (`--dart-define`) or `adb reverse` |
| Images missing, text fine | Media URLs point at the wrong host | API returns absolute URLs from the request host — make sure you load the app from the LAN/IP URL |
| Android app crashes on login (cleartext) | `usesCleartextTraffic` off | Release manifest is false; use HTTPS. For local HTTP use a debug build or local-only override |
| Gold/dine-out/gift cards empty | Content is not configured | Add real content in Django admin; do not seed production |


## Email OTP login (production + local development)

Production uses **email OTP only** through Brevo SMTP. Phone OTP, phone password,
Google sign-in and demo login screens are disabled in a release build with
`EMAIL_ONLY_AUTH=true`; the backend also returns 404 for those legacy endpoints.

For Brevo, open **Settings → SMTP & API → SMTP**, copy the SMTP login and create/copy
the **SMTP key** (not an API key), and verify the sender. Set these environment
variables before starting Django:

```powershell
$env:EMAIL_HOST="smtp-relay.brevo.com"
$env:EMAIL_PORT="587"
$env:EMAIL_USE_TLS="1"
$env:EMAIL_HOST_USER="your-brevo-smtp-login"
$env:EMAIL_HOST_PASSWORD="your-brevo-smtp-key"
$env:DEFAULT_FROM_EMAIL="Your App <hello@yourdomain.com>"
$env:EMAIL_ONLY_AUTH="1"
$env:OTP_DEBUG_RETURN="0"
.\venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000
```

Do not commit or share the SMTP key. If outbound port 587 is blocked, Brevo supports
port 2525; use the encryption setting recommended by Brevo for that port. A failed
delivery returns HTTP 503 and does not leave a usable OTP behind.

For local development only, Django's console email backend prints the code in the
server terminal. The app can auto-fill it in DEBUG mode; release builds never receive
`debug_otp`. The email → code flow is in
`lib/features/auth/email_login_screen.dart`.


### Android build fails: "Android Gradle Plugin version 8.9.1 is lower than Flutter's minimum"

An old `android/settings.gradle` survived an extract. Fix it in one shot:

```powershell
cd C:\Users\adars\Downloads\zomato-clone
python scripts\fix_android_build.py
# or, if python is not on PATH:
.\backend\.venv\Scripts\python.exe scripts\fix_android_build.py
```

It rewrites `settings.gradle` (AGP 8.13.2 + Kotlin 2.2.20), `build.gradle`,
`app/build.gradle` (Java 17), `gradle-wrapper.properties` (Gradle 8.14) and writes
`local.properties` with your `flutter.sdk` / `sdk.dir`. Then:

```powershell
cd mobile
flutter clean
flutter run --dart-define=API_BASE_URL=http://localhost:8000/api/v1
```

Last resort while Flutter keeps nagging about Gradle 9.x:

```powershell
flutter run --android-skip-build-dependency-validation --dart-define=API_BASE_URL=http://localhost:8000/api/v1
```


### "Your project's Kotlin version (2.1.0) is lower than Flutter's minimum supported version of 2.2.20"

Newer Flutter (3.4x) requires KGP 2.2.20 or newer:

```powershell
cd C:\Users\adars\Downloads\zomato-clone\mobile
(Get-Content android\settings.gradle -Raw).Replace('2.1.0','2.2.20') | Set-Content android\settings.gradle -Encoding ASCII
Select-String android\settings.gradle -Pattern "kotlin.android"
flutter run --dart-define=API_BASE_URL=http://localhost:8000/api/v1
```

Version matrix used by this project (works with Flutter 3.35 → 3.47):
Gradle **8.14**, AGP **8.13.2**, Kotlin **2.2.20**, Java **17**, compileSdk = `flutter.compileSdkVersion`.


## Live GPS rider tracking (v10)

1. **Rider phone** (`/rider` screen, using a real rider account): toggle
   **Share live location** → geolocator reads GPS (8 m distance filter) and POSTs
   `{"latitude","longitude"}` to `POST /api/v1/delivery/partners/location/`
   (max once every 5 s). The backend stores an `OrderTrackPoint` per ping.
2. **Customer app** (`Track order`, any active order): real OpenStreetMap map —
   restaurant 🏪, home 🏠, rider 🛵 animated between pings, the GPS trail as a red
   polyline, dashed line to your door, LIVE badge, and a 10 s poll.
3. **No second phone?** Simulate the rider from the backend:

```powershell
cd C:\Users\adars\Downloads\zomato-clone\backend
.\.venv\Scripts\python.exe manage.py simulate_rider                 # newest active order
.\.venv\Scripts\python.exe manage.py simulate_rider --order 57 --steps 30 --speed 3
```

Keep the customer app open on **Track order** — the bike moves every step.
`GET /api/v1/orders/<id>/track/` also returns `track_points` (last 60 pings),
`rider.latitude/longitude`, `restaurant.{}`, `delivery.{}` and the status timeline.


## Stage-based live map (v12) — Zomato/Swiggy style

The Track screen changes with the order stage. Nobody sees the rider before pickup:

| Stage | Who acts | What the customer sees |
|---|---|---|
| `placed` | customer ordered | restaurant pin, badge **COOKING**, "order restaurant ko chala gaya" |
| `accepted` / `preparing` | partner taps Accept → Start preparing | restaurant pin with pulsing radar rings, animated 🍳, "khana ban raha hai · approx N min" |
| `ready` | partner taps Mark ready | pin becomes 🛍️, badge **PACKED**, "rider assign ho raha hai" |
| `ready` + partner taps **Assign rider** | partner picks a rider from the sheet | rider card appears (name/phone/rating) |
| `picked_up` / `out_for_delivery` | rider taps Picked up / Out for delivery | map switches to 🛵 **LIVE · Ns ago**, GPS trail polyline, dashed line to your door, bike animates between pings |
| `delivered` | rider taps Mark delivered | ✅ DELIVERED, trail stays |

Backend endpoints used: `accept`, `preparing`, `ready`, `assign_rider_for_restaurant`
(`GET /delivery/partners/available_riders/` feeds the picker), `picked_up`,
`out_for_delivery`, `delivered`. `DeliveryPartner.assign()` no longer moves the
order back to `accepted`, so a handover keeps the `ready` stage.

Map tiles: `lib/core/widgets/map_tiles.dart` tries OpenStreetMap → OSM France →
OpenTopoMap automatically. Native builds get tiles with our User-Agent; the Flutter
**web** build cannot load them (tile servers send no CORS headers) — use the phone.
