# Push notifications — v14

Do cheezein kaam kar rahi hain:

1. **In-app push banner** (aaj hi chal raha hai, koi setup nahi) — backend har order
   stage pe `Notification` row banata hai, app har 15s me poll karti hai aur
   Zomato jaisa top banner dikhati hai. Banner tap → live tracking screen.
2. **Real FCM (system tray) push** — optional. Iske liye Firebase project chahiye
   (neeche exact steps). Backend already ready hai: `Notification.fcm_token`
   field + `POST /api/v1/auth/me/fcm-token/` + `FCM_SERVER_KEY` env var.

## Kya kya v14 me ho gaya

| Layer | Change |
|---|---|
| `orders/models.py` | `Order.set_status()` ab har stage pe customer ko notify karta hai (`accepted`, `preparing`, `ready`, `picked_up`, `out_for_delivery`, `delivered`, `cancelled`) — title/body Hinglish, deep link ke liye `data.order_id` |
| `notifications/services.py` | `notify()` pehle se hi FCM dry-run/log + real send karta hai jab `FCM_SERVER_KEY` set ho |
| `NotificationProvider` | 15s polling, `fresh` queue (duplicate banner nahi), filter (`all/order/delivery/offer/payment/system`), swipe delete, token register |
| `PushBannerHost` | `MaterialApp.builder` ke andar — har screen ke upar slide-in banner, 5s auto hide, tap → `/track/<id>` |
| Notifications screen | filter chips, Today/Earlier grouping, unread highlight + dot, "Track order ›", swipe-to-clear, mark-all-read |

## Real FCM enable karne ke steps (optional, 10 min)

```powershell
cd C:\Users\adars\Downloads\zomato-clone\mobile
# 1) Firebase CLI (ek hi baar)
npm install -g firebase-tools
dart pub global activate flutterfire_cli

# 2) Firebase project se link (google-services.json khud ban jayega)
flutterfire configure --project=<your-firebase-project-id>
```

Phir `pubspec.yaml` me line uncomment karo:

```yaml
  firebase_core: ^3.8.0
  firebase_messaging: ^15.1.6
```

Aur `lib/main.dart` ke `runApp` se pehle (ya `PushBannerHost._boot()` me):

```dart
await Firebase.initializeApp();
final token = await FirebaseMessaging.instance.getToken();
if (token != null) context.read<NotificationProvider>().registerPushToken(token);
```

Backend (PowerShell, `backend\.venv` wale shell me):

```powershell
# Firebase console → Project settings → Cloud Messaging → Server key
$env:FCM_SERVER_KEY = "AAAA...your-server-key"
.\.venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000
```

Bas. Ab `notify()` real push bhejega — app band ho tab bhi order update aayega.
Bina Firebase ke bhi app ke andar banner + notification centre poora kaam karta hai.
