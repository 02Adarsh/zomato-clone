"""v15: city sheet (no overflow), swipeable banner, cart renders, English UI."""
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

BASE = "http://127.0.0.1:8000/"
SHOTS = str(Path(__file__).resolve().parent.parent / "docs" / "screens")
Path(SHOTS).mkdir(parents=True, exist_ok=True)


def sem(p):
    p.evaluate("""() => { const el = document.querySelector('flt-semantics-placeholder'); if (el) el.click(); }""")
    time.sleep(1.5)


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


with sync_playwright() as pw:
    browser = pw.chromium.launch()
    ctx = browser.new_context(viewport={"width": 412, "height": 915}, device_scale_factor=2.4)
    page = ctx.new_page()
    page.on("pageerror", lambda e: print("  [pageerror]", str(e)[:160]))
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

    print("== home: english + veg mode + banners ==")
    text = txt(page)
    print("  english header:", "Delivery in" in text)
    print("  veg mode present:", "VEG" in text.upper())
    print("  carousel dots:", "CODE:" in text or "50% OFF" in text)
    page.screenshot(path=f"{SHOTS}/50_home_v15.png")

    print("== banner swipe ==")
    before = page.screenshot(path="/tmp/swipe_before.png")
    try:
        page.mouse.move(300, 420)
        page.mouse.down()
        page.mouse.move(60, 420, steps=12)
        page.mouse.up()
    except Exception as exc:
        print("  swipe err", exc)
    time.sleep(2)
    page.screenshot(path="/tmp/swipe_after.png")
    import hashlib
    h1 = hashlib.md5(before).hexdigest()
    h2 = hashlib.md5(Path("/tmp/swipe_after.png").read_bytes()).hexdigest()
    print("  banner changed after swipe:", h1 != h2)

    print("== city sheet (overflow check) ==")
    click(page, "Delivery in")
    time.sleep(1)
    click(page, "Patna") or click(page, "Kolkata")
    time.sleep(2.5)
    sem(page)
    text = txt(page)
    print("  sheet opened:", "Select a delivery city" in text or "Use current location" in text)
    print("  NO overflow stripe:", "OVERFLOWED" not in text.upper())
    page.screenshot(path=f"{SHOTS}/51_city_sheet_v15.png")
    click(page, "Patna")
    time.sleep(3)

    print("== cart ==")
    page.goto(BASE + "restaurant/spicy-bites", wait_until="load")
    time.sleep(8)
    sem(page)
    click(page, "ADD") or click(page, "Add")
    time.sleep(3)
    sem(page)
    click(page, "View cart") or click(page, "View Cart")
    time.sleep(4)
    sem(page)
    text = txt(page)
    print("  cart items visible:", "Bill details" in text and "To pay" in text)
    print("  cart english:", "Your cart" in text)
    page.screenshot(path=f"{SHOTS}/52_cart_v15.png")
    browser.close()
