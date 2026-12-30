# API Reference — Zomato Clone

Base URL: `http://localhost:8000/api/v1`
Interactive docs (Swagger UI): `http://localhost:8000/api/docs/` · schema: `/api/schema/`

**Auth header** for every protected endpoint:

```
Authorization: Bearer <access_token>
```

Tokens come from `/auth/login/`, `/auth/otp/verify/` or `/auth/register/`.
Access tokens live 120 min, refresh tokens 30 days (`/auth/token/refresh/`); the Flutter client
refreshes automatically on a 401 and retries once.

**Pagination envelope** (`?page=&page_size=`):

```json
{ "count": 42, "page": 1, "pages": 3, "page_size": 20,
  "next": "...", "previous": null, "results": [ ... ] }
```

**Error envelope** (every failure):

```json
{ "detail": "Human readable message", "errors": {"field": ["reason"]}, "code": 400 }
```

---

## 1. Authentication & profile

| Method | Path | Auth | Description |
|---|---|---|---|
| POST | `/auth/register/` | — | Create an account (phone, name, optional password/referral) |
| POST | `/auth/login/` | — | Phone + password → `{user, tokens}` |
| POST | `/auth/otp/send/` | — | Send a 6-digit OTP (throttled 10/min) — dev echoes `debug_otp` |
| POST | `/auth/otp/verify/` | — | Verify OTP → logs in, creating the account on first use |
| POST | `/auth/logout/` | ✔ | Blacklists the refresh token |
| POST | `/auth/token/refresh/` | — | Rotate the access token |
| GET | `/auth/check-phone/?phone=` | — | `{exists, has_password}` — drives the login UX |
| GET/PATCH/DELETE | `/me/` | ✔ | Profile read / update (multipart avatar) / soft delete |
| POST | `/me/fcm-token/` | ✔ | Register the device push token |
| GET | `/wallet/` | ✔ | Balance, loyalty points, referral code, lifetime spend |
| POST | `/wallet/` | ✔ | Top up `{amount}` (mock gateway) |

```http
POST /api/v1/auth/otp/send/
{ "phone": "9999999999", "purpose": "login" }

200 OK
{ "message": "OTP sent to +91 9999999999", "expires_in": 300,
  "is_new_user": false, "debug_otp": "482913" }
```

**Addresses** — `GET/POST /addresses/`, `GET/PATCH/DELETE /addresses/{id}/`, `POST /addresses/{id}/set_default/`
(labels `home|work|other`, lat/lng, max 10 per user).

**Favourites** — `GET/POST /favorites/`, `POST /favorites/toggle/ {"restaurant": 18}`.

---

## 2. Discovery

| Method | Path | Description |
|---|---|---|
| GET | `/home/?lat=&lng=` | Home feed: `promoted`, `top_rated`, `fast_delivery`, `pure_veg`, `cuisines` |
| GET | `/restaurants/` | Paginated list with filters (below) |
| GET | `/restaurants/{slug}/` | Detail + grouped menu + gallery + rating stats |
| GET | `/restaurants/{slug}/menu/` | Menu categories only |
| POST | `/restaurants/{slug}/toggle_favorite/` | Add/remove favourite |
| PATCH | `/restaurants/{slug}/toggle_open/` | Partner: open/close the kitchen |
| GET | `/restaurants/my_restaurant/` | Partner: own restaurant |
| GET | `/search/?q=` | Unified search → `restaurants[]` + `dishes[]` |
| GET | `/cuisines/`, `/cuisines/popular/` | Cuisine taxonomy |
| GET | `/menu-items/?restaurant=&q=&veg=&category=` | Item browse (partners can CRUD) |
| PATCH | `/menu-items/{id}/availability/` | Partner: mark sold out |

**Restaurant filters**: `q`, `cuisine` (comma-separated slugs), `veg`, `min_rating`,
`max_price_for_two`, `locality`, `city`, `open_now`, `has_offer`, `sort`
(`rating|delivery_time|price_low|price_high|popular|newest`), plus `lat`/`lng`/`radius_km`
for distance sorting and filtering.

