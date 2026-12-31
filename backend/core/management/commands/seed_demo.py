"""Seed a believable Zomato-style marketplace: cuisines, restaurants, menus,
coupons, offers, riders, orders and reviews.

    python manage.py seed_demo --reset
"""
import random
from datetime import date, time, timedelta
from decimal import Decimal
from pathlib import Path

from django.conf import settings
from django.core.management import call_command
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone

from accounts.models import Address, Favorite, User
from delivery.models import DeliveryPartner
from notifications.services import notify
from orders.models import Order, OrderItem, OrderStatusLog
from promotions.models import Coupon, Offer
from restaurants.models import AddOn, Cuisine, ItemVariant, MenuCategory, MenuItem, Restaurant
from reviews.models import Review

random.seed(42)

PALETTE = [("#E23744", "#FF7A59"), ("#2D2D2D", "#E23744"), ("#0F4C5C", "#E36414"),
           ("#1B4332", "#74C69D"), ("#3D405B", "#E07A5F"), ("#4A148C", "#CE93D8"),
           ("#7F5539", "#DDB892"), ("#023047", "#219EBC")]

CUISINES = [
    ("North Indian", "🍛", True), ("Biryani", "🍚", True), ("Chinese", "🍜", True),
    ("Pizza", "🍕", True), ("Burger", "🍔", True), ("South Indian", "🥘", True),
    ("Street Food", "🥟", True), ("Desserts", "🍰", True), ("Beverages", "🥤", False),
    ("Mughlai", "🍢", False), ("Rolls", "🌯", True), ("Continental", "🍝", False),
]

