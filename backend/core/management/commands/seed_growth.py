"""Seed the growth surfaces: Gold, meal plans, dish rails, dining, gift cards.

Local development utility only; production content is managed in Django admin.
"""
import shutil
from datetime import date, timedelta
from decimal import Decimal
from pathlib import Path

from django.conf import settings
from django.core.management.base import BaseCommand
from django.utils import timezone

from growth.models import (
    DishCollection,
    GiftCard,
    MealPlan,
    MembershipPlan,
)
from promotions.models import Coupon, Offer
from restaurants.models import Cuisine, MenuItem, Restaurant


class Command(BaseCommand):
    help = "Seed membership plans, meal plans, dish collections and growth offers."

    def handle(self, *args, **options):
        self.stdout.write(self.style.MIGRATE_HEADING("Membership plans"))
        plans = [
            {
                "code": "gold-3m", "tier": MembershipPlan.Tier.GOLD,
                "name": "Zomato Gold · 3 months", "price": Decimal("99"),
                "duration_days": 90,
                "tagline": "Free delivery above ₹99, 30% extra off at partners",
            },
            {
                "code": "gold-12m", "tier": MembershipPlan.Tier.GOLD,
                "name": "Zomato Gold · 12 months", "price": Decimal("999"),
                "duration_days": 365,
                "tagline": "Best value — works out to ₹83 a month",
            },
            {
                "code": "silver-3m", "tier": MembershipPlan.Tier.SILVER,
                "name": "Silver · 3 months", "price": Decimal("49"),
                "duration_days": 90,
                "tagline": "Free delivery above ₹199 on everyday orders",
            },
        ]
        for spec in plans:
            defaults = dict(
                name=spec["name"], tier=spec["tier"], tagline=spec["tagline"],
                price=spec["price"], duration_days=spec["duration_days"],
                free_delivery_above=Decimal("99") if spec["tier"] == MembershipPlan.Tier.GOLD else Decimal("199"),
                partner_discount_percent=Decimal("30") if spec["tier"] == MembershipPlan.Tier.GOLD else Decimal("10"),
                partner_discount_cap=Decimal("150") if spec["tier"] == MembershipPlan.Tier.GOLD else Decimal("60"),
                priority_delivery=spec["tier"] == MembershipPlan.Tier.GOLD,
                surge_waived=spec["tier"] == MembershipPlan.Tier.GOLD,
                no_delay_guarantee=spec["tier"] == MembershipPlan.Tier.GOLD,
                benefits=[
                    "Free delivery on orders above ₹99" if spec["tier"] == MembershipPlan.Tier.GOLD
                    else "Free delivery on orders above ₹199",
                    "Up to 30% extra off at 20,000+ partner restaurants"
                    if spec["tier"] == MembershipPlan.Tier.GOLD else "10% partner discount",
                    "Priority preparation & delivery at peak hours",
                    "Rain & surge fees waived",
                    "No-delay guarantee with instant credits",
                ],
                badge_color="#C8A246" if spec["tier"] == MembershipPlan.Tier.GOLD else "#9AA5B1",
                is_active=True,
            )
            obj, created = MembershipPlan.objects.update_or_create(code=spec["code"], defaults=defaults)
            self.stdout.write(f"  {'+' if created else '='} {obj.name}")

        self.stdout.write(self.style.MIGRATE_HEADING("Healthy meal plans"))
        meal_plans = [
            {
                "code": "veg-5d", "name": "Lean Veg · 5 days",
                "description": "Two balanced vegetarian meals a day, chef-portioned to 1,400 kcal.",
                "days": 5, "meals_per_day": 2, "price_per_meal": Decimal("250"),
                "calories_per_day": 1400, "tags": ["high-fibre", "vegetarian", "no-refined-oil"],
            },
            {
                "code": "protein-7d", "name": "High Protein · 7 days",
                "description": "Grilled proteins, millets and greens. 110g protein a day.",
                "days": 7, "meals_per_day": 2, "price_per_meal": Decimal("320"),
                "calories_per_day": 1600, "tags": ["high-protein", "low-carb"],
            },
            {
                "code": "light-15d", "name": "Light & Early · 15 days",
                "description": "Low-calorie dinners delivered by 7 PM for 15 days.",
                "days": 15, "meals_per_day": 1, "price_per_meal": Decimal("210"),
                "calories_per_day": 600, "tags": ["low-cal", "early-dinner"],
            },
        ]
        for spec in meal_plans:
            obj, created = MealPlan.objects.update_or_create(code=spec["code"], defaults=spec)
            self.stdout.write(f"  {'+' if created else '='} {obj.name}")

        # ------------------------------------------------ health tags on dishes
        self.stdout.write(self.style.MIGRATE_HEADING("Health tags"))
        tagged = 0
        for item in MenuItem.objects.all():
            tags = []
            if item.calories and item.calories <= 350:
                tags.append("low-cal")
            if item.calories and item.calories <= 250:
                tags.append("light")
            if not item.is_veg:
                tags.append("high-protein")
            if item.is_veg and item.calories and item.calories <= 450:
                tags.append("vegetarian")
            if any(word in item.name.lower() for word in ("soup", "idli", "vada", "dosa", "dal", "rice")):
                tags.append("easy-on-stomach")
            if any(word in item.name.lower() for word in ("fried", "65", "nuggets", "fries", "roll")):
                tags.append("indulgent")
            new_tags = ",".join(dict.fromkeys(tags))
            if new_tags != item.health_tags:
                item.health_tags = new_tags
                item.save(update_fields=["health_tags"])
                tagged += 1
        self.stdout.write(f"  tagged {tagged} dishes")

        # --------------------------------------------------- table bookings on
        Restaurant.objects.filter(is_active=True).update(accepts_bookings=True)

        # ------------------------------------------------------- dish collections
        self.stdout.write(self.style.MIGRATE_HEADING("Dish collections"))
        media = Path(settings.MEDIA_ROOT)
        collections_dir = media / "collections"
        collections_dir.mkdir(parents=True, exist_ok=True)

        def pick(*names):
            return list(MenuItem.objects.filter(name__in=names))

        spirit = [
            ("biryani", "Biryani", "Slow-cooked dum biryani, 4 variants",
             ["Chicken Dum Biryani", "Mutton Dum Biryani", "Veg Dum Biryani", "Egg Biryani"]),
            ("pizza", "Pizza", "Wood-fired, cheese pulled to the edge",
             ["Margherita Pizza", "Farmhouse Pizza", "Peri Peri Chicken Pizza"]),
            ("burger", "Burgers", "Smashed patties & brioche buns",
             ["Classic Chicken Burger", "Double Down Burger", "Paneer Makhani Burger"]),
            ("chinese", "Noodles", "Wok-tossed Indo-Chinese classics",
             ["Chicken Hakka Noodles", "Paneer Chilli Garlic Noodles", "Veg Schezwan Fried Rice"]),
            ("south-indian", "Dosa & Idli", "Crisp dosas, soft idlis, hot sambar",
             ["Masala Dosa", "Rava Onion Dosa", "Paneer Cheese Dosa", "Idli Sambar (3 pcs)",
              "Medu Vada (2 pcs)"]),
            ("rolls", "Rolls & Kebabs", "Kathi rolls wrapped to order",
             ["Chicken Seekh Roll", "Paneer Tikka Roll", "Egg Double Roll",
              "Chicken Seekh Kebab", "Chicken Kebab Platter"]),
            ("desserts", "Cakes & Sweets", "Because there's always room",
             ["Chocolate Truffle Cake (500g)", "Walnut Brownie (2 pcs)", "Red Velvet Pastry",
              "Gulab Jamun (4 pcs)", "Rasmalai (2 pcs)"]),
            ("beverages", "Shakes & Cis", "Cold coffee, thick shakes, kadak cis",
             ["Cold Coffee", "Oreo Thick Shake", "Chocolate Brownie Shake", "Masala Cis",
              "Filter Coffee"]),
            ("north-indian", "Curries", "North Indian gravies & breads",
             ["Butter Chicken", "Paneer Butter Masala", "Dal Makhani", "Mutton Rogan Josh",
              "Garlic Naan"]),
        ]

        position = 0
        for slug, title, subtitle, item_names in spirit:
            source = media / "cuisines" / f"{slug if slug != 'rolls' else 'rolls'}.jpg"
            if not source.exists():
                cuisine = Cuisine.objects.filter(name__iexact=title.split(" ")[0]).first()
                if cuisine and cuisine.image:
                    source = Path(cuisine.image.path)
            target_rel = f"collections/{slug}.jpg"
            if source.exists():
                shutil.copyfile(source, collections_dir / f"{slug}.jpg")
            collection, _ = DishCollection.objects.update_or_create(
                slug=f"mind-{slug}",
                defaults=dict(
                    title=title, subtitle=subtitle, kind=DishCollection.Kind.MIND,
                    image=target_rel if source.exists() else None,
                    image_credit="Backend media library",
                    position=position,
                    is_active=True,
                ),
            )
            collection.items.set(pick(*item_names))
            position += 1
            self.stdout.write(f"  + {title} ({collection.items.count()} dishes)")

        # budget rail — real "meals under ₹250"
        budget_items = list(
            MenuItem.objects.filter(is_available=True, price__lte=settings.BUDGET_MEAL_CAP)
            .order_by("-order_count")[:12]
        )
        budget, _ = DishCollection.objects.update_or_create(
            slug="meals-under-250",
            defaults=dict(
                title="Meals under ₹250", kind=DishCollection.Kind.BUDGET,
                subtitle="Full meals that don't break the wallet",
                image="collections/budget.jpg" if (collections_dir / "budget.jpg").exists() else None,
                position=0, is_active=True,
            ),
        )
        if (media / "cuisines" / "street-food.jpg").exists():
            shutil.copyfile(media / "cuisines" / "street-food.jpg",
                            collections_dir / "budget.jpg")
            budget.image = "collections/budget.jpg"
            budget.save(update_fields=["image"])
        budget.items.set(budget_items)
        self.stdout.write(f"  + Meals under ₹250 ({budget.items.count()} dishes)")

        # healthy rail
        healthy_items = list(
            MenuItem.objects.filter(is_available=True, calories__lte=settings.HEALTHY_CALORIE_LIMIT)
            .order_by("calories")[:12]
        )
        healthy, _ = DishCollection.objects.update_or_create(
            slug="healthy-picks",
            defaults=dict(
                title="Healthy picks", kind=DishCollection.Kind.HEALTHY,
                subtitle="Under 550 kcal, cooked light",
                position=0, is_active=True,
            ),
        )
        if (media / "cuisines" / "south-indian.jpg").exists():
            shutil.copyfile(media / "cuisines" / "south-indian.jpg",
                            collections_dir / "healthy.jpg")
            healthy.image = "collections/healthy.jpg"
            healthy.save(update_fields=["image"])
        healthy.items.set(healthy_items)
        self.stdout.write(f"  + Healthy picks ({healthy.items.count()} dishes)")

        # trending rail
        trending_items = list(
            MenuItem.objects.filter(is_available=True, is_bestseller=True).order_by("-order_count")[:10]
        ) or list(MenuItem.objects.filter(is_available=True).order_by("-order_count")[:10])
        trending, _ = DishCollection.objects.update_or_create(
            slug="trending-now",
            defaults=dict(
                title="Trending in Patna", kind=DishCollection.Kind.TRENDING,
                subtitle="What everyone is ordering right now",
                position=1, is_active=True,
            ),
        )
        if (media / "cuisines" / "biryani.jpg").exists():
            shutil.copyfile(media / "cuisines" / "biryani.jpg",
                            collections_dir / "trending.jpg")
            trending.image = "collections/trending.jpg"
            trending.save(update_fields=["image"])
        trending.items.set(trending_items)
        self.stdout.write(f"  + Trending ({trending.items.count()} dishes)")

        # --------------------------------------------------------- hero banners
        self.stdout.write(self.style.MIGRATE_HEADING("Home banners"))
        coupon = Coupon.objects.filter(is_active=True).first()
        banners = [
            ("Gold at ₹99", "Free delivery above ₹99 + 30% extra off at partners",
             "offers/50-off-up-to-150.jpg", "/gold"),
            ("Meals under ₹250", "Curated budget thalis, biryanis and rolls",
             "offers/free-delivery-on-299.jpg", "/budget"),
            ("Book a table", "Dine out with up to 40% off your bill",
             "offers/biryani-nights.jpg", "/dineout"),
        ]
        for idx, (title, subtitle, image, link) in enumerate(banners):
            Offer.objects.update_or_create(
                title=title,
                defaults=dict(
                    subtitle=subtitle, image=image, placement=Offer.Placement.HOME_HERO,
                    coupon=coupon, cta_label="Explore", deep_link=link,
                    position=idx, is_active=True,
                    background_color="#1C1C1C", text_color="#FFFFFF",
                ),
            )
            self.stdout.write(f"  + {title}")
        Offer.objects.filter(placement=Offer.Placement.HOME_STRIP).update(
            placement=Offer.Placement.HOME_STRIP)

        self.stdout.write(self.style.SUCCESS("Growth surfaces seeded"))
