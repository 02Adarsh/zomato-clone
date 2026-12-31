# 🍽️ Zomato Clone — Full-Stack Food Delivery Platform

A production-shaped Zomato clone: **Django REST Framework** backend + **Flutter** app, covering
customer apps, restaurant partner tooling, delivery-partner dispatch and an admin console.
Both halves are real, runnable code that was compiled and tested — not scaffolding.

| | |
|---|---|
| **Backend** | Django 6 · DRF · SimpleJWT · PostgreSQL/SQLite · drf-spectacular · Celery-ready hooks |
| **Mobile app** | Flutter 3.27 · Provider · go_router · Dio · cached_network_image |
| **Verified** | Django auth + nullable-phone checkout tests · Flutter web + fresh AOT APK checks · email-only browser regression |

---

## 1. What is included

### Customer app (Flutter)
- **Onboarding → email OTP login (production) → home** with the Zomato-style layout
- **Discovery**: photo offer carousel, "what's on your mind" dish circles, cuisines, and four personalised rails — *For you*, *Meals under ₹250*, *Healthy*, *Dine out* — plus top-rated / fastest / pure-veg, distance-aware sorting
- **Search**: unified restaurant + dish search with debounce, veg filter, rating filter, 5 sort modes
- **Restaurant page**: cover hero, ratings histogram, tabbed menu/reviews, veg-only toggle, item customisation sheet (portions + add-ons + notes)
- **Cart**: quantity steppers, "replace cart?" flow across restaurants, coupon apply/remove, rider tip, instructions, live bill breakdown
- **Checkout**: saved addresses, configured payment methods, wallet usage, order placement
- **Live tracking**: ETA countdown, animated progress, rider card with call button, 7-step timeline, delivery OTP, cancel + rate + reorder
- **Account**: profile edit, wallet balance/order history (top-up requires a real gateway), referral code, favourites, addresses CRUD with default flag, notifications, order history

### 2026 features (built end to end)
- **Zomato Gold**: plan sheet (₹99/3-mo, ₹999/yr, Silver), membership status card, subscribe/extend/cancel, auto-renew, and Gold-aware pricing — free delivery above ₹99, surge + rain fees waived, member savings line on the bill
- **Fee transparency**: platform fee ₹14.90, rain fee ₹9, surge ₹15 shown as their own bill rows (exactly how Zomato surfaces them since 2025)
- **Meals under ₹250**: curated budget rail + full screen, savoury-first ranking, "budget" copy on home
- **Healthy mode**: <550 kcal rail + health tags (`high-protein`, `low-carb`, `vegan`…) + three **Healthy Subscriptions** (5/7/15-day meal plans) with subscribe flow
- **Dine out**: bookable venues with real interiors, 30-minute slots from 12:00–10:30 PM with live capacity, party size, occasion, instant confirmation + reservation list
- **Zomato Gift**: buy a gift card (₹100–₹10,000, message + themed design), share the code, redeem to wallet
- **Refer & earn**: personal code, apply a friend's code once, tracked invite/earn counters
- **Help & support**: ticket list + chat thread with instant auto-reply, order-scoped tickets
- **Delivery preferences**: no-cutlery (plastic-free), contactless drop, priority prep — persisted on the cart
- **Editorial collections**: 9 "what's on your mind" collections + `meals-under-250`, `healthy-picks`, `trending-now`
- **All imagery served by the backend** — 77 real photographs under `/media/` (dishes, cuisines, restaurant covers, banners) with attribution in `backend/media/IMAGE_CREDITS.json`; no hotlinks, no placeholders

### Backend (Django REST)
- **Auth**: email OTP through SMTP in production (throttled, expiry + attempt limits), JWT access/refresh with auto-refresh on the client, role-based accounts; legacy phone/Google flows are disabled when `EMAIL_ONLY_AUTH=1`
- **Catalogue**: cuisines, restaurants (geo distance, radius, open-now, veg, price, rating, sort), menu categories, items with variants/add-ons, partner CRUD
- **Cart & pricing engine**: single source of truth for subtotal, delivery fee, packaging, GST, platform fee, coupon discount, wallet, tip
- **Orders**: atomic placement, immutable order snapshots, 9-state lifecycle, status audit log, cancel + refund to wallet, reorder, live tracking payload
- **Promotions**: percentage/flat/free-delivery coupons with per-user & global limits, first-order rule, restaurant scoping, home banners
- **Payments**: gateway abstraction (`mock` works offline; Razorpay/Stripe wired + webhook endpoint), refunds, wallet ledger
- **Delivery**: partner profiles, availability toggle, GPS breadcrumbs, dispatch broadcast, earnings & payouts
- **Reviews**: verified-order reviews, rating histogram, helpful votes, owner responses, denormalised restaurant rating
- **Notifications**: in-app inbox + FCM push hook, wired into order/payment/delivery events
- **Admin**: fully configured Django admin for every model + OpenAPI/Swagger docs