RESTAURANTS = [
    {
        "name": "Spicy Bites", "locality": "Boring Road", "cuisines": ["North Indian", "Mughlai"],
        "veg": "both", "price": 450, "rating": 4.4, "prep": 18, "promoted": True,
        "desc": "Home-style North Indian thalis, kebabs and rich curries cooked in desi ghee.",
        "menu": {
            "Recommended": [(True, [
                ("Butter Chicken", 289, False, True, "Tandoori chicken simmered in silky tomato butter gravy"),
                ("Paneer Butter Masala", 249, True, True, "Cottage cheese cubes in creamy tomato-cashew gravy"),
                ("Garlic Naan", 55, True, False, "Tandoor-baked naan stuffed with garlic and coriander"),
            ])],
            "Kebabs & Starters": [(False, [
                ("Chicken Seekh Kebab", 219, False, False, "Minced chicken skewers with charred onion"),
                ("Tandoori Paneer Tikka", 199, True, False, "Marinated paneer, capsicum and onion from the tandoor"),
                ("Mutton Galouti Kebab", 279, False, True, "Melt-in-mouth minced mutton patties, Awadhi style"),
            ])],
            "Curries": [(False, [
                ("Dal Makhani", 189, True, False, "Black lentils slow-cooked overnight with butter"),
                ("Mutton Rogan Josh", 329, False, True, "Kashmiri mutton curry with fennel and yoghurt"),
            ])],
            "Breads & Rice": [(False, [
                ("Jeera Rice", 129, True, False, "Basmati rice tossed with cumin"),
                ("Laccha Paratha", 45, True, False, "Flaky layered whole wheat paratha"),
            ])],
        },
    },
    {
        "name": "Biryani Bhavan", "locality": "Frazer Road", "cuisines": ["Biryani", "Mughlai"],
        "veg": "both", "price": 350, "rating": 4.6, "prep": 22, "promoted": True,
        "desc": "Dum-cooked Hyderabadi biryani in sealed handis, served with mirchi ka salan.",
        "menu": {
            "Biryani": [(True, [
                ("Chicken Dum Biryani", 259, False, True, "Long grain basmati layered with marinated chicken"),
                ("Mutton Dum Biryani", 329, False, True, "Slow-cooked mutton biryani with saffron"),
                ("Veg Dum Biryani", 199, True, False, "Seasonal vegetables and basmati in dum style"),
                ("Egg Biryani", 219, False, False, "Biryani rice with two boiled eggs"),
            ])],
            "Sides": [(False, [
                ("Mirchi Ka Salan", 69, True, False, "Peanut and sesame chilli curry"),
                ("Chicken 65", 189, False, False, "Spicy deep fried chicken, Chettinad spiced"),
            ])],
            "Desserts": [(False, [
                ("Double Ka Meetha", 99, True, False, "Fried bread pudding with saffron milk"),
            ])],
        },
    },
    {
        "name": "Dragon Wok", "locality": "Kankarbagh", "cuisines": ["Chinese", "Street Food"],
        "veg": "both", "price": 300, "rating": 4.1, "prep": 16, "promoted": False,
        "desc": "Indo-Chinese done right — wok-tossed noodles, chilli starters and hot pots.",
        "menu": {
            "Starters": [(True, [
                ("Chilli Paneer Dry", 179, True, True, "Crispy paneer tossed with peppers and soy"),
                ("Chicken Momos (Steamed)", 129, False, True, "Eight juicy chicken dumplings with schezwan chutney"),
                ("Veg Spring Roll", 119, True, False, "Crisp rolls stuffed with cabbage and carrot"),
            ])],
            "Noodles & Rice": [(False, [
                ("Chicken Hakka Noodles", 169, False, False, "Wok-tossed noodles with chicken and scallions"),
                ("Veg Schezwan Fried Rice", 149, True, False, "Spicy fried rice with crunchy vegetables"),
                ("Paneer Chilli Garlic Noodles", 179, True, False, "Noodles tossed in chilli garlic sauce"),
            ])],
            "Soups": [(False, [
                ("Hot & Sour Chicken Soup", 109, False, False, "Peppery soup with shredded chicken"),
            ])],
        },
    },
    {
        "name": "Napoli Pizzeria", "locality": "Patliputra Colony", "cuisines": ["Pizza", "Continental"],
        "veg": "both", "price": 600, "rating": 4.3, "prep": 25, "promoted": True,
        "desc": "Stone-baked sourdough pizzas, creamy pastas and garlic breadsticks.",
        "menu": {
            "Pizzas": [(True, [
                ("Margherita Pizza", 259, True, True, "San Marzano tomato, fresh mozzarella, basil"),
                ("Peri Peri Chicken Pizza", 399, False, True, "Peri peri chicken, jalapeno, red onion"),
                ("Farmhouse Pizza", 349, True, False, "Capsicum, corn, onion, mushroom and olives"),
            ])],
            "Pasta": [(False, [
                ("Alfredo Penne", 289, True, False, "Penne in creamy parmesan sauce"),
                ("Arrabbiata Pasta", 269, True, False, "Spicy tomato basil sauce"),
            ])],
            "Sides & Drinks": [(False, [
                ("Cheesy Garlic Bread", 149, True, True, "Baguette with garlic butter and mozzarella"),
                ("Cold Coffee", 129, True, False, "Thick cold coffee with ice cream"),
            ])],
        },
    },
    {
        "name": "Burger Bay", "locality": "Bailey Road", "cuisines": ["Burger", "Beverages"],
        "veg": "both", "price": 250, "rating": 4.0, "prep": 14, "promoted": False,
        "desc": "Smashed patty burgers, loaded fries and thick shakes.",
        "menu": {
            "Burgers": [(True, [
                ("Classic Chicken Burger", 169, False, True, "Crispy chicken patty, lettuce, mayo"),
                ("Paneer Makhani Burger", 159, True, True, "Grilled paneer with makhani sauce"),
                ("Double Down Burger", 249, False, False, "Two patties, double cheese, jalapenos"),
            ])],
            "Sides": [(False, [
                ("Peri Peri Fries", 99, True, True, "Crispy fries with peri peri dust"),
                ("Cheesy Nuggets", 129, False, False, "Six chicken nuggets with cheese dip"),
            ])],
            "Shakes": [(False, [
                ("Oreo Thick Shake", 149, True, False, "Blended oreo and vanilla ice cream"),
                ("Chocolate Brownie Shake", 169, True, False, "Brownie chunks in chocolate shake"),
            ])],
        },
    },
    {
        "name": "Udupi Express", "locality": "Gandhi Maidan", "cuisines": ["South Indian", "Beverages"],
        "veg": "veg", "price": 220, "rating": 4.5, "prep": 12, "promoted": False,
        "desc": "Crisp dosas, steaming idlis and filter coffee — all pure vegetarian.",
        "menu": {
            "Dosa": [(True, [
                ("Masala Dosa", 129, True, True, "Crisp dosa with potato masala and chutneys"),
                ("Paneer Cheese Dosa", 179, True, False, "Dosa loaded with paneer and cheese"),
                ("Rava Onion Dosa", 149, True, False, "Semolina dosa with onion and green chilli"),
            ])],
            "Idli & Vada": [(False, [
                ("Idli Sambar (3 pcs)", 89, True, True, "Steamed rice cakes with sambar"),
                ("Medu Vada (2 pcs)", 79, True, False, "Crisp lentil doughnuts"),
            ])],
            "Beverages": [(False, [
                ("Filter Coffee", 49, True, False, "Strong South Indian filter coffee"),
                ("Masala Cis", 39, True, False, "Ginger cardamom tea"),
            ])],
        },
    },
    {
        "name": "Lucknowi Rolls", "locality": "Rajendra Nagar", "cuisines": ["Rolls", "Mughlai"],
        "veg": "both", "price": 200, "rating": 4.2, "prep": 15, "promoted": False,
        "desc": "Flaky paratha rolls stuffed with seekh kebab, egg and chutneys.",
        "menu": {
            "Rolls": [(True, [
                ("Chicken Seekh Roll", 139, False, True, "Seekh kebab wrapped in egg paratha"),
                ("Paneer Tikka Roll", 129, True, True, "Charred paneer with mint chutney"),
                ("Egg Double Roll", 119, False, False, "Double egg paratha roll with onion"),
            ])],
            "Platters": [(False, [
                ("Chicken Kebab Platter", 289, False, False, "Seekh, tikka and malai kebab with rumali roti"),
            ])],
        },
    },
    {
        "name": "Sweet Cravings", "locality": "Danapur", "cuisines": ["Desserts", "Beverages"],
        "veg": "veg", "price": 300, "rating": 4.7, "prep": 10, "promoted": True,
        "desc": "Cakes, brownies and Indian mitis for every celebration.",
        "menu": {
            "Cakes & Brownies": [(True, [
                ("Chocolate Truffle Cake (500g)", 549, True, True, "Rich dark chocolate ganache cake"),
                ("Walnut Brownie (2 pcs)", 149, True, True, "Fudgy brownies with walnuts"),
                ("Red Velvet Pastry", 129, True, False, "Cream cheese frosted red velvet slice"),
            ])],
            "Indian Sweets": [(False, [
                ("Gulab Jamun (4 pcs)", 119, True, False, "Warm khoya dumplings in sugar syrup"),
                ("Rasmalai (2 pcs)", 139, True, False, "Cottage cheese discs in saffron milk"),
            ])],
        },
    },
    {
        "name": "Kebab Junction", "locality": "Station Road", "cuisines": ["Mughlai", "Rolls"],
        "veg": "non_veg", "price": 400, "rating": 4.2, "prep": 20, "promoted": True,
        "desc": "Charcoal-grilled kebabs, tikkas and rumali rolls straight off the sigri.",
        "menu": {
            "Recommended": [(True, [
                ("Chicken Seekh Kebab", 229, False, True, "Juicy minced chicken skewers, smoky and spiced"),
                ("Mutton Galouti Kebab", 289, False, True, "Awadhi mutton patties that melt in the mouth"),
                ("Chicken Tikka", 249, False, False, "Yoghurt-marinated chicken tikka from the tandoor"),
            ])],
            "Rolls": [(False, [
                ("Chicken Rumali Roll", 149, False, False, "Chicken tikka wrapped in a thin rumali roti"),
                ("Mutton Seekh Roll", 189, False, False, "Seekh kebab roll with onions and chutney"),
            ])],
        },
    },
    {
        "name": "Crispy Chicken Co.", "locality": "Kankarbagh", "cuisines": ["Burger", "Continental"],
        "veg": "non_veg", "price": 320, "rating": 4.0, "prep": 16, "promoted": True,
        "desc": "Buttermilk-fried chicken buckets, spicy wings and loaded chicken burgers.",
        "menu": {
            "Recommended": [(True, [
                ("Crispy Chicken Bucket", 399, False, True, "Eight pieces of buttermilk-fried chicken"),
                ("Spicy Chicken Wings", 219, False, True, "Hot honey chilli wings tossed to order"),
                ("Chicken Zinger Burger", 179, False, False, "Crunchy chicken fillet, cheese and mayo"),
            ])],
            "Sides": [(False, [
                ("Peri Peri Fries", 119, True, False, "Fries tossed in peri peri masala"),
                ("Chicken Popcorn", 149, False, False, "Bite-sized crispy chicken popcorn"),
            ])],
        },
    },
]

