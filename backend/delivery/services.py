import logging

logger = logging.getLogger(__name__)


def broadcast_to_riders(order):
    """Notify nearby available riders that an order is ready for pickup."""
    from notifications.services import notify

    from .models import DeliveryPartner

    riders = DeliveryPartner.objects.filter(is_available=True, is_active=True).select_related("user")[:10]
    for rider in riders:
        notify(
            rider.user,
            "New pickup available",
            f"{order.restaurant.name} · {order.restaurant.locality} · earn ₹{order.delivery_fee}",
            {"order_id": order.id, "type": "pickup"},
        )
    logger.info("Broadcast order %s to %s riders", order.order_number, len(riders))
    return len(riders)


def record_track_point(order, rider, lat, lng):
    from .models import OrderTrackPoint

    rider.update_location(lat, lng)
    return OrderTrackPoint.objects.create(order=order, rider=rider, latitude=lat, longitude=lng)
