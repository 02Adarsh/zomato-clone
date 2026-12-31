"""Legacy local-development API journey.

Requires a disposable DEBUG database with development content and
EMAIL_ONLY_AUTH=1. Never run this script against a production database.
"""
import os
import time

import django

import sys
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent / "backend"
sys.path.insert(0, str(BASE_DIR))
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()

from rest_framework.test import APIClient

from django.conf import settings

c = APIClient()


ok, fail = [], []


def check(label, condition, detail=""):
    (ok if condition else fail).append(label)
    print(("  PASS " if condition else "  FAIL ") + label + (f"  → {detail}" if detail else ""))


if not settings.DEBUG or not settings.EMAIL_ONLY_AUTH:
    raise SystemExit("Run only with DEBUG=True and EMAIL_ONLY_AUTH=1 on a disposable development database.")
SMOKE_EMAIL = os.environ.get("SMOKE_EMAIL", f"smoke+{int(time.time())}@example.com")

print("\n== Health & discovery ==")
r = c.get("/api/v1/health/")
check("health endpoint", r.status_code == 200 and r.data["status"] == "ok", r.data)

r = c.get("/api/v1/home/?lat=25.61&lng=85.12")
check("home feed sections", r.status_code == 200 and len(r.data["promoted"]) > 0,
      f"{len(r.data.get('promoted', []))} promoted")

r = c.get("/api/v1/restaurants/?lat=25.61&lng=85.12&sort=rating")
check("restaurant list + distance", r.status_code == 200 and r.data["count"] > 0,
      f"{r.data['count']} restaurants")
first = r.data["results"][0]
print("     top:", first["name"], "| rating", first["rating"], "|", first["distance_km"], "km",
      "|", first["delivery_time_label"])

r = c.get("/api/v1/restaurants/?q=biryani")
check("search by dish name", r.status_code == 200 and any("Biryani" in x["name"] for x in r.data["results"]))

r = c.get("/api/v1/restaurants/?cuisine=south-indian&veg=true")
check("cuisine + veg filter", r.status_code == 200, f"{r.data['count']} results")

slug = c.get("/api/v1/restaurants/").data["results"][0]["slug"]
r = c.get(f"/api/v1/restaurants/{slug}/")
check("restaurant detail with menu", r.status_code == 200 and len(r.data["menu"]) > 0,
      f"{len(r.data['menu'])} categories")

print("\n== Auth ==")
r = c.post("/api/v1/auth/email-otp/request/", {"email": SMOKE_EMAIL}, format="json")
check("email OTP send", r.status_code == 200 and "debug_otp" in r.data, r.data.get("message"))
otp = r.data.get("debug_otp")

if not otp:
    raise SystemExit("This development script needs OTP_DEBUG_RETURN=True in DEBUG mode.")
r = c.post("/api/v1/auth/email-otp/verify/", {"email": SMOKE_EMAIL, "code": otp}, format="json")
check("email OTP verify + JWT", r.status_code in (200, 201) and "access" in r.data.get("tokens", {}), r.data)
access = r.data["tokens"]["access"]
c.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")

r = c.get("/api/v1/me/")
check("email profile without a fake phone", r.status_code == 200 and r.data["email"] == SMOKE_EMAIL and r.data["phone"] is None, r.data.get("name"))

r = c.post("/api/v1/auth/login/", {"phone": "0000000000", "password": "not-a-real-password"}, format="json")
check("legacy phone login disabled", r.status_code == 404, r.status_code)

print("\n== Cart ==")
# pick two real items from one restaurant (ids are dynamic)
menu = c.get(f"/api/v1/restaurants/{slug}/").data["menu"]
flat = [i for cat in menu for i in cat["items"]]
item_a, item_b = flat[0]["id"], flat[1]["id"]
print(f"     using items {item_a} ({flat[0]['name']}) and {item_b} ({flat[1]['name']})")
r = c.post("/api/v1/cart/items/", {"menu_item": item_a, "quantity": 2}, format="json")
if r.status_code == 409:
    r = c.post("/api/v1/cart/items/", {"menu_item": item_a, "quantity": 2, "replace": True}, format="json")