COUPONS = [
    ("WELCOME50", "50% off your first order", "percent", 50, 150, 199, True, "#E23744"),
    ("FLAT100", "Flat ₹100 off on ₹499", "flat", 100, None, 499, False, "#2D2D2D"),
    ("FREEDEL", "Free delivery on ₹299", "free_delivery", 0, None, 299, False, "#0F4C5C"),
    ("BIRYANI20", "20% off on biryani", "percent", 20, 120, 249, False, "#7F5539"),
]

REVIEW_TEXT = [
    (5, "Food was piping hot and packaging was spotless. Will order again!"),
    (5, "Delivery was super quick, and the portions are generous. Loved it."),
    (4, "Taste was great, though it could have been a bit less oily."),
    (4, "Good value for money. The chutney deserves a special mention."),
    (3, "Decent food but delivery took longer than the promised time."),
    (5, "Best in Patna, hands down. The biryani aroma filled the whole room."),
    (4, "Consistent quality every single time. My go-to place."),
    (2, "Order arrived cold. Restaurant was polite but the food suffered."),
]


def _gradient_card(path, title, subtitle, emoji, colors, size=(900, 600)):
    """Generate clean, abstract cover art locally so the demo needs no internet.

    Text is intentionally *not* baked in — the app renders names itself.
    """
    from PIL import Image, ImageDraw

    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    width, height = size
    c1 = tuple(int(colors[0][i:i + 2], 16) for i in (1, 3, 5))
    c2 = tuple(int(colors[1][i:i + 2], 16) for i in (1, 3, 5))

    img = Image.new("RGB", (width, height), c1)
    draw = ImageDraw.Draw(img)
    for y in range(height):
        f = y / max(1, height - 1)
        draw.line([(0, y), (width, y)],
                  fill=tuple(int(c1[i] + (c2[i] - c1[i]) * f) for i in range(3)))

    # soft overlapping "plate" circles for a food-photo feel
    for radius, alpha, cx, cy in [
        (int(height * 0.62), 26, int(width * 0.72), int(height * 0.62)),
        (int(height * 0.42), 22, int(width * 0.26), int(height * 0.30)),
        (int(height * 0.26), 30, int(width * 0.46), int(height * 0.78)),
    ]:
        overlay = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        odraw = ImageDraw.Draw(overlay)
        odraw.ellipse(
            [cx - radius, cy - radius, cx + radius, cy + radius],
            fill=(255, 255, 255, alpha),
        )
        img = Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")

    # subtle diagonal accents
    draw = ImageDraw.Draw(img)
    for x in range(-height, width, 46):
        draw.line([(x, height), (x + height, 0)], fill=(255, 255, 255, 12), width=1)

    img.save(path, "JPEG", quality=88)
    return path


