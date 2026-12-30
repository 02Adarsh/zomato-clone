import math
import random
import string

from django.utils import timezone


def generate_otp(length=6):
    return "".join(random.choices(string.digits, k=length))


def haversine_km(lat1, lon1, lat2, lon2):
    """Great-circle distance in kilometres between two WGS-84 points."""
    if None in (lat1, lon1, lat2, lon2):
        return None
    r = 6371.0
    p1, p2 = math.radians(float(lat1)), math.radians(float(lat2))
    dp = p2 - p1
    dl = math.radians(float(lon2) - float(lon1))
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return round(2 * r * math.asin(math.sqrt(a)), 2)


def estimate_eta(distance_km, prep_minutes=20, speed_kmph=18):
    """Rough ETA used by the client when the restaurant has no fixed promise."""
    if distance_km is None:
        return prep_minutes, prep_minutes + 10
    travel = max(6, int((distance_km / speed_kmph) * 60))
    return prep_minutes + travel - 5, prep_minutes + travel + 5


def unique_code(prefix="", length=6):
    return f"{prefix}{''.join(random.choices(string.ascii_uppercase + string.digits, k=length))}"


def money(value):
    """Quantise to 2 dp without float drift."""
    from decimal import Decimal, ROUND_HALF_UP

    return Decimal(str(value)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def today_range():
    now = timezone.localtime()
    start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    return start, now
