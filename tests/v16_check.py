"""v16: Zomato same-to-same screens — profile, cart, checkout, payments, orders, filters, location, restaurant."""
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

BASE = "http://127.0.0.1:8000/"
SHOTS = str(Path(__file__).resolve().parent.parent / "docs" / "screens")
Path(SHOTS).mkdir(parents=True, exist_ok=True)


def sem(p):
    p.evaluate("""() => { const el = document.querySelector('flt-semantics-placeholder'); if (el) el.click(); }""")
    time.sleep(1.4)


def click(p, t, timeout=10):
    end = time.time() + timeout
    while time.time() < end:
        try:
            loc = p.get_by_text(t)
            if loc.count() > 0:
                loc.first.click(timeout=4000, force=True)
                return True
        except Exception:
            pass
        time.sleep(0.6)
    return False


def txt(p):
    try:
        return p.inner_text("body")
    except Exception:
        return ""


def shot(p, name, full=False):
    p.screenshot(path=f"{SHOTS}/{name}.png", full_page=full)
    print("  shot:", name)


with sync_playwright() as pw:
    browser = pw.chromium.launch()
    ctx = browser.new_context(viewport={"width": 412, "height": 915}, device_scale_factor=2.2)
    page = ctx.new_page()
    page.on("pageerror", lambda e: print("  [pageerror]", str(e)[:150]))
    page.goto(BASE, wait_until="load")
    time.sleep(6)
    sem(page)
    click(page, "Get started") or click(page, "Skip")
    time.sleep(2)
    inp = page.locator("input").first
    inp.click()
    time.sleep(0.3)
    page.keyboard.press("Control+A")
    page.keyboard.press("Backspace")
    page.keyboard.type("9999999999", delay=45)
    click(page, "Send OTP")
    time.sleep(2.5)
    page.keyboard.type("demo1234", delay=45)
    time.sleep(0.8)
    click(page, "Log in")
    time.sleep(7)
    sem(page)

    print("== profile (Zomato layout) ==")
    page.goto(BASE + "profile", wait_until="load")
    time.sleep(6)
    sem(page)
    t = txt(page)
    for k in ["Edit profile", "Join Zomato Gold", "Zomato Money", "Zomato Rewards",
              "Your preferences", "Veg Mode", "Host Mode", "Appearance", "Payment methods"]:
        print(("  OK   " if k in t else "  FAIL ") + k)
    shot(page, "53_profile_zomato")

    print("== location sheet ==")
    page.goto(BASE + "home", wait_until="load")
    time.sleep(6)
    sem(page)
    click(page, "Delivery in")
    time.sleep(1)
    click(page, "Kolkata") or click(page, "Patna")
    time.sleep(3)
    sem(page)
    t = txt(page)
    for k in ["Select a location", "Use current location", "Add Address",
              "During rains", "SAVED ADDRESSES"]:
        print(("  OK   " if k in t else "  FAIL ") + k)
    print("  no overflow:", "OVERFLOWED" not in t.upper())
    shot(page, "54_location_sheet")
    click(page, "Patna")
    time.sleep(3)

    print("== restaurant page ==")
    page.goto(BASE + "restaurant/spicy-bites", wait_until="load")
    time.sleep(8)
    sem(page)
    t = txt(page)
    for k in ["HOST", "No packaging charges", "Filters", "Veg", "Recommended for you"]:
        print(("  OK   " if k in t else "  FAIL ") + k)
    shot(page, "55_restaurant_zomato")

    print("== cart + checkout + payments ==")
    click(page, "ADD") or click(page, "Add")
    time.sleep(3)
    sem(page)
    click(page, "View cart") or click(page, "View cart")
    time.sleep(4)
    sem(page)
    t = txt(page)
    for k in ["Special offer from", "Complete your meal with", "PAY USING",
              "Place Order", "Zomato Money Balance"]:
        print(("  OK   " if k in t else "  FAIL ") + k)
    shot(page, "56_cart_zomato", full=True)

    page.goto(BASE + "checkout", wait_until="load")
    time.sleep(6)
    sem(page)
    t = txt(page)
    for k in ["Delivery in 25", "Add instructions for delivery partner", "Total Bill",
              "CANCELLATION POLICY", "Add Gold", "Place Order"]:
        print(("  OK   " if k in t else "  FAIL ") + k)
    shot(page, "57_checkout_zomato", full=True)

    page.goto(BASE + "payment-methods?total=%E2%82%B9326", wait_until="load")
    time.sleep(5)
    sem(page)
    t = txt(page)
    for k in ["Bill total", "BHIM UPI", "WALLETS", "PAY LATER", "PAY ON DELIVERY"]:
        print(("  OK   " if k in t else "  FAIL ") + k)
    shot(page, "58_payment_methods", full=True)

    print("== orders history ==")
    page.goto(BASE + "orders", wait_until="load")
    time.sleep(6)
    sem(page)
    t = txt(page)
    for k in ["View menu", "Order placed on", "Reorder"]:
        print(("  OK   " if k in t else "  FAIL ") + k)
    shot(page, "59_orders_history")

    print("== filters sheet ==")
    page.goto(BASE + "explore", wait_until="load")
    time.sleep(6)
    sem(page)
    click(page, "Filters")
    time.sleep(2)
    sem(page)
    t = txt(page)
    for k in ["Filters and sorting", "Sort By", "Time", "Dish Price", "Trust Markers",
              "Show results"]:
        print(("  OK   " if k in t else "  FAIL ") + k)
    shot(page, "60_filters_sheet")
    browser.close()