class Command(BaseCommand):
    help = "Populate the database with demo data for the Zomato clone"

    def add_arguments(self, parser):
        parser.add_argument("--reset", action="store_true", help="Delete existing demo data first")
        parser.add_argument("--no-images", action="store_true", help="Skip image generation")

    @transaction.atomic
    def handle(self, *args, **options):
        if not settings.DEBUG or settings.EMAIL_ONLY_AUTH:
            raise CommandError(
                "Demo seeding is disabled in production/email-only mode. "
                "Use the Django admin to add real content."
            )
        if options["reset"]:
            # Never use a blanket flush/reset here: it would delete real users,
            # orders and restaurants.  The cleanup command only targets the
            # exact records written by this development seeder.
            self.stdout.write("Removing only records created by the development seeder…")
            call_command("remove_seed_demo", apply=True, verbosity=options.get("verbosity", 1))

        media = Path(settings.MEDIA_ROOT)
        make_images = not options["no_images"]

        # ---------------------------------------------------------- cuisines
        cuisine_map = {}
        for name, emoji, popular in CUISINES:
            cuisine, _ = Cuisine.objects.get_or_create(
                name=name, defaults={"emoji": emoji, "is_popular": popular}
            )
            cuisine_map[name] = cuisine

        # ------------------------------------------------------- demo people
        customer, created = User.objects.get_or_create(
            phone="9999999999",
            defaults={"name": "Aarav Sharma", "email": "aarav@example.com",
                      "role": "customer", "is_phone_verified": True},
        )
        customer.set_unusable_password()
        customer.wallet_balance = Decimal("250.00")
        customer.save()

        reviewer_pool = []
        for i, name in enumerate(["Priya Verma", "Rahul Gupta", "Sneha Jha", "Vikram Ranjan",
                                  "Anjali Kumari", "Manish Tiwari", "Kavita Sinha", "Rohit Anand"], start=1):
            reviewer, _ = User.objects.get_or_create(
                phone=f"970000000{i}",
                defaults={"name": name, "role": "customer", "is_phone_verified": True},
            )
            reviewer.set_unusable_password()
            reviewer.save()
            reviewer_pool.append(reviewer)

        rider_users = []
        for i, name in enumerate(["Ravi Kumar", "Suresh Yadav", "Imran Ali", "Deepak Singh"], start=1):
            user, _ = User.objects.get_or_create(
                phone=f"900000000{i}",
                defaults={"name": name, "role": "delivery", "is_phone_verified": True},
            )
            user.set_unusable_password()
            user.save()
            partner, _ = DeliveryPartner.objects.get_or_create(
                user=user,
                defaults={"vehicle_type": "bike", "vehicle_number": f"BR01 AB 10{i}{i}",
                          "city": "Patna", "is_verified": True,
                          "rating": Decimal(str(4.2 + i / 10)),
                          "current_latitude": Decimal("25.609300"),
                          "current_longitude": Decimal("85.123500")},
            )
            rider_users.append(partner)

        # ------------------------------------------------------ restaurants
        created_restaurants = []
        for index, spec in enumerate(RESTAURANTS):
            colors = PALETTE[index % len(PALETTE)]
            owner_phone = f"88000000{index:02d}"
            owner, _ = User.objects.get_or_create(
                phone=owner_phone,
                defaults={"name": f"{spec['name']} Owner", "role": "restaurant",
                          "is_phone_verified": True},
            )
            owner.set_unusable_password()
            owner.save()

            restaurant, _ = Restaurant.objects.get_or_create(
                name=spec["name"],
                defaults={
                    "owner": owner,
                    "description": spec["desc"],
                    "veg_type": spec["veg"],
                    "locality": spec["locality"],
                    "city": "Patna",
                    "state": "Bihar",
                    "pincode": f"8000{index + 10}",
                    "latitude": Decimal(str(25.60 + index * 0.012)),
                    "longitude": Decimal(str(85.10 + index * 0.014)),
                    "price_for_two": Decimal(str(spec["price"])),
                    "delivery_fee": Decimal(str(random.choice([19, 25, 29, 35, 0]))),
                    "min_order": Decimal(str(random.choice([99, 149, 199]))),
                    "packaging_charge": Decimal(str(random.choice([15, 20, 25]))),
                    "avg_prep_minutes": spec["prep"],
                    "rating": Decimal(str(spec["rating"])),
                    "rating_count": random.randint(120, 3400),
                    "order_count": random.randint(400, 9000),
                    "is_promoted": spec["promoted"],
                    "is_open": True,
                    # delivery kitchens run late; overnight window keeps the demo open 24x7-ish
                    "opening_time": time(8, 0),
                    "closing_time": time(2, 0),
                    "cover_image_url": "",
                },
            )
            for cuisine_name in spec["cuisines"]:
                restaurant.cuisines.add(cuisine_map[cuisine_name])

            if make_images and not restaurant.cover_image:
                path = _gradient_card(
                    media / "restaurants" / f"{restaurant.slug}.jpg",
                    spec["name"], f"{spec['cuisines'][0]} · {spec['locality']}", "🍽️", colors,
                )
                restaurant.cover_image.name = f"restaurants/{path.name}"
                restaurant.save(update_fields=["cover_image"])

            created_restaurants.append(restaurant)

            for cat_position, (cat_name, [(is_recommended, items)]) in enumerate(spec["menu"].items()):
                category, _ = MenuCategory.objects.get_or_create(
                    restaurant=restaurant, name=cat_name,
                    defaults={"position": cat_position},
                )
                for item_position, (name, price, is_veg, bestseller, description) in enumerate(items):
                    item, _ = MenuItem.objects.get_or_create(
                        restaurant=restaurant, name=name,
                        defaults={
                            "category": category,
                            "description": description,
                            "price": Decimal(str(price)),
                            "mrp": Decimal(str(round(price * 1.2))) if random.random() > 0.6 else None,
                            "is_veg": is_veg,
                            "is_bestseller": bestseller,
                            "is_recommended": is_recommended and item_position == 0,
                            "serves": random.choice(["Serves 1", "Serves 2", "Serves 2-3"]),
                            "calories": random.randint(180, 750),
                            "spice_level": random.choice([1, 1, 2, 2, 3]),
                            "prep_minutes": random.randint(10, 25),
                            "order_count": random.randint(20, 1800),
                            "position": item_position,
                        },
                    )
                    if make_images and not item.image:
                        path = _gradient_card(
                            media / "menu" / f"{restaurant.slug}-{item.id}.jpg",
                            name, f"₹{price}", "🍲", colors[::-1], size=(600, 400),
                        )
                        item.image.name = f"menu/{path.name}"
                        item.save(update_fields=["image"])

                    # variants for portioned dishes
                    if any(word in name.lower() for word in ["biryani", "thali", "platter"]):
                        ItemVariant.objects.get_or_create(
                            menu_item=item, name="Half",
                            defaults={"price": Decimal(str(round(price * 0.65)))},
                        )
                        ItemVariant.objects.get_or_create(
                            menu_item=item, name="Full",
                            defaults={"price": Decimal(str(price)), "is_default": True},
                        )
                    AddOn.objects.get_or_create(
                        menu_item=item, name="Extra Raita", defaults={"price": Decimal("40")}
                    )
                    AddOn.objects.get_or_create(
                        menu_item=item, name="Soft Drink (300ml)",
                        defaults={"price": Decimal("60"), "is_veg": True},
                    )

        # ----------------------------------------------------------- coupons
        now = timezone.now()
        for code, title, dtype, value, max_discount, min_order, first_only, color in COUPONS:
            coupon, _ = Coupon.objects.get_or_create(
                code=code,
                defaults={
                    "title": title,
                    "description": title,
                    "discount_type": dtype,
                    "value": Decimal(str(value)),
                    "max_discount": Decimal(str(max_discount)) if max_discount else None,
                    "min_order": Decimal(str(min_order)),
                    "first_order_only": first_only,
                    "banner_color": color,
                    "valid_from": now - timedelta(days=1),
                    "valid_to": now + timedelta(days=60),
                    "usage_limit": 5000,
                    "per_user_limit": 3,
                },
            )
            if code == "BIRYANI20":
                coupon.restaurant = created_restaurants[1]
                coupon.save()

        # ------------------------------------- one live offer per restaurant
        # Zomato shows a deal chip on every home card; keep that feel with real
        # per-restaurant coupons (the API exposes them as `offer_text`).
        deal_specs = [
            ("flat", 105, None, 349),
            ("percent", 50, 150, 199),
            ("flat", 125, None, 449),
            ("percent", 55, 130, 249),
            ("percent", 40, 80, 149),
            ("flat", 95, None, 349),
            ("percent", 60, 120, 199),
            ("flat", 75, None, 149),
        ]
        for index, restaurant in enumerate(created_restaurants):
            dtype, value, cap, min_order = deal_specs[index % len(deal_specs)]
            Coupon.objects.get_or_create(
                code=f"DEAL{restaurant.id}",
                defaults={
                    "title": "Best offer on this restaurant",
                    "description": "Auto-generated home feed deal",
                    "discount_type": dtype,
                    "value": Decimal(str(value)),
                    "max_discount": Decimal(str(cap)) if cap else None,
                    "min_order": Decimal(str(min_order)),
                    "restaurant": restaurant,
                    "banner_color": "#E23744",
                    "valid_from": now - timedelta(days=1),
                    "valid_to": now + timedelta(days=90),
                    "usage_limit": 5000,
                    "per_user_limit": 5,
                },
            )

        # ------------------------------------------------------------ offers
        hero_offers = [
            ("50% OFF up to ₹150", "On your first order — code WELCOME50", "home_hero", "WELCOME50", "#E23744"),
            ("Free delivery on ₹299+", "No coupon needed on selected restaurants", "home_strip", "FREEDEL", "#0F4C5C"),
            ("Biryani nights", "20% off every biryani order after 7 PM", "home_hero", "BIRYANI20", "#7F5539"),
        ]
        for position, (title, subtitle, placement, code, color) in enumerate(hero_offers):
            Offer.objects.get_or_create(
                title=title,
                defaults={
                    "subtitle": subtitle,
                    "placement": placement,
                    "background_color": color,
                    "coupon": Coupon.objects.filter(code=code).first(),
                    "cta_label": "Order now",
                    "deep_link": "/restaurants",
                    "position": position,
                },
            )

        # ---------------------------------------------------------- addresses
        address, _ = Address.objects.get_or_create(
            user=customer, label="home",
            defaults={
                "receiver_name": "Aarav Sharma", "receiver_phone": "9999999999",
                "line1": "Flat 402, Krishna Apartment", "line2": "Near Boring Road Crossing",
                "city": "Patna", "state": "Bihar", "pincode": "800001",
                "latitude": Decimal("25.618900"), "longitude": Decimal("85.117200"),
                "is_default": True,
            },
        )
        Address.objects.get_or_create(
            user=customer, label="work",
            defaults={
                "receiver_name": "Aarav Sharma", "receiver_phone": "9999999999",
                "line1": "3rd Floor, Biscomaun Tower", "line2": "Gandhi Maidan",
                "city": "Patna", "state": "Bihar", "pincode": "800001",
                "latitude": Decimal("25.610600"), "longitude": Decimal("85.141500"),
            },
        )

        # -------------------------------------------------- reviews + history
        for restaurant in created_restaurants:
            chosen = random.sample(reviewer_pool, k=random.randint(2, 5))
            for reviewer in chosen:
                stars, text = random.choice(REVIEW_TEXT)
                Review.objects.create(
                    user=reviewer, restaurant=restaurant, rating=stars, comment=text,
                    delivery_rating=min(5, stars + random.choice([0, 0, 1])),
                    is_verified_order=random.choice([True, True, False]),
                )

        history_specs = [
            (created_restaurants[1], -6, "delivered", "cod"),
            (created_restaurants[0], -3, "delivered", "upi"),
            (created_restaurants[3], -1, "delivered", "card"),
        ]
        for restaurant, days_ago, status, method in history_specs:
            items = list(restaurant.menu_items.all()[:2])
            if not items:
                continue
            subtotal = sum(i.price for i in items)
            order = Order.objects.create(
                user=customer, restaurant=restaurant, address=address,
                delivery_name=customer.name, delivery_phone=customer.phone,
                delivery_address=address.full_address,
                delivery_latitude=address.latitude, delivery_longitude=address.longitude,
                status=status, payment_method=method, payment_status="paid",
                subtotal=subtotal, delivery_fee=restaurant.delivery_fee,
                packaging_charge=restaurant.packaging_charge,
                tax_amount=(subtotal * Decimal("0.05")).quantize(Decimal("0.01")),
                platform_fee=Decimal("5"), total=subtotal + restaurant.delivery_fee
                + restaurant.packaging_charge + Decimal("5"),
                placed_at=timezone.now() + timedelta(days=days_ago),
                delivered_at=timezone.now() + timedelta(days=days_ago, minutes=38),
                eta_minutes=35, rider=rider_users[0],
            )
            for item in items:
                OrderItem.objects.create(
                    order=order, menu_item=item, name=item.name, unit_price=item.price,
                    quantity=1, total=item.price, is_veg=item.is_veg,
                )
            for step in ["placed", "accepted", "preparing", "ready", "picked_up",
                         "out_for_delivery", "delivered"]:
                OrderStatusLog.objects.create(
                    order=order, status=step,
                    created_at=order.placed_at + timedelta(minutes=5 * len(step)),
                )

        # one live order so tracking has something to show
        live_restaurant = created_restaurants[0]
        live_items = list(live_restaurant.menu_items.all()[:2])
        if live_items:
            live_order = Order.objects.create(
                user=customer, restaurant=live_restaurant, address=address,
                delivery_name=customer.name, delivery_phone=customer.phone,
                delivery_address=address.full_address,
                delivery_latitude=address.latitude, delivery_longitude=address.longitude,
                status="out_for_delivery", payment_method="cod",
                subtotal=sum(i.price for i in live_items),
                delivery_fee=live_restaurant.delivery_fee,
                packaging_charge=live_restaurant.packaging_charge,
                tax_amount=Decimal("27.00"), platform_fee=Decimal("5"),
                total=sum(i.price for i in live_items) + live_restaurant.delivery_fee
                + live_restaurant.packaging_charge + Decimal("32"),
                eta_minutes=32, rider=rider_users[1], delivery_otp="1234",
            )
            for item in live_items:
                OrderItem.objects.create(
                    order=live_order, menu_item=item, name=item.name,
                    unit_price=item.price, quantity=1, total=item.price, is_veg=item.is_veg,
                )
            for step in ["placed", "accepted", "preparing", "ready", "picked_up", "out_for_delivery"]:
                OrderStatusLog.objects.create(order=live_order, status=step)
            notify(customer, "Your order is on the way 🛵",
                   f"{rider_users[1].user.name} picked up your order from {live_restaurant.name}.",
                   {"order_id": live_order.id, "type": "delivery"})

        Favorite.objects.get_or_create(user=customer, restaurant=created_restaurants[1])

        # Development-only admin record. It has no shared/password login;
        # create the real production administrator with `createsuperuser`.
        if not User.objects.filter(phone="7000000000").exists():
            admin = User.objects.create_user(
                phone="7000000000", name="Platform Admin",
                email="admin@zomatoclone.dev", password=None,
            )
            admin.role = "admin"
            admin.is_staff = True
            admin.is_superuser = True
            admin.is_phone_verified = True
            admin.save(update_fields=["role", "is_staff", "is_superuser", "is_phone_verified"])
            self.stdout.write(self.style.SUCCESS("Development admin created without a shared password"))

        self.stdout.write(self.style.SUCCESS(
            f"Seed complete → {Restaurant.objects.count()} restaurants, "
            f"{MenuItem.objects.count()} menu items, {Coupon.objects.count()} coupons, "
            f"{Order.objects.count()} orders, {DeliveryPartner.objects.count()} riders."
        ))
        self.stdout.write("Development data only; no shared passwords. Use email OTP for new accounts.")
