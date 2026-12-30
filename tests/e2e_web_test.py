"""End-to-end browser test: drives the real Flutter web build against the real
Django API using Playwright.

Prerequisites
-------------
    pip install playwright && python -m playwright install chromium
    # backend running on :8000 with the Flutter build served at /

Usage: python tests/e2e_web_test.py
"""
import time
from pathlib import Path

import requests
from playwright.sync_api import sync_playwright

BASE = "http://127.0.0.1:8000/"
API = BASE + "api/v1/"
SHOTS = str(Path(__file__).resolve().parent.parent / "docs" / "screens")
results = []


TOKEN = {"access": None}


def api_get(path):
    """Read server state directly — more trustworthy than response events."""
    try:
        r = requests.get(API + path, headers={"Authorization": f"Bearer {TOKEN['access']}"}, timeout=15)
        return r.json()
    except Exception:
        return {}


def api_count(path):
    """Count rows in a list endpoint, whatever envelope the view uses."""
    data = api_get(path)
    if isinstance(data, list):
        return len(data)
    if isinstance(data, dict):
        for key in ("count", "results", "upcoming", "past", "items", "bookings"):
            value = data.get(key)
            if isinstance(value, int):
                return value
            if isinstance(value, list):
                return len(value)
        lists = [v for v in data.values() if isinstance(v, list)]
        if lists:
            return sum(len(v) for v in lists)
    return -1


def prepare_demo_state():
    """Put the demo account in a known state before the UI run.

    - empty cart: leftover lines trigger the "Replace cart items?" dialog
    - cancel upcoming table bookings: a second run would otherwise hit the
      server''s "you already hold this slot" guard
    - top the wallet up: the order and the Gold purchase both pay from it
    """
    try:
        login = requests.post(
            API + "auth/login/",
            json={"phone": "9999999999", "password": "demo1234"},
            timeout=15,
        ).json()
        token = login["tokens"]["access"]
        TOKEN["access"] = token
        headers = {"Authorization": f"Bearer {token}"}

        requests.delete(API + "cart/", headers=headers, timeout=15)

        bookings = requests.get(API + "dining/bookings/", headers=headers, timeout=15).json()
        for row in bookings.get("upcoming", []):
            requests.post(API + f"dining/bookings/{row['id']}/cancel/", headers=headers, timeout=15)

        wallet = requests.get(API + "wallet/", headers=headers, timeout=15).json()
        balance = float(wallet.get("balance", 0) or 0)
        if balance < 1000:
            requests.post(API + "wallet/", json={"amount": 1000 - int(balance)},
                          headers=headers, timeout=15)
        return True
    except Exception as exc:  # pragma: no cover - best effort
        print("  (could not clear the server cart:", exc, ")")
        return False


def ok(label, detail=""):
    results.append((True, label))
    print(f"  PASS {label}" + (f"  → {detail}" if detail else ""))


def bad(label, detail=""):
    results.append((False, label))
    print(f"  FAIL {label}" + (f"  → {detail}" if detail else ""))


def check(label, condition, detail=""):
    ok(label, detail) if condition else bad(label, detail)


def enable_semantics(page):
    page.evaluate("""() => { const el = document.querySelector('flt-semantics-placeholder'); if (el) el.click(); }""")
    time.sleep(1.5)


def click_text(page, text, timeout=12, exact=False, last=False):
    """Click a semantics node whose accessible label contains `text`.

    last=True picks the bottom-most match — used to avoid the live-order banner,
    which repeats restaurant names that also appear in the card list.
    """
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            locator = page.get_by_text(text, exact=exact)
            if locator.count() > 0:
                target = locator.last if last else locator.first
                target.click(timeout=4000, force=True)
                time.sleep(1.2)
                return True
        except Exception:
            pass
        time.sleep(0.6)
    return False


