"""Growth + dining API surface."""
from datetime import date, timedelta
from decimal import Decimal

from django.conf import settings
from django.db.models import Q
from django.utils import timezone
from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response

from core.utils import money
from restaurants.models import MenuItem, Restaurant
from restaurants.serializers import RestaurantListSerializer

from .models import (
    DishCollection,
    GiftCard,
    MealPlan,
    MealPlanSubscription,
    Membership,
    MembershipPlan,
    SupportMessage,
    SupportTicket,
    TableBooking,
    active_membership,
)
from .serializers import (
    DishCollectionSerializer,
    GiftCardSerializer,
    MealPlanSerializer,
    MealPlanSubscriptionSerializer,
    MembershipPlanSerializer,
    MembershipSerializer,
    SupportMessageSerializer,
    SupportTicketSerializer,
    TableBookingSerializer,
)

AGENT_NAME = "Zomato Care"
SLA_MINUTES = 2


# --------------------------------------------------------------------- membership
@api_view(["GET"])
@permission_classes([AllowAny])
def membership_plans(request):
    plans = MembershipPlan.objects.filter(is_active=True)
    current = active_membership(request.user)
    return Response(
        {
            "plans": MembershipPlanSerializer(
                plans, many=True, context={"request": request}
            ).data,
            "membership": MembershipSerializer(current).data if current else None,
            "free_delivery_threshold": str(settings.FREE_DELIVERY_ABOVE),
        }
    )


@api_view(["GET"])
@permission_classes([IsAuthenticated])
def membership_me(request):
    current = active_membership(request.user)
    saved = Decimal("0")
    orders_saved = 0
    if current:
        saved = current.total_saved
        orders_saved = current.orders_saved
    return Response(
        {
            "membership": MembershipSerializer(current).data if current else None,
            "orders_saved": orders_saved,
            "total_saved": str(money(saved)),
            "plans": MembershipPlanSerializer(
                MembershipPlan.objects.filter(is_active=True), many=True,
                context={"request": request},
            ).data,
        }
    )


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def membership_subscribe(request):
    code = (request.data.get("plan_code") or "").strip()
    plan = MembershipPlan.objects.filter(code=code, is_active=True).first()
    if not plan:
        return Response({"detail": "Unknown plan."}, status=status.HTTP_400_BAD_REQUEST)

    if request.data.get("payment_method", "wallet") == "wallet" and request.user.wallet_balance < plan.price:
        return Response(
            {"detail": f"Wallet balance is ₹{request.user.wallet_balance}. "
                       f"Add ₹{money(plan.price - request.user.wallet_balance)} to continue."},
            status=status.HTTP_400_BAD_REQUEST,
        )

    current = active_membership(request.user)
    now = timezone.now()
    if current and current.plan_id == plan.id:
        current.expires_at = max(current.expires_at, now) + timedelta(days=plan.duration_days)
        current.amount_paid += plan.price
        current.auto_renew = bool(request.data.get("auto_renew", current.auto_renew))
        current.save()
        membership = current
    else:
        if current:
            current.status = Membership.Status.CANCELLED
            current.save(update_fields=["status"])
        membership = Membership.objects.create(
            user=request.user,
            plan=plan,
            expires_at=now + timedelta(days=plan.duration_days),
            amount_paid=plan.price,
            auto_renew=bool(request.data.get("auto_renew", True)),
        )

    if request.data.get("payment_method", "wallet") == "wallet":
        request.user.wallet_balance -= plan.price
        request.user.save(update_fields=["wallet_balance"])

    return Response(
        {
            "membership": MembershipSerializer(membership).data,
            "wallet_balance": str(request.user.wallet_balance),
            "detail": f"You're {plan.name}! Free delivery on orders above "
                      f"₹{int(plan.free_delivery_above)}.",
        },
        status=status.HTTP_201_CREATED,
    )


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def membership_cancel(request):
    current = active_membership(request.user)
    if not current:
        return Response({"detail": "No active membership."}, status=status.HTTP_400_BAD_REQUEST)
    current.auto_renew = False
    current.save(update_fields=["auto_renew"])
    return Response({"detail": "Auto-renew off. Benefits stay active until "
                              f"{current.expires_at:%d %b %Y}.", "membership":
                     MembershipSerializer(current).data})


