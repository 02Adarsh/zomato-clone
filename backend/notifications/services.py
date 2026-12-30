import logging

logger = logging.getLogger(__name__)


def notify(user, title, body="", data=None, type="system", image_url="", push=True):
    """Persist an in-app notification and (optionally) push it via FCM."""
    from .models import Notification

    if user is None:
        return None
    notification = Notification.objects.create(
        user=user, title=title, body=body, type=type,
        data=data or {}, image_url=image_url,
    )
    if push:
        send_push(user, title, body, data or {})
    return notification


def send_push(user, title, body, data=None):
    """FCM hook — logs in dev, sends when FCM_SERVER_KEY is configured."""
    from django.conf import settings

    if not getattr(user, "fcm_token", ""):
        return False
    if not settings.FCM_SERVER_KEY:
        logger.info("[PUSH:dry-run] %s -> %s | %s", user.phone, title, body)
        return True
    try:  # pragma: no cover - requires network + credentials
        import requests

        requests.post(
            "https://fcm.googleapis.com/fcm/send",
            json={"to": user.fcm_token,
                  "notification": {"title": title, "body": body},
                  "data": data},
            headers={"Authorization": f"key={settings.FCM_SERVER_KEY}"},
            timeout=5,
        )
        return True
    except Exception as exc:
        logger.warning("Push failed: %s", exc)
        return False


def notify_offer(user, coupon):
    return notify(user, f"🎁 {coupon.headline}", coupon.title,
                  {"coupon_code": coupon.code, "type": "coupon"}, type="offer")