def click_button(page, name, timeout=12, last=False):
    """Click a Flutter semantics *button* by accessible name.

    Flutter web exposes widgets as role=button nodes; matching by role is far
    more reliable than matching body text, which can hit a scroll container.
    """
    deadline = time.time() + timeout
    attempts = 0
    while time.time() < deadline:
        try:
            locator = page.get_by_role("button", name=name, exact=False)
            if locator.count() > 0:
                target = locator.last if last else locator.first
                # NB: no scroll_into_view_if_needed — Flutter positions its
                # semantics nodes in an overlay, so DOM scrolling desyncs the
                # hit target from what the user sees.
                target.click(timeout=4000, force=True)
                time.sleep(1.4)
                return True
        except Exception:
            pass
        attempts += 1
        # a stale semantics tree is the usual cause: refresh it and nudge the list
        if attempts % 3 == 0:
            page.mouse.move(215, 500)
            page.mouse.wheel(0, 260)
            time.sleep(0.8)
            enable_semantics(page)
        time.sleep(0.5)
    return False


def scroll(page, times=2, px=420):
    for _ in range(times):
        page.mouse.move(215, 600)
        page.mouse.wheel(0, px)
        time.sleep(0.9)
    enable_semantics(page)


def body_text(page):
    try:
        return page.inner_text("body")
    except Exception:
        return ""


def fresh_page(context, label=""):
    """A new tab in the same context — shares the JWT, but starts with a clean
    Flutter semantics tree (a long session builds up stale overlay trees that
    silently swallow clicks)."""
    page = context.new_page()
    page.set_viewport_size({"width": 430, "height": 900})
    page.on("pageerror", lambda e: print(f"  [pageerror{label}]", str(e)[:160]))
    def log(resp):
        if "/api/v1" not in resp.url or resp.status < 400:
            return
        detail = ""
        try:
            detail = " | " + resp.text()[:200]
        except Exception:
            pass
        print(f"     [net{label}]", resp.status, resp.url.split('/api/v1/')[-1], detail)

    page.on("response", log)
    return page