# --------------------------------------------------------------------- meal plans
@api_view(["GET"])
@permission_classes([AllowAny])
def meal_plans(request):
    plans = MealPlan.objects.filter(is_active=True)
    subs = []
    if request.user.is_authenticated:
        subs = MealPlanSubscription.objects.filter(
            user=request.user, status=MealPlanSubscription.Status.ACTIVE
        ).select_related("plan")
    return Response(
        {
            "plans": MealPlanSerializer(plans, many=True, context={"request": request}).data,
            "subscriptions": MealPlanSubscriptionSerializer(subs, many=True).data,
        }
    )


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def meal_plan_subscribe(request, pk):
    plan = MealPlan.objects.filter(pk=pk, is_active=True).first()
    if not plan:
        return Response({"detail": "Plan not found."}, status=status.HTTP_404_NOT_FOUND)
    total = plan.price_per_meal * plan.meals_per_day * plan.days
    if request.data.get("payment_method", "wallet") == "wallet":
        if request.user.wallet_balance < total:
            return Response({"detail": "Not enough wallet balance for this plan."},
                            status=status.HTTP_400_BAD_REQUEST)
        request.user.wallet_balance -= total
        request.user.save(update_fields=["wallet_balance"])

    today = date.today()
    sub = MealPlanSubscription.objects.create(
        user=request.user,
        plan=plan,
        started_on=today,
        ends_on=today + timedelta(days=plan.days - 1),
        meals_remaining=plan.days * plan.meals_per_day,
        preference=(request.data.get("preference") or "veg").lower(),
        amount_paid=total,
    )
    return Response(
        {
            "subscription": MealPlanSubscriptionSerializer(sub).data,
            "wallet_balance": str(request.user.wallet_balance),
            "detail": f"{plan.name} starts tomorrow. First delivery 12:30 PM.",
        },
        status=status.HTTP_201_CREATED,
    )


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def meal_subscription_action(request, pk, action):
    sub = MealPlanSubscription.objects.filter(pk=pk, user=request.user).first()
    if not sub:
        return Response({"detail": "Subscription not found."}, status=status.HTTP_404_NOT_FOUND)
    if action == "pause":
        sub.status = MealPlanSubscription.Status.PAUSED
    elif action == "resume":
        sub.status = MealPlanSubscription.Status.ACTIVE
    elif action == "cancel":
        sub.status = MealPlanSubscription.Status.CANCELLED
    else:
        return Response({"detail": "Unknown action."}, status=status.HTTP_400_BAD_REQUEST)
    sub.save(update_fields=["status"])
    return Response({"subscription": MealPlanSubscriptionSerializer(sub).data})


# ------------------------------------------------------------------------ dining
@api_view(["GET"])
@permission_classes([AllowAny])
def dining_venues(request):
    qs = Restaurant.objects.filter(is_active=True, accepts_bookings=True).prefetch_related("cuisines")
    city = (request.query_params.get("city") or "").strip()
    query = (request.query_params.get("q") or "").strip()
    if city:
        qs = qs.filter(city__icontains=city)
    if query:
        qs = qs.filter(Q(name__icontains=query) | Q(locality__icontains=query) |
                       Q(cuisines__name__icontains=query)).distinct()
    return Response(
        {
            "venues": RestaurantListSerializer(
                qs, many=True, context={"request": request}
            ).data,
            "slots_today": TableBooking.slots_for(date.today()),
        }
    )


