"""Email-only Flutter web browser regression (local development only).

Run Django with DEBUG=True, EMAIL_ONLY_AUTH=1 and OTP_DEBUG_RETURN=True on a
disposable database, then run this script. It checks the real release bundle at
/app/ and never uses a phone number, password, Google button or seeded login.
"""
import os
import time
from pathlib import Path

import requests
from playwright.sync_api import sync_playwright

BASE = os.environ.get("APP_BASE_URL", "http://127.0.0.1:8000").rstrip("/")
API = BASE + "/api/v1/"
SHOTS = Path(__file__).resolve().parent.parent / "docs" / "screens"
SHOTS.mkdir(parents=True, exist_ok=True)
EMAIL = os.environ.get("TEST_EMAIL", f"web+{int(time.time())}@example.com")


def enable_semantics(page):
    page.evaluate("() => { const e = document.querySelector('flt-semantics-placeholder'); if (e) e.click(); }")
    time.sleep(1)


def click_text(page, text, timeout=12):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            locator = page.get_by_text(text, exact=False)
            if locator.count():
                locator.first.click(timeout=3000, force=True)
                time.sleep(1)
                return True
        except Exception:
            pass
        time.sleep(0.4)
    return False


response = requests.post(API + "auth/email-otp/request/", json={"email": EMAIL}, timeout=20)
response.raise_for_status()
otp = response.json().get("debug_otp")
if not otp:
    raise SystemExit("Set OTP_DEBUG_RETURN=True in local DEBUG mode; production must not expose debug_otp.")

errors = []
with sync_playwright() as p:
    browser = p.chromium.launch()
    context = browser.new_context(viewport={"width": 390, "height": 844}, is_mobile=True, has_touch=True)
    page = context.new_page()
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.goto(BASE + "/app/login", wait_until="load")
    time.sleep(9)
    enable_semantics(page)
    text = page.inner_text("body")
    assert "Continue with email" in text, text[:300]
    assert "Continue with Google" not in text
    assert "Send OTP" not in text
    page.screenshot(path=str(SHOTS / "v23_email_login.png"))
    print("PASS email-only login screen; no Google or phone OTP option")

    inputs = page.locator("input")
    assert inputs.count() >= 1
    inputs.first.click()
    page.keyboard.type(EMAIL, delay=20)
    assert click_text(page, "Send code"), "Send code button was not clickable"
    time.sleep(4)
    enable_semantics(page)
    text = page.inner_text("body")
    assert "Enter the 6-digit code" in text, text[:300]
    page.screenshot(path=str(SHOTS / "v23_email_code.png"))
    print("PASS email request advances to verification code")

    inputs = page.locator("input")
    inputs.first.click()
    page.keyboard.type(otp, delay=30)
    assert click_text(page, "Verify & login"), "Verify & login button was not clickable"
    time.sleep(9)
    enable_semantics(page)
    page.screenshot(path=str(SHOTS / "v23_email_home.png"))
    assert not errors, errors
    print("PASS email code verification and release app navigation")
    browser.close()

print("EMAIL_ONLY_WEB_REGRESSION_OK")
