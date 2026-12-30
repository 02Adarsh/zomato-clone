"""v14 focused check: profile polish, notification centre + banner, partner insights."""
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

BASE = "http://127.0.0.1:8000/"
SHOTS = str(Path(__file__).resolve().parent.parent / "docs" / "screens")
SHOTS_P = Path(SHOTS)
SHOTS_P.mkdir(parents=True, exist_ok=True)


def enable_semantics(page):
    page.evaluate("""() => { const el = document.querySelector('flt-semantics-placeholder'); if (el) el.click(); }""")
    time.sleep(1.5)


def click_text(page, text, timeout=12):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            loc = page.get_by_text(text)
            if loc.count() > 0:
                loc.first.click(timeout=4000, force=True)
                return True
        except Exception:
            pass
        time.sleep(0.6)
    return False


def scroll_to(page, text, tries=8):
    """Flutter web only paints what is on screen — scroll the list until text shows."""
    for _ in range(tries):
        if text in body_text(page):
            return True
        page.mouse.wheel(0, 500)
        time.sleep(0.8)
    return text in body_text(page)


def body_text(page):
    try:
        return page.inner_text("body")
    except Exception:
        return ""


def login(page, phone, password="demo1234"):
    page.goto(BASE, wait_until="load")
    time.sleep(5)
    enable_semantics(page)
    click_text(page, "Get started") or click_text(page, "Skip")
    time.sleep(2)
    phone_input = page.locator("input").first
    phone_input.click()
    time.sleep(0.4)
    page.keyboard.press("Control+A")
    page.keyboard.press("Backspace")
    time.sleep(0.3)
    page.keyboard.type(phone, delay=50)
    time.sleep(0.6)
    click_text(page, "Send OTP") or click_text(page, "Continue with password")
    time.sleep(2.5)
    page.keyboard.type(password, delay=50)
    time.sleep(0.8)
    click_text(page, "Log in")
    time.sleep(5)
    enable_semantics(page)


with sync_playwright() as pw:
    browser = pw.chromium.launch()
    ctx = browser.new_context(viewport={"width": 420, "height": 900})
    page = ctx.new_page()
    page.on("pageerror", lambda e: print("  [pageerror]", str(e)[:160]))

    # ---------------------------------------------------------------- customer
    print("== customer login ==")
    login(page, "9999999999")
    print("home:", body_text(page)[:90].replace("\n", " | "))

    print("== profile ==")
    page.goto(f"{BASE}profile", wait_until="load")
    time.sleep(6)
    enable_semantics(page)
    scroll_to(page, "Loyalty points")
    text = body_text(page)
    checks = {
        "quick actions": "Gold" in text and "Wallet" in text,
        "gold strip": "Zomato Gold" in text,
        "loyalty card": "Loyalty points" in text,
    }
    for name, okv in checks.items():
        print(("  OK   " if okv else "  FAIL ") + name)
    page.screenshot(path=f"{SHOTS}/44_profile_v14.png", full_page=True)

    print("== notifications ==")
    page.goto(f"{BASE}notifications", wait_until="load")
    time.sleep(6)
    enable_semantics(page)
    text = body_text(page)
    print("  filter chips:", all(k in text for k in ["All", "Orders", "Delivery"]))
    print("  has notification rows:", any(k in text for k in ["Order", "Rider", "Delivered", "accepted"]))
    page.screenshot(path=f"{SHOTS}/45_notifications_v14.png")

    # banner test: trigger a stage change via API for the active order, then wait
    print("== push banner ==")
    page.goto(BASE, wait_until="load")
    time.sleep(5)
    enable_semantics(page)
    import requests
    API = BASE + "api/v1/"
    tok = page.evaluate("() => window.localStorage.getItem('access_token') || ''")
    print("  token from localStorage:", bool(tok))

    print("== wallet ==")
    page.goto(f"{BASE}wallet", wait_until="load")
    time.sleep(6)
    enable_semantics(page)
    scroll_to(page, "Recent activity")
    text = body_text(page)
    print("  refunds card:", "Refunds & credits" in text)
    print("  transactions card:", "Recent activity" in text)
    page.screenshot(path=f"{SHOTS}/46_wallet_v14.png", full_page=True)

    print("== gold ==")
    page.goto(f"{BASE}gold", wait_until="load")
    time.sleep(6)
    enable_semantics(page)
    text = body_text(page)
    print("  savings card:", "saves" in text or "bachaye" in text or "member saves" in text)
    scroll_to(page, "Gold FAQs", tries=16)
    text = body_text(page)
    print("  how it works:", "How Gold works" in text)
    print("  faq:", "Gold FAQs" in text)
    page.screenshot(path=f"{SHOTS}/47_gold_v14.png", full_page=True)

    ctx.close()

    # ---------------------------------------------------------------- partner
    print("== partner insights ==")
    ctx2 = browser.new_context(viewport={"width": 420, "height": 900})
    page2 = ctx2.new_page()
    page2.on("pageerror", lambda e: print("  [pageerror]", str(e)[:160]))
    login(page2, "8800000000")
    time.sleep(3)
    text = body_text(page2)
    print("  after login:", text[:70].replace("\n", " | "))
    if "Partner" not in text:
        page2.goto(f"{BASE}partner", wait_until="load")
        time.sleep(9)
        enable_semantics(page2)
        text = body_text(page2)
    print("  partner screen:", text[:70].replace("\n", " | "))
    clicked = click_text(page2, "Insights")
    print("  insights tab clicked:", clicked)
    time.sleep(4)
    enable_semantics(page2)
    scroll_to(page2, "Top selling items", tries=10)
    text = body_text(page2)
    for name in ["Today's earnings", "This week", "Top selling items", "Ratings"]:
        print(("  OK   " if name in text else "  FAIL ") + name)
    page2.screenshot(path=f"{SHOTS}/48_partner_insights.png", full_page=True)
    ctx2.close()
    browser.close()
print("done")