@api_view(["GET"])
@permission_classes([AllowAny])
def dining_slots(request):
    slug = request.query_params.get("restaurant")
    day = request.query_params.get("date") or date.today().isoformat()
    restaurant = Restaurant.objects.filter(slug=slug).first()
    if not restaurant:
        return Response({"detail": "Restaurant not found."}, status=status.HTTP_404_NOT_FOUND)
    try:
        booked_day = date.fromisoformat(day)
    except ValueError:
        return Response({"detail": "Use YYYY-MM-DD."}, status=status.HTTP_400_BAD_REQUEST)
    counts = {}
    for slot in TableBooking.objects.filter(restaurant=restaurant, booking_date=booked_day).exclude(
        status__in=[TableBooking.Status.CANCELLED, TableBooking.Status.NO_SHOW]
    ).values_list("slot", flat=True):
        counts[slot] = counts.get(slot, 0) + 1
    capacity = settings.DINING_SLOT_CAPACITY
    return Response(
        {
            "restaurant": restaurant.name,
            "date": day,
            "slots": [
                {
                    "slot": slot,
                    "available": counts.get(slot, 0) < capacity,
                    "left": max(0, capacity - counts.get(slot, 0)),
                }
                for slot in TableBooking.slots_for(booked_day)
            ],
            "covers_charge": str(settings.DINING_COVER_CHARGE),
        }
    )


@api_view(["GET", "POST"])
@permission_classes([IsAuthenticated])
def table_bookings(request):
    if request.method == "GET":
        qs = TableBooking.objects.filter(user=request.user).select_related("restaurant")
        upcoming = [b for b in qs if b.status in ("pending", "confirmed") and b.booking_date >= date.today()]
        past = [b for b in qs if b not in upcoming]
        return Response(
            {
                "upcoming": TableBookingSerializer(upcoming, many=True,
                                                   context={"request": request}).data,
                "past": TableBookingSerializer(past[:20], many=True,
                                               context={"request": request}).data,
            }
        )

    data = request.data
    restaurant = Restaurant.objects.filter(pk=data.get("restaurant")).first()
    if not restaurant:
        return Response({"detail": "Choose a restaurant."}, status=status.HTTP_400_BAD_REQUEST)
    try:
        day = date.fromisoformat(str(data.get("booking_date")))
    except (TypeError, ValueError):
        return Response({"detail": "Use YYYY-MM-DD for booking_date."},
                        status=status.HTTP_400_BAD_REQUEST)
    slot = str(data.get("slot") or "")
    if slot not in TableBooking.slots_for(day):
        return Response({"detail": "Pick a valid 30-minute slot between 12:00 and 22:30."},
                        status=status.HTTP_400_BAD_REQUEST)
    if day < date.today():
        return Response({"detail": "Pick a date from today onwards."},
                        status=status.HTTP_400_BAD_REQUEST)

    guests = int(data.get("guests") or 2)
    if not 1 <= guests <= 20:
        return Response({"detail": "Guests must be between 1 and 20."},
                        status=status.HTTP_400_BAD_REQUEST)

    if TableBooking.objects.filter(user=request.user, restaurant=restaurant,
                                   booking_date=day, slot=slot).exclude(
        status=TableBooking.Status.CANCELLED).exists():
        return Response({"detail": "You already hold this slot for this restaurant."},
                        status=status.HTTP_400_BAD_REQUEST)

    taken = TableBooking.objects.filter(restaurant=restaurant, booking_date=day, slot=slot).exclude(
        status__in=[TableBooking.Status.CANCELLED, TableBooking.Status.NO_SHOW]).count()
    if taken >= settings.DINING_SLOT_CAPACITY:
        return Response({"detail": "That slot just filled up. Try another time."},
                        status=status.HTTP_409_CONFLICT)

    booking = TableBooking.objects.create(
        user=request.user,
        restaurant=restaurant,
        booking_date=day,
        slot=slot,
        guests=guests,
        occasion=data.get("occasion") or "casual",
        notes=(data.get("notes") or "")[:240],
        status=TableBooking.Status.CONFIRMED,
        covers_charge=Decimal(str(settings.DINING_COVER_CHARGE)) * guests,
    )
    return Response(
        {
            "booking": TableBookingSerializer(booking, context={"request": request}).data,
            "detail": f"Table for {guests} confirmed at {restaurant.name} · {day} {slot}.",
        },
        status=status.HTTP_201_CREATED,
    )


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def cancel_booking(request, pk):
    booking = TableBooking.objects.filter(pk=pk, user=request.user).first()
    if not booking:
        return Response({"detail": "Booking not found."}, status=status.HTTP_404_NOT_FOUND)
    booking.status = TableBooking.Status.CANCELLED
    booking.save(update_fields=["status"])
    return Response({"detail": "Booking cancelled.", "booking":
                     TableBookingSerializer(booking, context={"request": request}).data})