---

## 2. Quickstart (5 minutes)

```bash
# 1 — backend
cd backend
python3 -m venv .venv && source .venv/bin/activate      # Windows: .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env
python manage.py migrate
# Add real restaurants and menus through /admin/ — no demo seed is loaded.
python manage.py runserver 0.0.0.0:8000
```

The Flutter web build is already compiled into `backend/webapp`, so **http://localhost:8000**
serves the app itself, and **http://localhost:8000/api/docs/** serves Swagger.
Admin console: **http://localhost:8000/admin/**.

```bash
# 2 — mobile app (native)
cd mobile
flutter pub get
flutter run                 # Android emulator → talks to 10.0.2.2:8000 automatically
```

### Login

Production uses **real email OTP login through Brevo SMTP** and never seeds demo
accounts. For local development, the console prints the code; production never
returns `debug_otp`. Set `EMAIL_ONLY_AUTH=1` and the Brevo SMTP variables described
in `DEPLOY-RENDER.md`.

### Run it on a phone

The same Django server serves the Flutter build, so a phone on your Wi-Fi can use the app
straight away, and `mobile/` builds to a real Android/iOS app against the same API.

```bash
./scripts/serve_for_phone.sh         # prints http://<lan-ip>:8000 — open it on the phone
cd mobile && flutter run --dart-define=API_BASE_URL=http://<lan-ip>:8000/api/v1
```

Full walkthrough (browser, USB + `adb reverse`, APK, iPhone, troubleshooting table):
[`docs/MOBILE.md`](docs/MOBILE.md).

---

## 3. Architecture

```
Flutter app (Dart)                        Django API (Python)
┌──────────────────────────┐   Dio/JWT   ┌───────────────────────────────┐
│ features/  screens        │ ──────────► │ accounts   auth, OTP, JWT     │
│ state/     ChangeNotifiers│ ◄────────── │ restaurants catalogue, menu   │
│ data/      models + repos │   JSON      │ orders     cart, pricing      │
│ core/      theme, api,    │             │ promotions coupons, banners   │
│            widgets, router│             │ payments   gateway + webhook  │
└──────────────────────────┘             │ delivery   riders, tracking   │
                                          │ reviews    ratings, responses │
   Token storage: shared_preferences      │ notifications in-app + FCM    │
   Auto refresh on 401                    └───────────────────────────────┘
```

**Repository layout**

```
zomato_clone/
├── backend/
│   ├── config/                 settings, urls, wsgi/asgi
│   ├── core/                   base model, pagination, permissions, targeted seed cleanup
│   ├── accounts/               User, OTP, Address, Favorite, wallet
│   ├── restaurants/            Restaurant, Cuisine, Menu*, filters
│   ├── orders/                 Cart, Order, pricing engine, lifecycle
│   ├── promotions/             Coupon, Offer, redemptions
│   ├── payments/               Payment, gateway services, webhook
│   ├── growth/                 Gold, meal plans, dine-out, gift cards, referral, support,
│   │                           budget/healthy/discovery rails
│   ├── delivery/               DeliveryPartner, payouts, track points
│   ├── reviews/                Review, votes, histogram
│   ├── notifications/          Notification, FCM hook
│   └── webapp/                 compiled Flutter web bundle (served at /)
├── mobile/
│   ├── lib/core/               config, theme, api client, shared widgets, router
│   ├── lib/data/               models + repositories
│   ├── lib/state/              providers (auth, cart, orders, home, location, notifications)
│   ├── lib/features/           splash, onboarding, auth, home, search, restaurant,
│   │                           cart, checkout, orders, profile, notifications,
│   │                           gold, discovery, dining, rewards, support
│   └── test/                   15 unit + widget tests
├── docs/                       API.md, DEPLOYMENT.md, screenshots
├── scripts/api_smoke_test.py   disposable local-development API journey
├── scripts/reset_demo_state.py safe wrapper for targeted seed cleanup
├── tests/e2e_web_test.py       email-only Playwright browser regression
├── docker-compose.yml          local Postgres + gunicorn, no automatic seed
└── Makefile                    make install / seed-dev / run / test / web / docker
```

---

## 4. Screenshots

| Home | Restaurant menu | Cart |
|---|---|---|
| ![](docs/screens/04_home.png) | ![](docs/screens/05_restaurant.png) | ![](docs/screens/08_cart.png) |