check("add to cart", r.status_code == 201, r.data.get("message"))
item_id = r.data["cart"]["items"][0]["id"]

r = c.post("/api/v1/cart/items/", {"menu_item": item_b, "quantity": 1}, format="json")
if r.status_code == 409:
    r = c.post("/api/v1/cart/items/", {"menu_item": item_b, "quantity": 1, "replace": True}, format="json")
check("add second item", r.status_code == 201)

r = c.get("/api/v1/cart/")
cart = r.data
check("cart totals", r.status_code == 200 and float(cart["totals"]["total"]) > 0,
      f"subtotal ₹{cart['totals']['subtotal']} → total ₹{cart['totals']['total']}")
print("     bill:", {k: cart['totals'][k] for k in
                     ['subtotal', 'delivery_fee', 'packaging_charge', 'tax_amount',
                      'platform_fee', 'discount', 'total']})

r = c.post("/api/v1/cart/coupon/", {"code": "FLAT100"}, format="json")
check("apply coupon", r.status_code == 200, r.data.get("message") or r.data.get("detail"))

r = c.post("/api/v1/coupons/validate/", {"code": "WELCOME50", "subtotal": 600}, format="json")
check("coupon validate endpoint", r.status_code in (200, 400), r.data.get("message") or r.data.get("detail"))

print("\n== Orders ==")
addr = c.get("/api/v1/addresses/").data
address_id = addr[0]["id"] if isinstance(addr, list) and addr else None
if not address_id:
    r = c.post("/api/v1/addresses/", {
        "label": "home", "receiver_name": "Smoke User", "receiver_phone": "",
        "line1": "1 Development Street", "city": "Patna", "state": "Bihar",
        "pincode": "800001", "latitude": "25.6093", "longitude": "85.1235",
    }, format="json")
    address_id = r.data.get("id") if r.status_code == 201 else None
check("saved addresses", bool(address_id), f"{len(addr) if isinstance(addr, list) else 0} addresses")

r = c.post("/api/v1/orders/", {"address": address_id, "payment_method": "cod",
                               "coupon_code": "FLAT100", "tip": 20,
                               "instructions": "Please ring the bell twice"}, format="json")
if r.status_code == 201:
    order = r.data["order"]
    check("place order", True, f"#{order['order_number']} total ₹{order['total']} status {order['status']}")
    oid = order["id"]
else:
    check("place order", False, r.data)
    oid = None

if oid:
    r = c.get(f"/api/v1/orders/{oid}/track/")
    check("live tracking", r.status_code == 200,
          f"{r.data['status_label']} · {r.data['progress']}% · ETA {r.data['eta_minutes']}m · rider={bool(r.data['rider'])}")

    r = c.get("/api/v1/orders/active/")
    check("active orders", r.status_code == 200 and len(r.data) >= 1, f"{len(r.data)} active")

    r = c.get("/api/v1/orders/history/")
    check("order history paged", r.status_code == 200 and r.data["count"] >= 1, f"{r.data['count']} past orders")

    r = c.post(f"/api/v1/orders/{oid}/reorder/")
    check("reorder", r.status_code == 200, r.data.get("message"))

    r = c.post(f"/api/v1/orders/{oid}/cancel/", {"reason": "Ordered by mistake"}, format="json")
    check("cancel order", r.status_code == 200 and r.data["status"] == "cancelled", r.data.get("cancelled_reason"))

print("\n== Payments, reviews, offers, notifications ==")
target_restaurant = c.get("/api/v1/restaurants/").data["results"][0]["id"]
r = c.get("/api/v1/payments/methods/")
check("payment methods", r.status_code == 200 and len(r.data) == 5)

r = c.get("/api/v1/offers/?placement=home_hero")
check("offer banners", r.status_code == 200 and len(r.data) >= 1, f"{len(r.data)} banners")

r = c.get(f"/api/v1/reviews/summary/?restaurant={target_restaurant}")
check("rating histogram", r.status_code == 200, r.data)

target = None
for candidate in [r0["id"] for r0 in c.get("/api/v1/restaurants/?page_size=8").data["results"]]:
    probe = c.get(f"/api/v1/reviews/?restaurant={candidate}")
    mine = [x for x in probe.data["results"] if x["user"] == c.get("/api/v1/me/").data["id"]]
    if not mine:
        target = candidate
        break