# --------------------------------------------------------------------- gift cards
@api_view(["GET", "POST"])
@permission_classes([IsAuthenticated])
def gift_cards(request):
    if request.method == "GET":
        bought = GiftCard.objects.filter(purchaser=request.user)
        used = GiftCard.objects.filter(redeemed_by=request.user)
        return Response(
            {
                "bought": GiftCardSerializer(bought, many=True).data,
                "redeemed": GiftCardSerializer(used, many=True).data,
                "presets": [100, 250, 500, 1000, 2000],
                "wallet_balance": str(request.user.wallet_balance),
            }
        )

    amount = Decimal(str(request.data.get("amount") or 0))
    if amount < 100 or amount > 10000:
        return Response({"detail": "Gift card value must be between ₹100 and ₹10,000."},
                        status=status.HTTP_400_BAD_REQUEST)
    if request.data.get("payment_method", "wallet") == "wallet":
        if request.user.wallet_balance < amount:
            return Response({"detail": "Not enough wallet balance."},
                            status=status.HTTP_400_BAD_REQUEST)
        request.user.wallet_balance -= amount
        request.user.save(update_fields=["wallet_balance"])

    card = GiftCard.objects.create(
        purchaser=request.user,
        amount=amount,
        balance=amount,
        recipient_name=(request.data.get("recipient_name") or "")[:80],
        recipient_phone=(request.data.get("recipient_phone") or "")[:15],
        message=(request.data.get("message") or "")[:200],
    )
    return Response(
        {"gift_card": GiftCardSerializer(card).data,
         "detail": f"{card.code} is ready to share. Valid till {card.expires_on:%d %b %Y}."},
        status=status.HTTP_201_CREATED,
    )


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def redeem_gift_card(request):
    code = (request.data.get("code") or "").strip().upper()
    card = GiftCard.objects.filter(code=code).first()
    if not card:
        return Response({"detail": "That gift code doesn't exist."},
                        status=status.HTTP_404_NOT_FOUND)
    if not card.is_usable:
        return Response({"detail": "This gift card has already been used or expired."},
                        status=status.HTTP_400_BAD_REQUEST)
    if card.purchaser_id == request.user.id:
        return Response({"detail": "You can't redeem your own gift card."},
                        status=status.HTTP_400_BAD_REQUEST)

    request.user.wallet_balance += card.balance
    request.user.save(update_fields=["wallet_balance"])
    card.redeemed_by = request.user
    card.status = GiftCard.Status.REDEEMED
    balance = card.balance
    card.balance = Decimal("0")
    card.save(update_fields=["redeemed_by", "status", "balance"])
    return Response({"detail": f"₹{money(balance)} added to your wallet.",
                     "wallet_balance": str(request.user.wallet_balance)})