| Checkout | Live tracking | Account |
|---|---|---|
| ![](docs/screens/10_checkout.png) | ![](docs/screens/11_tracking.png) | ![](docs/screens/14_profile.png) |

| Zomato Gold | Meals under ₹250 | Healthy mode |
|---|---|---|
| ![](docs/screens/15_gold.png) | ![](docs/screens/16_budget.png) | ![](docs/screens/17_healthy.png) |

| Dine out | Table booked | Gift cards |
|---|---|---|
| ![](docs/screens/18_dineout.png) | ![](docs/screens/22_dineout_booking.png) | ![](docs/screens/19_gift_cards.png) |

| Refer & earn | Help & support | Support chat |
|---|---|---|
| ![](docs/screens/20_referral.png) | ![](docs/screens/21_support.png) | ![](docs/screens/23_support_chat.png) |

More in [`docs/screens/`](docs/screens) — onboarding, login, explore, orders, coupon and Gold-active flows.

---

## 5. Testing

```bash
cd backend && python manage.py test accounts orders   # auth + checkout regressions
cd ../mobile && flutter test                         # Flutter unit/widget tests
cd .. && python tests/e2e_web_test.py               # email-only browser regression
# The browser test uses a disposable local DEBUG database and email OTP.
```

| Suite | Covers | Result |
|---|---|---|
| `scripts/api_smoke_test.py` | local development API journey (use email OTP for the auth portion) | development only |
| `mobile/test/*` | money formatting, JSON→model parsing, cart lookups, tracking timeline, widget rendering | **15/15** |
| `tests/e2e_web_test.py` | real release web bundle: email request → code → verification; no Google/phone/demo login | local regression |

---

## 6. Feature parity with Zomato

| Zomato feature | Status | Where |
|---|---|---|
| Restaurant discovery, cuisines, collections | ✅ | `/api/v1/home/`, `/restaurants/` |
| Search restaurants + dishes | ✅ | `/api/v1/search/` |
| Ratings, reviews, photos, owner replies | ✅ | `reviews` app |
| Menu with variants, add-ons, veg markers, bestsellers | ✅ | `restaurants` app |
| Cart, coupon, tip, instructions, packaging/taxes | ✅ | `orders` app |
| Checkout, COD/UPI/card/netbanking/wallet | ✅ | `payments` app |
| Live order tracking, rider details, OTP handover | ✅ | `/orders/{id}/track/` |
| Order history, reorder, cancel, refund | ✅ | `orders` app |
| Offers, coupons, referral & loyalty | ✅ | `promotions`, `accounts` |
| Wallet & refunds | ✅ | `/api/v1/wallet/` |
| Saved addresses, multiple labels | ✅ | `accounts` app |
| Notifications (in-app + push hook) | ✅ | `notifications` app |
| Restaurant partner portal (menu, open/close, order flow) | ✅ API + admin | `/restaurants/{slug}/toggle_open/`, `/orders/{id}/accept/` |
| Delivery partner app (earnings, availability, GPS) | ✅ API | `/delivery/partners/me/` |
| Map view of the rider | 🔌 plug-in point | `google_maps_flutter` hook in `tracking_screen.dart` |
| Real payment capture | 🔌 keys required | `RAZORPAY_KEY_ID/SECRET` in `.env` |
| Help & support chat (tickets + messages) | ✅ | `growth/support/` |
| Zomato Gold (plans, status, subscribe/extend/cancel) | ✅ | `/api/v1/membership/…` |
| Gold-aware pricing (free delivery ≥ ₹99, surge/rain waived) | ✅ | `orders/services.py` |
| Platform fee / rain fee / surge fee line items | ✅ | `orders/services.py` |
| Meals under ₹250 (curated budget assortment) | ✅ | `/api/v1/discovery/budget/` |
| Healthy mode + healthy meal subscriptions | ✅ | `/api/v1/discovery/healthy/`, `/meal-plans/` |
| Dine out — table booking with slot capacity | ✅ | `/api/v1/dining/…` |
| Gift cards | ✅ | `/api/v1/gift-cards/` |
| Referral programme | ✅ | `/api/v1/referral/…` |
| Editorial collections ("what's on your mind") | ✅ | `/api/v1/discovery/collections/<slug>/` |
| Personalised "for you" rail (slot-aware) | ✅ | `/api/v1/discovery/for-you/` |
| Plastic-free / no-cutlery, contactless delivery | ✅ | `PATCH /api/v1/cart/preferences/` |
| Zomato Pay (in-restaurant payment) | 🚧 roadmap | needs POS/gateway integration |
| Co-branded card offers, promoted slots | 🚧 roadmap | ad-serving + card issuer tie-up |
| Quick commerce (Blinkit), District going-out events | 🚧 out of scope | separate products in Eternal's stack |