```http
GET /api/v1/restaurants/?lat=25.61&lng=85.12&sort=rating&veg=true&page_size=2

200 OK
{ "count": 8, "results": [{
    "id": 20, "name": "Napoli Pizzeria", "slug": "napoli-pizzeria",
    "cuisines": ["Pizza", "Continental"], "image": "http://…/media/restaurants/napoli-pizzeria.jpg",
    "locality": "Patliputra Colony", "city": "Patna", "veg_type": "both",
    "rating": "4.7", "rating_count": 3, "price_for_two": "600.00",
    "delivery_fee": "25.00", "min_order": "149.00",
    "delivery_time_label": "35-45 mins", "is_promoted": true,
    "is_currently_open": true, "distance_km": "1.8",
    "offer_text": "50% OFF up to ₹150", "is_favorite": false }] }
```

---

## 3. Cart

| Method | Path | Description |
|---|---|---|
| GET | `/cart/` | Cart + items + live bill `totals` |
| DELETE | `/cart/` | Empty the cart |
| POST | `/cart/items/` | Add `{menu_item, quantity, variant?, addons?[], notes?, replace?}` |
| PATCH | `/cart/items/{id}/` | `{quantity}` (0 removes) |
| DELETE | `/cart/items/{id}/` | Remove a line |
| POST | `/cart/coupon/` | Apply `{code}` |
| DELETE | `/cart/coupon/` | Remove the coupon |
| PATCH | `/cart/preferences/` | `{tip, instructions, no_cutlery, contactless, scheduled_for}` |

A cart is locked to one restaurant. Adding an item from another returns **409** with
`code: "cart_conflict"`; repeat with `"replace": true` to discard the old cart (the app shows the
"Replace cart items?" dialog).

**Bill `totals`** returned by `/cart/`:

```json
{ "item_count": 2, "subtotal": "518.00", "delivery_fee": "0.00",
  "packaging_charge": "25.00", "tax_amount": "25.90", "platform_fee": "14.90",
  "rain_fee": "9.00", "surge_fee": "0.00", "discount": "100.00",
  "wallet_used": "0.00", "tip": "20.00", "total": "487.80", "savings": "129.00",
  "is_gold": true, "gold_plan": "Zomato Gold · 3 months", "member_savings": "29.00",
  "priority_delivery": true, "no_cutlery": true, "contactless": false,
  "amount_to_free_delivery": "0.00", "free_delivery_threshold": 499 }
```

Pricing rules (all in `config/settings.py`): delivery fee waived above **₹499** (Gold: above
**₹99**), GST **5%**, platform fee **₹14.90**, rain fee **₹9** and surge **₹15** when conditions
apply (**both waived for Gold**, which also adds `priority_delivery` and reports
`member_savings`), packaging from the restaurant, coupon applied last, then wallet, then tip.

---

## 4. Orders

| Method | Path | Description |
|---|---|---|
| POST | `/orders/` | Place the order from the cart |
| GET | `/orders/` | Paginated orders (scoped by role) |
| GET | `/orders/active/` | Live orders (home-screen banner) |
| GET | `/orders/history/` | Completed/cancelled orders |
| GET | `/orders/summary/` | Totals + loyalty |
| GET | `/orders/{id}/` | Detail incl. status timeline |
| GET | `/orders/{id}/track/` | Tracking payload (progress, ETA, rider, OTP) |
| POST | `/orders/{id}/cancel/` | `{reason}` → refunds to wallet |
| POST | `/orders/{id}/reorder/` | Rebuild the cart from a past order |
| POST | `/orders/{id}/accept/` · `/reject/` · `/preparing/` · `/ready/` | Restaurant partner flow |
| POST | `/orders/{id}/assign_rider/` · `/picked_up/` · `/out_for_delivery/` · `/delivered/` | Rider flow |

```http
POST /api/v1/orders/
{ "address": 1, "payment_method": "cod", "coupon_code": "FLAT100",
  "wallet_used": 0, "tip": 20, "instructions": "Ring the bell twice" }

201 Created
{ "message": "Order placed successfully.",
  "order": { "id": 15, "order_number": "ZC3EKY2C2J", "status": "accepted",
             "total": "493.90", "eta_minutes": 38, "delivery_otp": "1234",
             "items": [ … ], "restaurant": { … } },
  "payment": { "gateway": "mock", "payment_id": 7, "amount": "493.90" } }
```

**Status lifecycle**

```
placed → accepted → preparing → ready → picked_up → out_for_delivery → delivered
                                   ↘ cancelled (refund to wallet) ↘ refunded
```

`GET /orders/{id}/track/` returns what the tracking screen draws:

