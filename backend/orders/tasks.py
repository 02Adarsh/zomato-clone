"""Lightweight background hooks. Swap the bodies for Celery tasks in production
(`celery -A config worker`) — the call sites stay identical."""
import logging

from django.utils import timezone

logger = logging.getLogger(__name__)


def schedule_rider_assignment(order):
    """Simulates the dispatch engine: auto-assigns the nearest free rider."""
    try:
        from delivery.models import DeliveryPartner

        rider = (
            DeliveryPartner.objects.filter(is_available=True, is_active=True)
            .order_by("-rating")
            .first()
        )
        if rider:
            rider.assign(order)
        else:
            logger.warning("No delivery partner available for order %s", order.order_number)
    except Exception as exc:  # pragma: no cover
        logger.exception("Rider assignment failed: %s", exc)


def auto_progress_order(order):
    """Demo helper used by the seed command / tests to walk an order forward."""
    flow = ["accepted", "preparing", "ready", "picked_up", "out_for_delivery", "delivered"]
    try:
        index = flow.index(order.status)
    except ValueError:
        return order
    if index + 1 < len(flow):
        order.set_status(flow[index + 1], note="Auto-progressed")
    return order