---

## 7. Configuration

All backend settings are environment-driven — copy `backend/.env.example` to `backend/.env`.

| Variable | Default | Purpose |
|---|---|---|
| `SECRET_KEY` | dev key | **change in production** |
| `DEBUG` | `True` | local development; production must be `False` |
| `DB_ENGINE` | `sqlite` | set `postgres` for Postgres |
| `OTP_DEBUG_RETURN` | `True` in DEBUG | echoes OTP only in local development; always false in production |
| `EMAIL_ONLY_AUTH` | `!DEBUG` | production is forced to email-only auth |
| `EMAIL_HOST` / `EMAIL_PORT` / `EMAIL_USE_TLS` | empty / `587` / true | SMTP host, port and STARTTLS (Brevo: `smtp-relay.brevo.com`, `587`, true) |
| `EMAIL_HOST_USER` / `EMAIL_HOST_PASSWORD` | empty | Brevo SMTP login and SMTP key (not an API key) |
| `DEFAULT_FROM_EMAIL` | SMTP login fallback | verified sender address for production email |
| `PAYMENT_GATEWAY` | `mock` | `mock` \| `razorpay` \| `stripe` |
| `RAZORPAY_KEY_ID` / `RAZORPAY_KEY_SECRET` | empty | enables real Razorpay checkout |
| `FCM_SERVER_KEY` | empty | enables push notifications |
| `CORS_ALLOWED_ORIGINS` | `localhost:3000` | extra origins when `DEBUG=False` |
| `PLATFORM_FEE` | `14.90` | per-order platform fee (Zomato's 2026 rate) |
| `RAIN_FEE` / `SURGE_FEE` | `9` / `15` | weather + peak-hour fees, waived for Gold |
| `GOLD_FREE_DELIVERY_ABOVE` | `99` | Gold free-delivery threshold |
| `BUDGET_MEAL_CAP` | `250` | "meals under ₹250" cutoff |
| `HEALTHY_CALORIE_LIMIT` | `550` | healthy-mode kcal ceiling |
| `REFERRAL_REWARD` | `100` | wallet credit per successful referral |
| `DINING_SLOT_CAPACITY` | `6` | covers per dine-out slot |
| `GIFT_CARD_MIN` | `100` | minimum gift-card value |

Flutter API endpoint override:

```bash
flutter run --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1
```

Defaults: web served by Django → same origin · Android emulator → `10.0.2.2:8000` · iOS/desktop → `localhost:8000`.

---

## 8. Deploying

See [`docs/DEPLOYMENT.md`](docs/DEPLOYMENT.md). Short version:

```bash
docker compose up --build        # local Postgres + gunicorn; no automatic seed
```

For Render, follow [`DEPLOY-RENDER.md`](DEPLOY-RENDER.md). Production requires
`DEBUG=False`, a strong `SECRET_KEY`, Postgres, Brevo SMTP, `EMAIL_ONLY_AUTH=1`,
HTTPS, and real admin-created content. Build the Android app with
`flutter build apk --release --dart-define=EMAIL_ONLY_AUTH=true`.

---

## 9. Documentation

- [`docs/API.md`](docs/API.md) — every endpoint with payloads and the 55-check journey
- [`docs/MOBILE.md`](docs/MOBILE.md) — running the app on Android/iOS (browser, USB, APK, iOS)
- [`docs/DEPLOYMENT.md`](docs/DEPLOYMENT.md) — Docker, nginx, Postgres, mobile release, go-live checklist
- `/api/docs/` — interactive Swagger UI served by the running backend

---

## 10. Honest scope notes

- **Payments**: the `mock` gateway is for local DEBUG development. Production non-COD
  confirmation is blocked until a real gateway is configured, and wallet top-up returns
  503 outside DEBUG. Razorpay order creation/HMAC webhook verification is implemented
  in source but still needs live keys and dedicated security/integration tests.
- **Maps**: the tracking screen ships a stylised map painter; drop in `google_maps_flutter` with a
  billing-enabled API key to plot the real rider trail (breadcrumbs are already stored server-side).
- **Background jobs**: rider assignment/push are synchronous hooks with Celery-shaped seams — swap in
  `celery` + Redis for production volume.
- **Imagery**: all photos are served from `backend/media/` with per-file attribution in
  `IMAGE_CREDITS.json`; `manage.py apply_real_photos --reset` re-imports them. Add your own
  licensed photography before publishing.
- **Legal**: "Zomato" is a trademark of its owner. This is a learning/engineering exercise — rebrand
  before publishing anything.