r = c.post("/api/v1/reviews/", {"restaurant": target, "rating": 5, "comment": "Great food, quick delivery!"}, format="json")
check("post review", r.status_code == 201, f"review #{r.data.get('id')} on restaurant {target}" if r.status_code == 201 else r.data)

r = c.get("/api/v1/notifications/")
check("notifications", r.status_code == 200, f"{r.data['count']} notifications")

r = c.get("/api/v1/wallet/")
check("wallet summary", r.status_code == 200, r.data)

r = c.get("/api/v1/search/?q=paneer")
check("unified search", r.status_code == 200 and len(r.data["dishes"]) > 0,
      f"{len(r.data['dishes'])} dishes")


print("\n== Backend-served imagery ==")
r = c.get("/api/v1/home/?lat=25.61&lng=85.12")
banners = r.data.get("banners") or []
check("home banners carry backend image urls",
      len(banners) >= 1 and all((b.get("image") or "").startswith("http") for b in banners),
      f"{len(banners)} banners")
mind = r.data.get("whats_on_your_mind") or []
check("what's-on-your-mind dish rails", len(mind) >= 5 and bool(mind[0].get("image")),
      f"{len(mind)} collections")
menu_slug = c.get("/api/v1/restaurants/").data["results"][0]["slug"]
menu = c.get(f"/api/v1/restaurants/{menu_slug}/").data["menu"]
item_images = [i["image"] for cat in menu for i in cat["items"]]
check("every dish has a real photo from /media/",
      item_images and all((img or "").startswith("http") and "/media/menu/" in img for img in item_images),
      f"{len(item_images)} dishes")
cuisine_images = [x["image"] for x in c.get("/api/v1/cuisines/").data]
check("cuisine tiles use backend photos", all(x for x in cuisine_images),
      f"{len(cuisine_images)} cuisines")

print("\n== Gold & fees ==")
r = c.get("/api/v1/membership/plans/")
check("gold plans listed", r.status_code == 200 and len(r.data["plans"]) >= 2,
      f"{len(r.data['plans'])} plans")
gold_plan = next(p for p in r.data["plans"] if p["tier"] == "gold")
r = c.post("/api/v1/membership/subscribe/", {"plan_code": gold_plan["code"],
                                             "payment_method": "wallet"}, format="json")
check("gold subscription", r.status_code == 201 and r.data["membership"]["status"] == "active",
      r.data.get("detail"))
r = c.get("/api/v1/cart/")
totals = r.data["totals"]
check("gold applies free delivery above ₹99", totals["free_delivery_threshold"] == "99.00" and totals["is_gold"],
      f"threshold {totals['free_delivery_threshold']}, is_gold={totals['is_gold']}")
check("platform fee mirrors Zomato (₹14.90)", float(totals["platform_fee"]) == 14.9,
      totals["platform_fee"])

print("\n== Discovery rails ==")
r = c.get("/api/v1/discovery/budget/")
check("meals under ₹250", r.status_code == 200 and r.data["count"] > 0,
      f"{r.data['count']} dishes")
r = c.get("/api/v1/discovery/healthy/")
check("healthy mode + meal plans",
      r.status_code == 200 and len(r.data["items"]) > 0 and len(r.data["meal_plans"]) >= 2,
      f"{len(r.data['items'])} dishes, {len(r.data['meal_plans'])} plans")
r = c.get("/api/v1/discovery/for-you/")
check("personalised for-you rail", r.status_code == 200 and len(r.data["items"]) > 0,
      f"{r.data['slot']} → {r.data['headline']}")
r = c.get("/api/v1/discovery/mind/")
first_collection = r.data["collections"][0]
r2 = c.get(f"/api/v1/discovery/collections/{first_collection['slug']}/")
check("collection detail", r2.status_code == 200 and len(r2.data["items"]) > 0,
      f"{first_collection['title']}: {len(r2.data['items'])} dishes")

