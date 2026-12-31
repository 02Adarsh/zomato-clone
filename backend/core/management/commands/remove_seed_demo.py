"""Remove only records created by the development seed commands.

This is deliberately not `flush`.  The default is a read-only report; deletion
requires an explicit `--apply`.  If a real user has an order, review, booking,
favorite, cart or subscription connected to a seeded record, the command stops
instead of deleting that real data.
"""
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils.text import slugify

from accounts.models import EmailOTP, Favorite, OTP, User
from delivery.models import DeliveryPartner  # noqa: F401 - documents the rider relation
from growth.models import (
    DishCollection,
    GiftCard,
    MealPlan,
    MealPlanSubscription,
    Membership,
    MembershipPlan,
    SupportTicket,
    TableBooking,
)
from orders.models import Cart, Order
from payments.models import Payment
from promotions.models import Coupon, CouponRedemption, Offer
from restaurants.models import Cuisine, Restaurant
from reviews.models import Review, ReviewVote

from .seed_demo import COUPONS, CUISINES, RESTAURANTS


class Command(BaseCommand):
    help = "Dry-run or safely remove the exact development seed records"

    def add_arguments(self, parser):
        parser.add_argument(
            "--apply",
            action="store_true",
            help="Actually delete matching seed records (without this, only report)",
        )

    def handle(self, *args, **options):
        # These are stable values written by seed_demo.py.  In particular, do
        # not use broad phone/name patterns that could match a real account.
        reviewer_names = [
            "Priya Verma", "Rahul Gupta", "Sneha Jha", "Vikram Ranjan",
            "Anjali Kumari", "Manish Tiwari", "Kavita Sinha", "Rohit Anand",
        ]
        rider_names = ["Ravi Kumar", "Suresh Yadav", "Imran Ali", "Deepak Singh"]
        expected_users = {"9999999999": "Aarav Sharma", "7000000000": "Platform Admin"}
        expected_users.update({f"970000000{i}": name for i, name in enumerate(reviewer_names, 1)})
        expected_users.update({f"900000000{i}": name for i, name in enumerate(rider_names, 1)})
        for index, spec in enumerate(RESTAURANTS):
            expected_users[f"88000000{index:02d}"] = f"{spec['name']} Owner"

        users = list(User.objects.filter(phone__in=expected_users))
        mismatched = [
            f"{user.phone} ({user.name!r})" for user in users
            if user.name != expected_users[user.phone]
        ]
        if mismatched:
            raise CommandError(
                "A known demo phone has a different account name; refusing to delete it. "
                "Review these records in Django admin: " + ", ".join(mismatched)
            )

        # If a demo email exists on an unrelated account, stop rather than
        # guessing whether it is a migrated demo account or a real email login.
        demo_emails = {
            user.email for user in users if user.email
        } | {"aarav@example.com", "admin@zomatoclone.dev"}
        unrelated_email_users = User.objects.filter(email__in=demo_emails).exclude(
            phone__in=expected_users
        )
        if unrelated_email_users.exists():
            raise CommandError(
                "A demo email is attached to an unrelated account; refusing to delete it. "
                "Review the email in Django admin first."
            )

        restaurant_specs = []
        for index, spec in enumerate(RESTAURANTS):
            restaurant_specs.append({
                "name": spec["name"],
                "slug": slugify(spec["name"]),
                "locality": spec["locality"],
                "owner_phone": f"88000000{index:02d}",
            })

        restaurants = []
        for spec in restaurant_specs:
            match = Restaurant.objects.filter(
                name=spec["name"],
                locality=spec["locality"],
                owner__phone=spec["owner_phone"],
            ).first()
            if match:
                restaurants.append(match)
        restaurants = list({restaurant.pk: restaurant for restaurant in restaurants}.values())

        # A seeded slug with a different owner/name is not safe to infer as a
        # demo restaurant.  Report it instead of deleting a real restaurant.
        expected_slugs = [spec["slug"] for spec in restaurant_specs]
        unmatched_slugs = Restaurant.objects.filter(slug__in=expected_slugs).exclude(
            pk__in=[restaurant.pk for restaurant in restaurants]
        )
        if unmatched_slugs.exists():
            raise CommandError(
                "A seeded restaurant slug belongs to a different/changed record; "
                "refusing to delete it. Review: "
                + ", ".join(unmatched_slugs.values_list("slug", flat=True))
            )

        restaurant_ids = [restaurant.pk for restaurant in restaurants]
        user_ids = [user.pk for user in users]
        coupons = list(Coupon.objects.filter(code__in=[item[0] for item in COUPONS]))
        for restaurant in restaurants:
            coupons.extend(Coupon.objects.filter(code=f"DEAL{restaurant.pk}"))
        coupons = list({coupon.pk: coupon for coupon in coupons}.values())
        coupon_ids = [coupon.pk for coupon in coupons]

        offers = list(Offer.objects.filter(
            title__in=[
                "50% OFF up to ₹150", "Free delivery on ₹299+", "Biryani nights",
                "Gold at ₹99", "Meals under ₹250", "Book a table",
            ],
            deep_link__in=["/restaurants", "/gold", "/budget", "/dineout"],
        ))
        collections = list(DishCollection.objects.filter(slug__in=[
            "mind-north-indian", "mind-biryani", "mind-pizza", "mind-burger",
            "mind-chinese", "mind-south-indian", "mind-rolls", "mind-desserts",
            "mind-beverages", "meals-under-250", "healthy-picks", "trending-now",
        ]))
        plans = list(MembershipPlan.objects.filter(code__in=[
            "gold-3m", "gold-12m", "silver-3m",
        ]))
        meal_plans = list(MealPlan.objects.filter(code__in=[
            "veg-5d", "protein-7d", "light-15d",
        ]))
        cuisine_names = [item[0] for item in CUISINES]

        # Safety checks: all are against real users/records, not broad deletes.
        def stop_if(query, message):
            blocked = query if isinstance(query, bool) else query.exists()
            if blocked:
                raise CommandError(message + " No rows were deleted; use Django admin to review it.")

        stop_if(
            Order.objects.filter(user__in=user_ids).exclude(restaurant__in=restaurant_ids),
            "A demo user has an order at a non-seeded restaurant",
        )
        stop_if(
            Order.objects.filter(restaurant__in=restaurant_ids).exclude(user__in=user_ids),
            "A real user has an order at a seeded restaurant",
        )
        stop_if(
            Order.objects.filter(coupon__in=coupon_ids).exclude(user__in=user_ids),
            "A real user has an order using a seeded coupon",
        )
        stop_if(
            Order.objects.filter(address__user__in=user_ids).exclude(user__in=user_ids),
            "A real order uses a demo user's saved address",
        )
        stop_if(
            Order.objects.filter(rider__user__in=user_ids).exclude(user__in=user_ids),
            "A real order is assigned to a demo rider",
        )
        stop_if(
            Review.objects.filter(user__in=user_ids).exclude(restaurant__in=restaurant_ids),
            "A demo user has a review at a non-seeded restaurant",
        )
        stop_if(
            Review.objects.filter(restaurant__in=restaurant_ids).exclude(user__in=user_ids),
            "A real user has a review at a seeded restaurant",
        )
        stop_if(
            Favorite.objects.filter(restaurant__in=restaurant_ids).exclude(user__in=user_ids),
            "A real user has a favorite at a seeded restaurant",
        )
        stop_if(
            Cart.objects.filter(restaurant__in=restaurant_ids).exclude(user__in=user_ids),
            "A real user has a cart at a seeded restaurant",
        )
        stop_if(
            TableBooking.objects.filter(restaurant__in=restaurant_ids).exclude(user__in=user_ids),
            "A real user has a table booking at a seeded restaurant",
        )
        stop_if(
            Restaurant.objects.filter(owner__in=user_ids).exclude(pk__in=restaurant_ids),
            "A demo owner has another, non-seeded restaurant",
        )
        stop_if(
            CouponRedemption.objects.filter(coupon__in=coupon_ids).exclude(user__in=user_ids),
            "A real user redeemed a seeded coupon",
        )
        stop_if(
            Offer.objects.filter(coupon__in=coupon_ids).exclude(pk__in=[o.pk for o in offers]),
            "A non-seeded offer uses a seeded coupon",
        )
        stop_if(
            DishCollection.objects.filter(items__restaurant__in=restaurant_ids).exclude(
                pk__in=[collection.pk for collection in collections]
            ),
            "A non-seeded collection contains a seeded menu item",
        )
        stop_if(
            Membership.objects.filter(plan__in=plans).exclude(user__in=user_ids),
            "A real user has a membership on a seeded plan",
        )
        stop_if(
            MealPlanSubscription.objects.filter(plan__in=meal_plans).exclude(user__in=user_ids),
            "A real user has a subscription on a seeded meal plan",
        )
        # The demo seeder does not create these records. If one exists on a
        # known demo account, it is real activity and must not be cascade-deleted.
        stop_if(
            Payment.objects.filter(user__in=user_ids).exists(),
            "A known demo user has a payment record",
        )
        stop_if(
            SupportTicket.objects.filter(user__in=user_ids).exists(),
            "A known demo user has a support ticket",
        )
        stop_if(
            GiftCard.objects.filter(purchaser__in=user_ids).exists()
            or GiftCard.objects.filter(redeemed_by__in=user_ids).exists(),
            "A known demo user is connected to a gift card",
        )
        stop_if(
            ReviewVote.objects.filter(user__in=user_ids).exists()
            or ReviewVote.objects.filter(review__user__in=user_ids).exists(),
            "A review vote is connected to a known demo user or review",
        )
        stop_if(
            TableBooking.objects.filter(user__in=user_ids).exists(),
            "A known demo user has a table booking",
        )
        stop_if(
            Membership.objects.filter(user__in=user_ids).exists()
            or MealPlanSubscription.objects.filter(user__in=user_ids).exists(),
            "A known demo user has a membership or meal subscription",
        )
        stop_if(
            Cart.objects.filter(user__in=user_ids).exclude(restaurant__in=restaurant_ids).exists(),
            "A known demo user has a cart at a non-seeded restaurant",
        )
        stop_if(
            Favorite.objects.filter(user__in=user_ids).exclude(restaurant__in=restaurant_ids).exists(),
            "A known demo user has a favorite at a non-seeded restaurant",
        )

        report = [
            ("demo users", User.objects.filter(pk__in=user_ids).count()),
            ("seeded restaurants", Restaurant.objects.filter(pk__in=restaurant_ids).count()),
            ("seeded coupons", Coupon.objects.filter(pk__in=coupon_ids).count()),
            ("seeded offers", Offer.objects.filter(pk__in=[o.pk for o in offers]).count()),
            ("seeded collections", DishCollection.objects.filter(
                pk__in=[c.pk for c in collections]).count()),
            ("seeded membership plans", MembershipPlan.objects.filter(
                pk__in=[p.pk for p in plans]).count()),
            ("seeded meal plans", MealPlan.objects.filter(
                pk__in=[p.pk for p in meal_plans]).count()),
            ("seeded demo orders", Order.objects.filter(user__in=user_ids).count()),
        ]
        self.stdout.write(self.style.WARNING(
            "DRY RUN — no rows deleted" if not options["apply"] else "APPLYING targeted cleanup"
        ))
        for label, count in report:
            self.stdout.write(f"  {label}: {count}")
        if not options["apply"]:
            self.stdout.write("Review the report, then run: python manage.py remove_seed_demo --apply")
            return

        with transaction.atomic():
            # Demo orders/reviews are removed before their restaurants because
            # Order.restaurant is PROTECT.  Real-user relations were checked above.
            Order.objects.filter(user__in=user_ids).delete()
            Review.objects.filter(user__in=user_ids).delete()
            Coupon.objects.filter(pk__in=coupon_ids).delete()
            Offer.objects.filter(pk__in=[o.pk for o in offers]).delete()
            DishCollection.objects.filter(pk__in=[c.pk for c in collections]).delete()
            Restaurant.objects.filter(pk__in=restaurant_ids).delete()
            User.objects.filter(pk__in=user_ids).delete()

            # A cuisine needed by a real restaurant is retained, even though it
            # also appeared in the development seed list.
            Cuisine.objects.filter(name__in=cuisine_names, restaurants__isnull=True).delete()
            MembershipPlan.objects.filter(pk__in=[p.pk for p in plans]).delete()
            MealPlan.objects.filter(pk__in=[p.pk for p in meal_plans]).delete()
            if expected_users:
                OTP.objects.filter(phone__in=expected_users).delete()
            if demo_emails:
                EmailOTP.objects.filter(email__in=demo_emails).delete()

        remaining_users = User.objects.filter(phone__in=expected_users).count()
        remaining_restaurants = Restaurant.objects.filter(slug__in=expected_slugs).count()
        self.stdout.write(self.style.SUCCESS(
            f"Targeted cleanup complete. Remaining known demo users={remaining_users}, "
            f"seeded restaurant slugs={remaining_restaurants}."
        ))
        if remaining_users or remaining_restaurants:
            raise CommandError("Some known records remain; review them in Django admin.")