# ---------------------------------------------------------------------- referrals
@api_view(["GET"])
@permission_classes([IsAuthenticated])
def referral_me(request):
    invited = request.user.referrals.all()
    earned = sum((r.referral_bonus for r in invited), Decimal("0"))
    return Response(
        {
            "code": request.user.referral_code,
            "share_message": (f"Order your favourites on Zomato Clone — use my code "
                              f"{request.user.referral_code} and get ₹100 off your first order."),
            "referral_reward": str(settings.REFERRAL_REWARD),
            "referee_reward": str(settings.REFEREE_REWARD),
            "invited_count": invited.count(),
            "earned": str(money(earned)),
            "friends": [
                {
                    "name": r.name or "Friend",
                    "joined": r.date_joined.date().isoformat(),
                    "reward": str(r.referral_bonus or 0),
                }
                for r in invited.order_by("-date_joined")[:20]
            ],
        }
    )


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def referral_apply(request):
    code = (request.data.get("code") or "").strip().upper()
    if not code:
        return Response({"detail": "Enter a referral code."}, status=status.HTTP_400_BAD_REQUEST)
    if request.user.referred_by_id:
        return Response({"detail": "You've already used a referral code."},
                        status=status.HTTP_400_BAD_REQUEST)
    inviter = request.user.__class__.objects.filter(referral_code__iexact=code).first()
    if not inviter or inviter.id == request.user.id:
        return Response({"detail": "That code isn't valid."}, status=status.HTTP_400_BAD_REQUEST)

    reward = Decimal(str(settings.REFEREE_REWARD))
    request.user.referred_by = inviter
    request.user.wallet_balance += reward
    request.user.save(update_fields=["referred_by", "wallet_balance"])

    inviter_bonus = Decimal(str(settings.REFERRAL_REWARD))
    inviter.wallet_balance += inviter_bonus
    inviter.referral_bonus = (inviter.referral_bonus or Decimal("0")) + inviter_bonus
    inviter.save(update_fields=["wallet_balance", "referral_bonus"])

    return Response({"detail": f"₹{reward} added to your wallet. Happy eating!",
                     "wallet_balance": str(request.user.wallet_balance)})


# ------------------------------------------------------------------------ support
CANNED_REPLIES = {
    "order": ("I can see your order. Restaurants prepare fresh, so a 5-7 minute delay is "
              "normal at peak hours. If it crosses the promise time I'll raise a "
              "compensation for you right away."),
    "payment": ("Thanks for the details. Payments reflect within 3-5 working days when a "
                "refund is triggered; wallet refunds are instant. I've flagged this to the "
                "payments team."),
    "delivery": ("I'm checking with the delivery partner now. You can also share live "
                 "location from the tracking screen — I'll keep you posted here."),
    "quality": ("I'm really sorry about that. Please share a photo if you can — I'll issue "
                "a refund for the affected item and flag the kitchen."),
    "account": ("Let me look at your account. Gold benefits apply to delivery orders above "
                "₹99; if a fee was charged incorrectly I'll reverse it."),
    "other": ("Happy to help! Tell me a little more and I'll take it from there."),
}


@api_view(["GET", "POST"])
@permission_classes([IsAuthenticated])
def support_tickets(request):
    if request.method == "GET":
        tickets = SupportTicket.objects.filter(user=request.user).prefetch_related("messages")
        return Response(
            {
                "tickets": SupportTicketSerializer(tickets, many=True).data,
                "quick_actions": [
                    "My order is late",
                    "Wrong item delivered",
                    "Refund not received",
                    "Gold benefits not applied",
                    "Payment failed but money deducted",
                ],
                "agent": AGENT_NAME,
                "sla_minutes": SLA_MINUTES,
            }
        )

    subject = (request.data.get("subject") or "").strip()
    if not subject:
        return Response({"detail": "Add a subject."}, status=status.HTTP_400_BAD_REQUEST)
    ticket = SupportTicket.objects.create(
        user=request.user,
        order_id=request.data.get("order") or None,
        subject=subject[:140],
        category=request.data.get("category") or "order",
        status=SupportTicket.Status.PENDING,
    )
    SupportMessage.objects.create(ticket=ticket, body=subject, is_agent=False,
                                  author_name=request.user.name or "You")
    SupportMessage.objects.create(
        ticket=ticket,
        body=CANNED_REPLIES.get(ticket.category, CANNED_REPLIES["other"]),
        is_agent=True, author_name=AGENT_NAME,
    )
    return Response({"ticket": SupportTicketSerializer(ticket).data},
                    status=status.HTTP_201_CREATED)


