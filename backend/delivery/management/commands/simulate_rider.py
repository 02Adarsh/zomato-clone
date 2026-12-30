"""Move a demo rider in real time so the live-tracking map can be tested.

Usage (backend folder, while `runserver` is running in another terminal):

    .\\.venv\\Scripts\\python.exe manage.py simulate_rider            # auto-pick active order
    .\\.venv\\Scripts\\python.exe manage.py simulate_rider --order 12
    .\\.venv\\Scripts\\python.exe manage.py simulate_rider --speed 6   # seconds per step

It walks the rider from the restaurant to the delivery address, writing an
OrderTrackPoint every step — exactly what a real phone would POST to
`/api/v1/delivery/partners/location/`. Open the customer app → Track order on
the same order and the bike moves on the map.
"""
from __future__ import annotations

import math
import time

from django.core.management.base import BaseCommand, CommandError
from django.utils import timezone

from delivery.models import DeliveryPartner, OrderTrackPoint
from orders.models import Order


def haversine_km(lat1, lon1, lat2, lon2):
    radius = 6371.0
    d_lat = math.radians(lat2 - lat1)
    d_lon = math.radians(lon2 - lon1)
    a = (
        math.sin(d_lat / 2) ** 2
        + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(d_lon / 2) ** 2
    )
    return 2 * radius * math.asin(math.sqrt(a))


class Command(BaseCommand):
    help = "Simulate a rider moving toward the delivery address (live-tracking demo)."

    def add_arguments(self, parser):
        parser.add_argument("--order", type=int, default=None, help="Order id")
        parser.add_argument("--speed", type=float, default=4.0, help="Seconds between steps")
        parser.add_argument("--steps", type=int, default=40, help="Steps per run")

    def handle(self, *args, **options):
        order = self._pick_order(options["order"])
        rider = order.rider
        if rider is None:
            rider = self._ensure_rider(order)

        start_lat = float(order.restaurant.latitude or 25.6127)
        start_lng = float(order.restaurant.longitude or 85.1376)
        end_lat = float(order.delivery_latitude or 25.6189)
        end_lng = float(order.delivery_longitude or 85.1172)

        steps = max(1, options["steps"])
        delay = max(0.5, options["speed"])
        self.stdout.write(
            self.style.SUCCESS(
                f"Order {order.order_number}: rider {rider.user.name} "
                f"moving {start_lat:.4f},{start_lng:.4f} -> {end_lat:.4f},{end_lng:.4f}"
            )
        )
        self.stdout.write("Ctrl+C to stop. Keep the customer app on the Track screen.\n")

        try:
            for step in range(steps + 1):
                ratio = step / steps
                # ease-in-out so the bike looks like it starts and stops
                eased = ratio * ratio * (3 - 2 * ratio)
                lat = start_lat + (end_lat - start_lat) * eased
                lng = start_lng + (end_lng - start_lng) * eased

                rider.current_latitude = round(lat, 6)
                rider.current_longitude = round(lng, 6)
                rider.last_location_at = timezone.now()
                rider.save(update_fields=["current_latitude", "current_longitude", "last_location_at"])
                OrderTrackPoint.objects.create(
                    order=order, rider=rider, latitude=round(lat, 6), longitude=round(lng, 6)
                )

                remaining = haversine_km(lat, lng, end_lat, end_lng)
                self.stdout.write(
                    f"  step {step:02d}/{steps}  {lat:.5f},{lng:.5f}  "
                    f"{remaining:.2f} km to go"
                )
                if step < steps:
                    time.sleep(delay)
        except KeyboardInterrupt:
            self.stdout.write("\nstopped by user")

        self.stdout.write(self.style.SUCCESS("\nRider reached the address."))

    def _pick_order(self, order_id):
        queryset = Order.objects.select_related("restaurant", "user", "rider__user")
        if order_id:
            order = queryset.filter(pk=order_id).first()
            if not order:
                raise CommandError(f"Order {order_id} not found.")
            return order
        order = (
            queryset.filter(status__in=Order.ACTIVE_STATUSES).order_by("-placed_at").first()
            or queryset.order_by("-placed_at").first()
        )
        if not order:
            raise CommandError("No orders in the database — place an order in the app first.")
        return order

    def _ensure_rider(self, order):
        """Assign the demo rider account if the order has none yet."""
        rider = DeliveryPartner.objects.filter(user__phone="9000000001").first()
        if not rider:
            rider = DeliveryPartner.objects.filter(is_active=True).first()
        if not rider:
            raise CommandError("No delivery partner found — run the seed command first.")
        rider.assign(order)
        order.refresh_from_db()
        return rider