```json
{ "order_number": "ZC3E4…", "status": "out_for_delivery", "progress": 88,
  "eta_minutes": 12, "is_active": true,
  "timeline": [{"status": "placed", "label": "Order placed", "at": "…"}],
  "rider": {"name": "Imran Ali", "phone": "9000000003", "vehicle": "bike · BR01 AB 1033",
            "rating": "4.5", "latitude": "25.6093", "longitude": "85.1235"},
  "restaurant": {"name": "Spicy Bites", "lat": 25.6, "lng": 85.1},
  "delivery": {"address": "Flat 402, …", "latitude": "25.6189", "longitude": "85.1172", "otp": "1234"} }
```

---

## 5. Promotions

| Method | Path | Description |
|---|---|---|
| GET | `/coupons/` | Public promoted coupons |
| GET | `/coupons/available/?restaurant=` | Usable for a restaurant / platform-wide |
| GET | `/coupons/{code}/` | Coupon detail |
| POST | `/coupons/validate/` | `{code, subtotal, restaurant?}` → discount preview |
| GET | `/offers/?placement=home_hero` | Home banners |

Coupon guards: active window, `min_order`, restaurant scope, `usage_limit`, `per_user_limit`,
`first_order_only`.

---

## 6. Payments

| Method | Path | Description |
|---|---|---|
| GET | `/payments/methods/` | Available methods for the checkout screen |
| GET | `/payments/` | User's payment history |
| POST | `/payments/initiate/` | `{order}` → gateway payload (Razorpay order / mock intent) |
| POST | `/payments/{id}/confirm/` | Mock/UPI confirmation `{success: true}` |
| POST | `/payments/{id}/refund/` | Admin refund → credits the wallet |
| POST | `/payments/webhook/razorpay/` | `payment.captured` / `payment.failed` |

---

## 7. Delivery partners

| Method | Path | Description |
|---|---|---|
| GET/PATCH | `/delivery/partners/me/` | Profile + active order |
| POST | `/delivery/partners/availability/` | Online/offline toggle |
| POST | `/delivery/partners/location/` | `{latitude, longitude}` → GPS breadcrumb |
| GET | `/delivery/partners/available_orders/` | Orders awaiting a rider |
| GET | `/delivery/partners/earnings/` | Today/lifetime earnings + payouts |

---

## 8. Reviews & notifications

| Method | Path | Description |
|---|---|---|
| GET | `/reviews/?restaurant={id}` | Restaurant reviews |
| POST | `/reviews/` | Create (delivered orders only, one per order) |
| GET | `/reviews/summary/?restaurant={id}` | Average + 5→1 histogram |
| POST | `/reviews/{id}/helpful/` | Toggle "helpful" vote |
| POST | `/reviews/{id}/respond/` | Restaurant owner reply |
| GET | `/notifications/` | Inbox |
| GET | `/notifications/unread_count/` | Badge count |
| POST | `/notifications/{id}/read/` · `/notifications/read_all/` | Mark read |

---

## 9. Zomato 2026 modules

Everything the current app adds on top of classic delivery: Gold, budget assortment, healthy
mode, dine-out bookings, gift cards, referrals, support chat and editorial collections.
Seeded with `python manage.py seed_growth`.

### 9.1 Zomato Gold — `growth/`

| Method | Path | Description |
|---|---|---|
| GET | `/membership/plans/` | Active plans (`gold-3m` ₹99/90d, `gold-12m` ₹999/365d, `silver-3m` ₹49/90d) |
| GET | `/membership/me/` | Current membership: `status`, `plan`, `expires_at`, `days_left`, `auto_renew` |
| POST | `/membership/subscribe/` | `{plan: "gold-3m", auto_renew: true}` → **201**, debits wallet |
| POST | `/membership/cancel/` | `{immediate?: false}` → stops auto-renew / ends early |

```json
POST /api/v1/membership/subscribe/  { "plan": "gold-3m" }
201 Created
{ "id": 7, "status": "active", "plan": {"code": "gold-3m", "price": "99.00", "duration_days": 90},
  "started_at": "2026-12-27T10:02:11+05:30", "expires_at": "2027-03-27T10:02:11+05:30",
  "days_left": 90, "auto_renew": true,
  "benefits": {"free_delivery_above": 99, "platform_fee_waived": false,
               "surge_waived": true, "rain_fee_waived": true, "priority_delivery": true} }
```

Orders placed while Gold is active get the waived fees and `member_savings` until it expires.

### 9.2 Discovery rails — `growth/discovery/`