@api_view(["GET", "POST"])
@permission_classes([IsAuthenticated])
def support_ticket_detail(request, pk):
    ticket = SupportTicket.objects.filter(pk=pk, user=request.user).prefetch_related("messages").first()
    if not ticket:
        return Response({"detail": "Ticket not found."}, status=status.HTTP_404_NOT_FOUND)
    if request.method == "GET":
        return Response({"ticket": SupportTicketSerializer(ticket).data})

    body = (request.data.get("body") or "").strip()
    if not body:
        return Response({"detail": "Type a message."}, status=status.HTTP_400_BAD_REQUEST)
    SupportMessage.objects.create(ticket=ticket, body=body[:1000], is_agent=False,
                                  author_name=request.user.name or "You")
    SupportMessage.objects.create(
        ticket=ticket,
        body="Got it — I've added this to your ticket. Anything else I can check while "
             "I'm here?",
        is_agent=True, author_name=AGENT_NAME,
    )
    ticket.status = SupportTicket.Status.PENDING
    ticket.save(update_fields=["status"])
    # Re-read so the freshly created messages are not masked by the prefetch cache.
    ticket = SupportTicket.objects.filter(pk=ticket.pk).prefetch_related("messages").first()
    return Response({"ticket": SupportTicketSerializer(ticket).data})


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def resolve_ticket(request, pk):
    ticket = SupportTicket.objects.filter(pk=pk, user=request.user).first()
    if not ticket:
        return Response({"detail": "Ticket not found."}, status=status.HTTP_404_NOT_FOUND)
    ticket.status = SupportTicket.Status.RESOLVED
    ticket.resolution = (request.data.get("resolution") or "Resolved by customer")[:240]
    ticket.save(update_fields=["status", "resolution"])
    return Response({"ticket": SupportTicketSerializer(ticket).data})


# ---------------------------------------------------------------------- discovery
def _dish_payload(items, request):
    return [
        {
            "id": item.id,
            "name": item.name,
            "price": str(item.price),
            "mrp": str(item.mrp) if item.mrp else None,
            "image": request.build_absolute_uri(item.display_image) if item.display_image else None,
            "is_veg": item.is_veg,
            "calories": item.calories,
            "health_tags": item.health_tags,
            "restaurant_id": item.restaurant_id,
            "restaurant_name": item.restaurant.name,
            "restaurant_slug": item.restaurant.slug,
            "rating": str(item.restaurant.rating),
        }
        for item in items
    ]


@api_view(["GET"])
@permission_classes([AllowAny])
def whats_on_your_mind(request):
    """Dish-level rails with real photos, all served by the backend."""
    collections = DishCollection.objects.filter(is_active=True).prefetch_related(
        "items__restaurant"
    )
    kinds = request.query_params.get("kind")
    if kinds:
        collections = collections.filter(kind=kinds)
    return Response(
        {
            "collections": DishCollectionSerializer(
                collections, many=True, context={"request": request}
            ).data,
            "budget_max": str(settings.BUDGET_MEAL_CAP),
        }
    )


DRINK_CATEGORIES = ("Shakes", "Beverages", "Sides & Drinks", "Desserts",
                    "Cakes & Brownies", "Indian Sweets", "Sides & Drinks")


@api_view(["GET"])
@permission_classes([AllowAny])
def budget_meals(request):
    """Zomato's curated 'meals under ₹250' cohort — savoury first."""
    cap = Decimal(str(request.query_params.get("max") or settings.BUDGET_MEAL_CAP))
    base = MenuItem.objects.filter(is_available=True, price__lte=cap,
                                   restaurant__is_active=True).select_related("restaurant")
    meals = base.exclude(category__name__in=DRINK_CATEGORIES).order_by("-order_count", "price")
    items = list(meals[:24])
    if len(items) < 24:
        items += list(base.exclude(id__in=[i.id for i in items]).order_by("price")[: 24 - len(items)])
    return Response(
        {
            "max_price": str(cap),
            "count": len(items),
            "items": _dish_payload(items, request),
        }
    )