print("\n== Dine-out, gifts, referrals, support ==")
r = c.get("/api/v1/dining/venues/")
check("dine-out venues", r.status_code == 200 and len(r.data["venues"]) > 0,
      f"{len(r.data['venues'])} bookable restaurants")
venue = r.data["venues"][0]
r = c.get(f"/api/v1/dining/slots/?restaurant={venue['slug']}")
check("30-minute booking slots", r.status_code == 200 and len(r.data["slots"]) >= 20,
      f"{len(r.data['slots'])} slots")
import random
from datetime import date, timedelta

booking_day = (date.today() + timedelta(days=random.randint(3, 40))).isoformat()
booking_slot = random.choice(["18:30", "19:00", "19:30", "20:00", "20:30"])
r = c.post("/api/v1/dining/bookings/", {"restaurant": venue["id"], "booking_date": booking_day,
                                        "slot": booking_slot, "guests": 4, "occasion": "birthday"},
           format="json")
check("table booking confirmed", r.status_code == 201 and r.data["booking"]["confirmation_code"],
      r.data.get("detail"))
booking_id = r.data["booking"]["id"] if r.status_code == 201 else None
r = c.get("/api/v1/dining/bookings/")
check("my reservations", r.status_code == 200 and len(r.data["upcoming"]) >= 1,
      f"{len(r.data['upcoming'])} upcoming")

c.post("/api/v1/wallet/", {"amount": 1000}, format="json")
r = c.get("/api/v1/gift-cards/")
wallet_balance = float(r.data["wallet_balance"])
r = c.post("/api/v1/gift-cards/", {"amount": 250, "recipient_name": "Riya"}, format="json")
check("buy gift card", r.status_code == 201 and r.data["gift_card"]["code"].startswith("GIFT"),
      r.data.get("detail"))
gift_code = r.data["gift_card"]["code"] if r.status_code == 201 else ""

r = c.get("/api/v1/referral/me/")
check("referral code + earnings", r.status_code == 200 and len(r.data["code"]) >= 5,
      f"code {r.data['code']}, invited {r.data['invited_count']}")

r = c.get("/api/v1/support/tickets/")
check("support quick actions", r.status_code == 200 and len(r.data["quick_actions"]) >= 3,
      f"agent {r.data['agent']}")
r = c.post("/api/v1/support/tickets/", {"subject": "My order is late", "category": "delivery"},
           format="json")
ticket_ok = r.status_code == 201 and any(m["is_agent"] for m in r.data["ticket"]["messages"])
check("support chat auto-reply", ticket_ok, f"ticket #{r.data.get('ticket', {}).get('id')}")
ticket_id = r.data["ticket"]["id"] if r.status_code == 201 else None
if ticket_id:
    r = c.post(f"/api/v1/support/tickets/{ticket_id}/", {"body": "It has been 20 minutes"},
               format="json")
    check("support conversation", r.status_code == 200 and len(r.data["ticket"]["messages"]) >= 3,
          f"{len(r.data['ticket']['messages'])} messages")

print("\n== Meal plans ==")
r = c.get("/api/v1/meal-plans/")
check("healthy meal plans", r.status_code == 200 and len(r.data["plans"]) >= 3,
      f"{len(r.data['plans'])} plans")
plan_id = r.data["plans"][0]["id"]
r = c.post(f"/api/v1/meal-plans/{plan_id}/subscribe/",
           {"preference": "veg", "payment_method": "upi"}, format="json")
check("meal plan subscription", r.status_code == 201, r.data.get("detail"))

print("\n== Eco preferences ==")
r = c.patch("/api/v1/cart/preferences/", {"no_cutlery": True, "contactless": True}, format="json")
check("no-cutlery + contactless", r.status_code == 200 and r.data["no_cutlery"] and r.data["contactless"],
      "plastic-free toggle persisted")

# Leave this disposable smoke account funded for subsequent local UI checks.
r = c.post("/api/v1/wallet/", {"amount": 3000}, format="json")
check("wallet top-up", r.status_code == 200, r.data.get("balance"))

r = c.get("/api/schema/")
check("OpenAPI schema", r.status_code == 200)

print(f"\n{'='*60}\nRESULT: {len(ok)} passed, {len(fail)} failed")
if fail:
    print("FAILED:", fail)
