"""Proves the 15s poll + slide-in push banner by changing an order stage live."""
import time
import requests
from playwright.sync_api import sync_playwright

BASE = "http://127.0.0.1:8000/"
API = BASE + "api/v1/"
SHOTS = "docs/screens/"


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
    ctx = browser.new_context(viewport={"width": 420, "height": 900})
    page = ctx.new_page()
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
    page.keyboard.type("9999999999", delay=50)
    time.sleep(0.5)
    click(page, "Send OTP")
    time.sleep(2.5)
    page.keyboard.type("demo1234", delay=50)
    time.sleep(0.8)
    click(page, "Log in")
    time.sleep(6)
    sem(page)
    print("home:", txt(page)[:60].replace("\n", " | "))

    # partner moves the order to the next stage while the customer app is open
    partner = requests.post(API + "auth/login/",
                            json={"phone": "8800000000", "password": "demo1234"}, timeout=20).json()
    ph = {"Authorization": "Bearer " + partner["tokens"]["access"]}
    cust = requests.post(API + "auth/login/",
                         json={"phone": "9999999999", "password": "demo1234"}, timeout=20).json()
    # only the logged-in customer's own live order will push a banner to them
    mine = requests.get(API + "orders/", headers={"Authorization": "Bearer " + cust["tokens"]["access"]},
                        timeout=20).json()
    rows = mine["results"] if isinstance(mine, dict) else mine
    live = [o for o in rows if o["status"] in ("placed", "accepted", "preparing")]
    if not live:
        item = requests.get(API + "restaurants/spicy-bites/", headers=ph, timeout=20).json()
        menu_item = item["menu"][0]["items"][0]["id"]
        requests.post(API + "cart/items/", headers={"Authorization": "Bearer " + cust["tokens"]["access"]},
                      json={"menu_item": menu_item, "quantity": 1}, timeout=20)
        addr = requests.get(API + "addresses/", headers={"Authorization": "Bearer " + cust["tokens"]["access"]},
                            timeout=20).json()
        addr = addr["results"] if isinstance(addr, dict) else addr
        new = requests.post(API + "orders/", headers={"Authorization": "Bearer " + cust["tokens"]["access"]},
                           json={"payment_method": "cod", "address": addr[0]["id"]}, timeout=20).json()
        live = [new["order"]]
    print("live orders:", [(o["id"], o["status"]) for o in live][:4])
    target = live[0]
    step = {"placed": "accept", "accepted": "preparing", "preparing": "ready"}.get(target["status"], "accept")
    print("pushing", step, "on order", target["id"],
          requests.post(f'{API}orders/{target["id"]}/{step}/', headers=ph, timeout=20).status_code)

    # poll interval is 15s — wait for the banner
    found = False
    for i in range(26):
        time.sleep(1)
        text = txt(page)
        if "accept kar liya" in text or "ban raha" in text or "ready hai" in text:
            print("  banner appeared at ~%ss" % (i + 1))
            found = True
            break
    print("banner text visible:", found)
    page.screenshot(path=SHOTS + "49_push_banner.png")
    # confirm the backend actually wrote the notification for this customer
    cust = requests.post(API + "auth/login/",
                         json={"phone": "9999999999", "password": "demo1234"}, timeout=20).json()
    notifs = requests.get(API + "notifications/", headers={"Authorization": "Bearer " + cust["tokens"]["access"]},
                          timeout=20).json()
    rows = notifs["results"] if isinstance(notifs, dict) else notifs
    print("newest notification:", rows[0]["title"], "|", rows[0]["body"][:60])
    browser.close()