@api_view(["GET"])
@permission_classes([AllowAny])
def healthy_picks(request):
    """Healthy mode: lighter dishes by calories with health tags."""
    limit = int(request.query_params.get("max_calories") or 550)
    base = MenuItem.objects.filter(is_available=True, calories__lte=limit,
                                   calories__isnull=False,
                                   restaurant__is_active=True).select_related("restaurant")
    dishes = base.exclude(category__name__in=DRINK_CATEGORIES).order_by("calories")
    items = list(dishes[:24])
    if len(items) < 24:
        items += list(base.exclude(id__in=[i.id for i in items]).order_by("calories")[: 24 - len(items)])
    plans = MealPlan.objects.filter(is_active=True)
    return Response(
        {
            "max_calories": limit,
            "items": _dish_payload(items, request),
            "meal_plans": MealPlanSerializer(plans, many=True,
                                            context={"request": request}).data,
        }
    )


@api_view(["GET"])
@permission_classes([AllowAny])
def collection_detail(request, slug):
    collection = DishCollection.objects.filter(slug=slug, is_active=True).prefetch_related(
        "items__restaurant"
    ).first()
    if not collection:
        return Response({"detail": "Collection not found."}, status=status.HTTP_404_NOT_FOUND)
    return Response(
        {
            "collection": DishCollectionSerializer(
                collection, context={"request": request}
            ).data,
            "items": _dish_payload(
                [i for i in collection.items.all() if i.is_available], request
            ),
        }
    )


@api_view(["GET"])
@permission_classes([AllowAny])
def for_you(request):
    """Lightweight taste model: cuisines you order + dishes you repeat.

    Not a black box — it scores the catalogue on order history, favourites and
    the current time of day, which is exactly the kind of signal Zomato's own
    recommendation rails lean on.
    """
    from orders.models import OrderItem
    from restaurants.models import Cuisine

    user = request.user
    ordered_names, cuisine_ids = [], []
    if user.is_authenticated:
        ordered_names = list(
            OrderItem.objects.filter(order__user=user)
            .values_list("name", flat=True)[:50]
        )
        cuisine_ids = list(
            Cuisine.objects.filter(restaurants__orders__user=user)
            .values_list("id", flat=True).distinct()
        )

    hour = timezone.localtime().hour
    slot = "breakfast" if hour < 11 else "lunch" if hour < 16 else "evening" if hour < 19 else "dinner"

    qs = MenuItem.objects.filter(is_available=True, restaurant__is_active=True).select_related("restaurant")
    if cuisine_ids:
        qs = qs.filter(restaurant__cuisines__id__in=cuisine_ids)
    slot_words = {
        "breakfast": ("idli", "dosa", "vada", "cis", "coffee", "paratha"),
        "lunch": ("biryani", "thali", "rice", "curry", "roti", "naan"),
        "evening": ("momos", "roll", "fries", "cis", "coffee", "shake", "nuggets"),
        "dinner": ("biryani", "curry", "pizza", "burger", "noodles", "kebab"),
    }.get(slot, ())

    scored = []
    for item in qs.distinct()[:400]:
        score = item.order_count * 2
        if item.is_bestseller:
            score += 20
        if item.name in ordered_names:
            score += 25
        if any(word in item.name.lower() for word in slot_words):
            score += 30
        if item.restaurant.rating >= 4.2:
            score += 8
        scored.append((score, item))
    scored.sort(key=lambda pair: pair[0], reverse=True)
    picks = [item for _, item in scored[:12]]

    return Response(
        {
            "slot": slot,
            "headline": {
                "breakfast": "Good morning — start with something warm",
                "lunch": "Lunch picks for you",
                "evening": "4 PM cravings, sorted",
                "dinner": "Dinner, decided",
            }[slot],
            "items": _dish_payload(picks, request),
            "based_on": {
                "past_orders": len(ordered_names),
                "cuisines": len(cuisine_ids),
            },
        }
    )