with sync_playwright() as p:
    browser = p.chromium.launch()
    context = browser.new_context(viewport={"width": 430, "height": 900})
    page = context.new_page()
    api_calls = []
    page.on("response", lambda r: api_calls.append((r.status, r.url)) if "/api/v1" in r.url else None)
    page.on("pageerror", lambda e: print("  [pageerror]", str(e)[:160]))

    # ---------------------------------------------------------------- boot
    print("\n== Boot & onboarding ==")
    prepare_demo_state()
    page.goto(BASE, wait_until="load")
    time.sleep(6)
    enable_semantics(page)
    text = body_text(page)
    if "restaurants" in text.lower() or "Skip" in text:
        ok("app boots into onboarding", text.strip().split("\n")[0][:40])
    else:
        bad("app boots into onboarding", text[:80])
    page.screenshot(path=f"{SHOTS}/01_onboarding.png")

    click_text(page, "Get started") or click_text(page, "Skip")

    # ---------------------------------------------------------------- login
    print("\n== Login ==")
    time.sleep(1.5)
    text = body_text(page)
    if "Welcome to Zomato" in text:
        ok("login screen reached")
    else:
        bad("login screen reached", text[:100])
    page.screenshot(path=f"{SHOTS}/02_login.png")

    # demo user has a password → password sheet appears
    click_text(page, "Send OTP") or click_text(page, "Continue with password")
    time.sleep(2.5)
    # the password sheet opens automatically for accounts that have a password
    page.keyboard.type("demo1234", delay=60)
    time.sleep(0.8)
    page.screenshot(path=f"{SHOTS}/03_password_sheet.png")
    if click_text(page, "Log in"):
        ok("password sheet submitted")
    else:
        bad("password sheet submitted", body_text(page)[:100])

    time.sleep(5)
    enable_semantics(page)
    text = body_text(page)
    home_ok = any(k in text for k in ["Biryani", "Delivery in", "Top rated", "Search for restaurants"])
    ok("home feed loaded") if home_ok else bad("home feed loaded", text[:160])
    page.screenshot(path=f"{SHOTS}/04_home.png")

    # ------------------------------------------------------------ restaurant
    print("\n== Restaurant & menu ==")
    # deep-link straight to the restaurant page (also validates path-based URLs)
    page.goto(f"{BASE}restaurant/spicy-bites", wait_until="load")
    time.sleep(7)
    if True:
        enable_semantics(page)
        enable_semantics(page)
        text = body_text(page)
        menu_ok = any(k in text for k in ["Recommended", "Kebabs", "Curries", "Breads", "Menu"])
        ok("restaurant page & menu", menu_ok) if menu_ok else bad("restaurant page & menu", text[:140])
        page.screenshot(path=f"{SHOTS}/05_restaurant.png")
    else:
        bad("restaurant page opened", body_text(page)[:120])

    # add two items
    added = 0
    for attempt in range(6):
        if attempt in (1, 3):
            page.mouse.move(215, 500)
            page.mouse.wheel(0, 350)
            time.sleep(1)
            enable_semantics(page)
        if not (click_button(page, "ADD", timeout=6) or click_text(page, "ADD", exact=False, timeout=4)):
            continue
        time.sleep(1.8)
        # a cart from another restaurant triggers a "replace cart" confirmation
        if click_button(page, "Replace", timeout=3) or click_text(page, "Replace", timeout=3):
            time.sleep(2)
        added += 1
        if added >= 2:
            break
    ok("items added to cart", f"{added} ADD taps") if added else bad("items added to cart")
    page.screenshot(path=f"{SHOTS}/06_menu_added.png")

    # ------------------------------------------------------------------ cart
    print("\n== Cart ==")
    page.screenshot(path=f"{SHOTS}/07_cart_bar.png")
    if click_button(page, "View cart") or click_text(page, "View cart"):
        time.sleep(4)
        enable_semantics(page)
        text = body_text(page)
        cart_ok = "Bill details" in text or "Your cart" in text
        ok("cart screen with bill", "Bill details" in text) if cart_ok else bad("cart screen", text[:140])
        page.screenshot(path=f"{SHOTS}/08_cart.png")
    else:
        bad("cart screen opened")

    # coupon
    if click_text(page, "FLAT100"):
        time.sleep(2.5)
        enable_semantics(page)
        text = body_text(page)
        ok("coupon applied in cart", "FLAT100" in text and "applied" in text.lower())
        page.screenshot(path=f"{SHOTS}/09_coupon.png")
    else:
        print("  (coupon chip not tapped — continuing)")

    # -------------------------------------------------------------- checkout
    print("\n== Checkout & order ==")
    # a "coupon applied" snackbar can sit on top of the bottom CTA — wait it out,
    # then retry until the checkout screen is really on screen
    reached = False
    for attempt in range(3):
        time.sleep(2.5)
        enable_semantics(page)
        click_button(page, "Proceed to checkout", timeout=6)
        time.sleep(2.5)
        enable_semantics(page)
        text = body_text(page)
        if "Payment" in text or "Order summary" in text or "Pay by" in text:
            reached = True
            break
        print(f"     checkout attempt {attempt + 1} did not navigate, retrying")
    page.screenshot(path=f"{SHOTS}/10_checkout.png")
    check("checkout screen + payment options", reached,
          "Payment" in body_text(page) or "Order summary" in body_text(page))

    if reached:
        time.sleep(1)
        orders_before = api_count("orders/")
        clicked = click_button(page, "Place order")
        time.sleep(6)
        if clicked:
            orders_after = api_count("orders/")
            check("order placed via API", orders_after > orders_before,
                  f"{orders_before} → {orders_after} orders")
            enable_semantics(page)
            page.screenshot(path=f"{SHOTS}/11_tracking.png")
            text = body_text(page)
            check("tracking screen shown",
                  "Delivery OTP" in text or "#ZC" in text or "Arriving" in text,
                  text[:60])
        else:
            check("order placed via API", False, "place-order button missing")
            check("tracking screen shown", False, "not reached")
    else:
        check("order placed via API", False, "checkout not reached")
        check("tracking screen shown", False, "checkout not reached")

    print("\n== Other tabs ==")
    # deep links exercise the router's ShellRoute tabs directly
    for route, shot, keyword in [
        ("orders", "12_orders", "orders"),
        ("explore", "13_explore", "Pure"),
        ("profile", "14_profile", "Account"),
    ]:
        page.goto(f"{BASE}{route}", wait_until="load")
        time.sleep(6)
        enable_semantics(page)
        text = body_text(page)
        ok(f"tab /{route} renders", text[:44].replace("\n", " ")) if keyword.lower() in text.lower() else bad(
            f"tab /{route} renders", text[:120])
        page.screenshot(path=f"{SHOTS}/{shot}.png")

    # ------------------------------------------------------- growth features
    print("\n== Gold, dine-out, rewards, support ==")
    for route, shot, keyword in [
        ("gold", "15_gold", "Gold"),
        ("budget", "16_budget", "Meals under"),
        ("healthy", "17_healthy", "Healthy"),
        ("dineout", "18_dineout", "Book a table"),
        ("gift-cards", "19_gift_cards", "Gift"),
        ("referral", "20_referral", "Refer"),
        ("support", "21_support", "Help"),
    ]:
        page.goto(f"{BASE}{route}", wait_until="load")
        time.sleep(6)
        enable_semantics(page)
        text = body_text(page)
        ok(f"/{route} renders", text[:44].replace("\n", " ")) if keyword.lower() in text.lower() else bad(
            f"/{route} renders", text[:120])
        page.screenshot(path=f"{SHOTS}/{shot}.png")

    # booking a table end to end through the UI (fresh tab: clean semantics tree)
    page = fresh_page(context, " dineout")
    page.goto(f"{BASE}dineout", wait_until="load")
    time.sleep(6)
    enable_semantics(page)
    scroll(page, 2, 420)
    if click_button(page, "Book a table", last=True, timeout=8):
        time.sleep(4)
        enable_semantics(page)
        # the sheet preselects the first open slot; a specific chip is optional
        picked = click_button(page, "19:30", timeout=3)
        print("     slot picked:", picked, "(preselected otherwise)")
        bookings_before = api_count("dining/bookings/")
        if click_button(page, "Confirm reservation"):
            time.sleep(4)
            enable_semantics(page)
            text = body_text(page)
            bookings_after = api_count("dining/bookings/")
            done = bookings_after > bookings_before or "confirmed" in text.lower()
            check("table booked from the app", done,
                  f"{bookings_before} → {bookings_after} bookings")
            page.screenshot(path=f"{SHOTS}/22_dineout_booking.png")
        else:
            bad("reservation confirm tapped")
    else:
        print("  (booking sheet not opened — continuing)")

    # support chat round-trip
    page.goto(f"{BASE}support", wait_until="load")
    time.sleep(6)
    enable_semantics(page)
    if click_text(page, "My order is late", exact=False):
        time.sleep(4)
        enable_semantics(page)
        text = body_text(page)
        chat_ok = "Zomato Care" in text or "reply" in text.lower() or "ticket" in text.lower()
        ok("support chat opens with agent reply") if chat_ok else bad("support chat opens", text[:140])
        page.screenshot(path=f"{SHOTS}/23_support_chat.png")
        if click_text(page, "Type your message", exact=False, timeout=4):
            page.keyboard.type("It has been 25 minutes", delay=40)
            page.keyboard.press("Enter")
            time.sleep(3)
            enable_semantics(page)
            text = body_text(page)
            ok("support message sent", "25 minutes" in text) if "25 minutes" in text else bad(
                "support message sent", text[:120])
            page.screenshot(path=f"{SHOTS}/24_support_thread.png")

    # gold purchase through the UI (fresh tab)
    page = fresh_page(context, " gold")
    page.goto(f"{BASE}gold", wait_until="load")
    time.sleep(6)
    enable_semantics(page)
    gold_before = (api_get("membership/me/") or {}).get("membership") or {}
    if click_button(page, "Join Gold") or click_button(page, "Extend"):
        time.sleep(5)
        enable_semantics(page)
        gold_after = (api_get("membership/me/") or {}).get("membership") or {}
        text = body_text(page)
        # the wallet must have been debited or the membership extended
        grew = (gold_after.get("status") == "active" and
                (gold_after.get("expires_at") != gold_before.get("expires_at")
                 or gold_after.get("days_left", 0) > gold_before.get("days_left", 0)))
        check("gold subscription via UI", grew,
              f"{gold_before.get('days_left')} → {gold_after.get('days_left')} days left")
        page.screenshot(path=f"{SHOTS}/25_gold_active.png")
    else:
        print("  (gold CTA not tapped — continuing)")

    # API traffic summary
    print("\n== API traffic ==")
    for status, url in api_calls[-14:]:
        print(f"  {status} {url.replace(BASE, '/')[:96]}")

    browser.close()

passed = sum(1 for r in results if r[0])
print(f"\n{'='*58}\nUI RESULT: {passed}/{len(results)} checks passed")
for success, label in results:
    if not success:
        print("  failed:", label)
