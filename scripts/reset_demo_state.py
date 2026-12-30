"""Tidy test artefacts so the demo dataset looks hand-crafted again.

The smoke/E2E suites are designed to be repeatable, which means they create
memberships, bookings, gift cards and tickets on every run. This script keeps
the newest of each and clears the rest, then restores the demo wallet balance.

Usage: python scripts/reset_demo_state.py
"""
import os
import sys
from pathlib import Path

import django

BASE_DIR = Path(__file__).resolve().parent.parent / "backend"
sys.path.insert(0, str(BASE_DIR))
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()

from decimal import Decimal  # noqa: E402

from accounts.models import User  # noqa: E402
from orders.models import Order  # noqa: E402
from growth.models import (  # noqa: E402
    GiftCard,
    MealPlanSubscription,
    Membership,
    SupportTicket,
    TableBooking,
)

DEMO_PHONES = ["9999999999", "8800000000", "9000000001"]
WALLET_RESET = Decimal("250.00")

removed = {}


def keep_latest(queryset, keep=1, order="-created_at"):
    rows = list(queryset.order_by(order))
    stale = rows[keep:]
    count = len(stale)
    for row in stale:
        row.delete()
    return count


for phone in DEMO_PHONES:
    user = User.objects.filter(phone=phone).first()
    if not user:
        continue

    # Gold: keep only the newest active membership, and make its window honest.
    memberships = Membership.objects.filter(user=user)
    removed["memberships"] = removed.get("memberships", 0) + keep_latest(memberships, keep=1)

    removed["bookings"] = removed.get("bookings", 0) + keep_latest(
        TableBooking.objects.filter(user=user), keep=1
    )
    removed["meal_plans"] = removed.get("meal_plans", 0) + keep_latest(
        MealPlanSubscription.objects.filter(user=user), keep=1
    )
    removed["gift_cards"] = removed.get("gift_cards", 0) + keep_latest(
        GiftCard.objects.filter(purchaser=user), keep=1
    )
    removed["tickets"] = removed.get("tickets", 0) + keep_latest(
        SupportTicket.objects.filter(user=user), keep=1
    )

    # keep one live order so tracking still has something to show, close the rest
    live = Order.objects.filter(user=user).exclude(
        status__in=[Order.Status.DELIVERED, Order.Status.CANCELLED]
    ).order_by("-created_at")
    stale_orders = list(live[1:])
    for order in stale_orders:
        order.status = Order.Status.CANCELLED
        order.save(update_fields=["status"])
    if stale_orders:
        removed["live_orders"] = removed.get("live_orders", 0) + len(stale_orders)

    if phone == "9999999999":
        user.wallet_balance = WALLET_RESET
        user.save(update_fields=["wallet_balance"])

# keep the demo membership at a realistic 90-day window
for membership in Membership.objects.filter(status=Membership.Status.ACTIVE):
    from datetime import timedelta

    from django.utils import timezone

    window = timezone.now() + timedelta(days=membership.plan.duration_days)
    if (membership.expires_at - window).days > 7:
        membership.expires_at = window
        membership.save(update_fields=["expires_at"])

print("Cleaned demo state:", ", ".join(f"{k}: -{v}" for k, v in removed.items()) or "nothing to do")
print("Demo wallet balance:", User.objects.get(phone="9999999999").wallet_balance)