| Method | Path | Description |
|---|---|---|
| GET | `/discovery/mind/` | "What's on your mind" — 9 curated collections with photo + hero dish |
| GET | `/discovery/budget/` | Meals under ₹250 (savoury-first, `?max=` override) |
| GET | `/discovery/healthy/` | Dishes under 550 kcal + the three healthy meal plans |
| GET | `/discovery/collections/{slug}/` | One collection: subtitle, hero image, dishes |
| GET | `/discovery/for-you/` | Slot-aware personal rail (`headline` + `items`) |

```
GET /api/v1/discovery/for-you/      # at 13:05 IST
{ "headline": "Lunch picks for you", "slot": "lunch", "count": 12, "items": [ …dish tiles… ] }
```

The home feed (`GET /api/v1/home/`) already embeds these rails under `mind`, `budget`,
`healthy`, `for_you`, `meal_plans`, `gold_teaser`, `dineout` so the app renders the whole
screen from one request.

### 9.3 Healthy subscriptions — `growth/`

| Method | Path | Description |
|---|---|---|
| GET | `/meal-plans/` | Plans: `veg-5d`, `protein-7d`, `light-15d` with price/day + perks |
| POST | `/meal-plans/{pk}/subscribe/` | `{start_date, address}` → **201**, wallet or UPI |
| GET | `/meal-plans/subscriptions/` | My plans with `days_left` + delivery window |

### 9.4 Dine out — `growth/dining/`

| Method | Path | Description |
|---|---|---|
| GET | `/dining/venues/` | Bookable venues (real interiors, offers, cuisine, distance) |
| GET | `/dining/slots/?restaurant=<slug>&date=YYYY-MM-DD` | 30-min slots 12:00–22:30 with `available`/`left` |
| POST | `/dining/bookings/` | `{restaurant, date, slot, guests, occasion?, notes?}` → **201** |
| GET | `/dining/bookings/` | My reservations (`confirmed` / `cancelled`) |
| POST | `/dining/bookings/{id}/cancel/` | Free cancellation |

Slots are capacity-aware (`DINING_SLOT_CAPACITY=6` covers each); full slots return
`available: false` instead of failing the booking silently.

### 9.5 Gift cards & referral — `growth/`

| Method | Path | Description |
|---|---|---|
| GET | `/gift-cards/` | Cards I bought / received (`GIFT…` code, balance, expiry) |
| POST | `/gift-cards/` | `{amount, recipient_name, recipient_phone?, message?, theme?}` (₹100–₹10,000) |
| POST | `/gift-cards/redeem/` | `{code}` → credits the wallet |
| GET | `/referral/me/` | My code, invites, earned, `REFERRAL_REWARD=100` |
| POST | `/referral/apply/` | `{code}` — one-time, self-referral rejected |

### 9.6 Help & support — `growth/support/`

| Method | Path | Description |
|---|---|---|
| GET | `/support/tickets/` | My tickets (`open` / `resolved`) with last message |
| POST | `/support/tickets/` | `{subject, message, order?, category}` → **201** + instant auto-reply |
| GET | `/support/tickets/{id}/` | Full thread, messages ordered oldest → newest |
| POST | `/support/tickets/{id}/messages/` | `{message}` → appends and returns the refreshed thread |

---

## 10. Health

```http
GET /api/v1/health/
200 OK
{ "status": "ok", "database": "up", "version": "1.0.0", "time": "2026-12-27T01:12:00+05:30" }
```

---

## 11. The 55-check smoke test

`scripts/api_smoke_test.py` walks the entire customer journey against a live server:

```
health · home feed · restaurant list (+distance) · dish search · cuisine+veg filter ·
restaurant detail+menu · OTP send · OTP verify+JWT · profile · password login ·
add to cart · add second item · cart totals · apply coupon · coupon validate ·
saved addresses · place order · live tracking · active orders · order history ·
reorder · cancel · payment methods · offer banners · rating histogram ·
post review · notifications · wallet summary · unified search ·
backend-served imagery (dishes, cuisines, offers) · Gold plans · Gold subscribe →
₹99 threshold + waived fees · Gold membership state · budget rail · healthy rail +
meal plans · meal-plan subscribe · mind collections · collection detail · for-you rail ·
dine-out venues · slots · booking · cancel · gift card purchase · gift card redeem ·
referral code · referral apply · support ticket + auto-reply · support thread ·
no-cutlery/contactless prefs · wallet top-up · OpenAPI schema
```

Run it with the server up:

```bash
python scripts/api_smoke_test.py     # → RESULT: 55 passed, 0 failed
```
