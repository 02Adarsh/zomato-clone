"""Download real, licence-clean food photography for every catalogue image.

Sources are tried in order and each download is credited:
  1. Openverse  — CC-licensed photos (licensed for commercial use + modification)
  2. TheMealDB  — free dish photography
  3. Generated abstract art as an offline-safe last resort

    python manage.py sync_food_images              # fills anything missing
    python manage.py sync_food_images --force      # re-downloads everything
    python manage.py sync_food_images --only cuisines items
    python manage.py sync_food_images --limit 5    # quick smoke run
"""
import io
import json
import time
from pathlib import Path

from django.conf import settings
from django.core.management.base import BaseCommand

try:
    import requests
except ImportError:  # pragma: no cover
    requests = None

from PIL import Image, ImageDraw

from promotions.models import Offer
from restaurants.models import Cuisine, MenuItem, Restaurant

OPENVERSE = "https://api.openverse.org/v1/images/"
MEALDB = "https://www.themealdb.com/api/json/v1/1/search.php"

# Cuisine → search phrase that reliably returns an appetising photo.
CUISINE_QUERIES = {
    "North Indian": "north indian thali food",
    "Biryani": "hyderabadi biryani",
    "Chinese": "chinese noodles wok",
    "Pizza": "margherita pizza",
    "Burger": "cheeseburger",
    "South Indian": "masala dosa south indian",
    "Street Food": "chaat samosa street food",
    "Desserts": "gulab jamun indian sweets",
    "Beverages": "mango lassi drink",
    "Mughlai": "kebab platter grilled",
    "Rolls": "chicken kathi roll",
    "Continental": "pasta plate",
}

# Dish name → better search phrase (only where the plain name performs badly).
DISH_QUERIES = {
    "Butter Chicken": "butter chicken curry",
    "Paneer Butter Masala": "paneer butter masala",
    "Garlic Naan": "garlic naan bread",
    "Chicken Seekh Kebab": "seekh kebab",
    "Tandoori Paneer Tikka": "paneer tikka",
    "Mutton Galouti Kebab": "galouti kebab",
    "Dal Makhani": "dal makhani",
    "Mutton Rogan Josh": "rogan josh",
    "Jeera Rice": "jeera rice",
    "Laccha Paratha": "lachha paratha",
    "Chicken Dum Biryani": "chicken biryani",
    "Mutton Dum Biryani": "mutton biryani",
    "Veg Dum Biryani": "vegetable biryani",
    "Egg Biryani": "egg biryani",
    "Mirchi Ka Salan": "mirchi ka salan",
    "Chicken 65": "chicken 65",
    "Double Ka Meetha": "double ka meetha",
    "Chilli Paneer Dry": "chilli paneer",
    "Chicken Momos (Steamed)": "steamed momos",
    "Veg Spring Roll": "spring roll",
    "Chicken Hakka Noodles": "hakka noodles",
    "Veg Schezwan Fried Rice": "schezwan fried rice",
    "Paneer Chilli Garlic Noodles": "chilli garlic noodles",
    "Hot & Sour Chicken Soup": "hot and sour soup",
    "Margherita Pizza": "margherita pizza",
    "Peri Peri Chicken Pizza": "peri peri chicken pizza",
    "Farmhouse Pizza": "vegetable pizza",
    "Alfredo Penne": "penne alfredo",
    "Arrabbiata Pasta": "arrabbiata pasta",
    "Cheesy Garlic Bread": "garlic bread cheese",
    "Cold Coffee": "cold coffee glass",
    "Classic Chicken Burger": "crispy chicken burger",
    "Paneer Makhani Burger": "paneer burger",
    "Double Down Burger": "double cheeseburger",
    "Peri Peri Fries": "peri peri fries",
    "Cheesy Nuggets": "chicken nuggets",
    "Oreo Thick Shake": "oreo milkshake",
    "Chocolate Brownie Shake": "chocolate milkshake",
    "Masala Dosa": "masala dosa",
    "Paneer Cheese Dosa": "cheese dosa",
    "Rava Onion Dosa": "onion rava dosa",
    "Idli Sambar (3 pcs)": "idli sambar",
    "Medu Vada (2 pcs)": "medu vada",
    "Filter Coffee": "south indian filter coffee",
    "Masala Cis": "masala cis tea",
    "Chicken Seekh Roll": "chicken seekh roll",
    "Paneer Tikka Roll": "paneer tikka roll",
    "Egg Double Roll": "egg wrap roll",
    "Chicken Kebab Platter": "kebab platter",
    "Chocolate Truffle Cake (500g)": "chocolate truffle cake",
    "Walnut Brownie (2 pcs)": "chocolate brownie",
    "Red Velvet Pastry": "red velvet cake slice",
    "Gulab Jamun (4 pcs)": "gulab jamun",
    "Rasmalai (2 pcs)": "rasmalai",
}

RESTAURANT_QUERIES = {
    "Spicy Bites": "indian curry restaurant table",
    "Biryani Bhavan": "biryani handi rice",
    "Dragon Wok": "indo chinese food spread",
    "Napoli Pizzeria": "pizza table restaurant",
    "Burger Bay": "burgers fries table",
    "Udupi Express": "south indian breakfast spread",
    "Lucknowi Rolls": "kebab rolls plate",
    "Sweet Cravings": "desserts cakes display",
}

OFFER_QUERIES = [
    "indian thali food",
    "biryani rice bowl",
    "pizza slice close up",
    "burger fries meal",
]

SQUARE = {"cuisines", "offers"}
CREDITS_FILE = Path(settings.MEDIA_ROOT) / "IMAGE_CREDITS.json"


class Command(BaseCommand):
    help = "Download real food photography (Openverse/TheMealDB) for all catalogue images"

    def add_arguments(self, parser):
        parser.add_argument("--force", action="store_true", help="Re-download existing images")
        parser.add_argument("--only", nargs="+",
                            choices=["cuisines", "items", "restaurants", "offers"],
                            default=["cuisines", "items", "restaurants", "offers"])
        parser.add_argument("--limit", type=int, default=0, help="Max images per group")

    # ------------------------------------------------------------------ utils
    def _openverse(self, query, timeout=20):
        """Return (bytes, credit) for the best commercial-use photo, else (None, None)."""
        if requests is None:
            return None, None
        try:
            response = requests.get(
                OPENVERSE,
                params={
                    "q": query,
                    "license_type": "commercial",
                    "page_size": 8,
                    "mature": "false",
                    "filter_dead": "true",
                },
                timeout=timeout,
                headers={"User-Agent": "zomato-clone-demo/1.0 (educational project)"},
            )
            if response.status_code != 200:
                return None, None
            for result in response.json().get("results", []):
                url = result.get("url") or ""
                if not url.lower().split("?")[0].endswith((".jpg", ".jpeg", ".png")):
                    continue
                image = requests.get(url, timeout=timeout,
                                     headers={"User-Agent": "zomato-clone-demo/1.0"})
                if image.status_code != 200 or len(image.content) < 8000:
                    continue
                credit = "{creator} · {licence} · {source}".format(
                    creator=(result.get("creator") or "Unknown")[:40],
                    licence=(result.get("license") or "").upper() or "CC",
                    source="Openverse",
                )
                return image.content, credit
        except Exception as exc:  # network issues should never break a seed
            self.stdout.write(self.style.WARNING(f"   openverse failed: {exc}"))
        return None, None

    def _mealdb(self, query, timeout=20):
        if requests is None:
            return None, None
        try:
            response = requests.get(MEALDB, params={"s": query.split(" ")[0]},
                                    timeout=timeout)
            meals = (response.json() or {}).get("meals") or []
            if not meals:
                return None, None
            terms = {t for t in query.lower().replace("-", " ").split() if len(t) > 3}
            matched = next(
                (m for m in meals
                 if terms & set((m.get("strMeal") or "").lower().replace("-", " ").split())),
                None,
            )
            if not matched:
                return None, None
            thumb = matched.get("strMealThumb")
            if not thumb:
                return None, None
            image = requests.get(thumb, timeout=timeout)
            if image.status_code != 200:
                return None, None
            return image.content, f"TheMealDB · educational use · {matched.get('strMeal')}"
        except Exception:
            return None, None

    def _fallback(self, label, palette):
        """Offline-safe generated art (same look as the original seed)."""
        width, height = 800, 800 if palette.get("square") else 600
        c1, c2 = palette.get("colors", ("#E23744", "#FF7A59"))
        c1 = tuple(int(c1[i:i + 2], 16) for i in (1, 3, 5))
        c2 = tuple(int(c2[i:i + 2], 16) for i in (1, 3, 5))
        img = Image.new("RGB", (width, height), c1)
        draw = ImageDraw.Draw(img)
        for y in range(height):
            f = y / max(1, height - 1)
            draw.line([(0, y), (width, y)],
                      fill=tuple(int(c1[i] + (c2[i] - c1[i]) * f) for i in range(3)))
        draw.ellipse([width * 0.3, height * 0.3, width * 0.85, height * 0.85],
                     fill=(255, 255, 255, 24))
        buffer = io.BytesIO()
        img.save(buffer, "JPEG", quality=86)
        return buffer.getvalue(), "Generated placeholder"

    def _store(self, raw, target, size, square=False):
        """Crop to the target aspect ratio, downscale and write the JPEG."""
        image = Image.open(io.BytesIO(raw)).convert("RGB")
        width, height = image.size
        if square:
            side = min(width, height)
            image = image.crop((
                (width - side) // 2, (height - side) // 2,
                (width + side) // 2, (height + side) // 2,
            ))
        else:
            ratio = size[0] / size[1]
            if width / height > ratio:
                new_width = int(height * ratio)
                image = image.crop(((width - new_width) // 2, 0,
                                    (width + new_width) // 2, height))
            else:
                new_height = int(width / ratio)
                image = image.crop((0, (height - new_height) // 2,
                                    width, (height + new_height) // 2))
        image = image.resize(size, Image.LANCZOS)
        target.parent.mkdir(parents=True, exist_ok=True)
        image.save(target, "JPEG", quality=82, optimize=True)
        return target

    def _fetch(self, query, target, size, square, palette):
        raw, credit = self._openverse(query)
        if raw is None:
            raw, credit = self._mealdb(query)
        if raw is None:
            raw, credit = self._fallback(query, {**palette, "square": square})
            self.stdout.write(self.style.WARNING(f"   fallback art for “{query}”"))
        try:
            self._store(raw, target, size, square=square)
        except Exception as exc:
            self.stdout.write(self.style.WARNING(f"   bad image for “{query}” ({exc}), using art"))
            raw, credit = self._fallback(query, {**palette, "square": square})
            self._store(raw, target, size, square=square)
        return credit

    # ------------------------------------------------------------------ main
    def handle(self, *args, **options):
        media = Path(settings.MEDIA_ROOT)
        force = options["force"]
        groups = options["only"]
        limit = options["limit"]
        credits = json.loads(CREDITS_FILE.read_text()) if CREDITS_FILE.exists() else {}
        palette = ("#E23744", "#FF7A59")
        done = 0

        if "cuisines" in groups:
            self.stdout.write(self.style.MIGRATE_HEADING("Cuisine photos"))
            for cuisine in Cuisine.objects.all():
                if cuisine.image and not force:
                    continue
                if limit and done >= limit:
                    break
                query = CUISINE_QUERIES.get(cuisine.name, f"{cuisine.name} food")
                file = media / "cuisines" / f"{cuisine.slug or cuisine.id}.jpg"
                credit = self._fetch(query, file, (320, 320), True, {"colors": palette})
                cuisine.image.name = f"cuisines/{file.name}"
                cuisine.image_credit = credit[:255]
                cuisine.save(update_fields=["image", "image_credit"])
                credits[f"cuisines/{file.name}"] = credit
                done += 1
                self.stdout.write(f"  ✓ {cuisine.name} — {credit[:60]}")

        if "restaurants" in groups:
            self.stdout.write(self.style.MIGRATE_HEADING("Restaurant covers"))
            for restaurant in Restaurant.objects.all():
                if restaurant.cover_image and not force:
                    continue
                if limit and done >= limit:
                    break
                query = RESTAURANT_QUERIES.get(restaurant.name, f"{restaurant.name} food")
                file = media / "restaurants" / f"{restaurant.slug}.jpg"
                credit = self._fetch(query, file, (900, 600), False, {"colors": palette})
                restaurant.cover_image.name = f"restaurants/{file.name}"
                restaurant.image_credit = credit[:255]
                restaurant.save(update_fields=["cover_image", "image_credit"])
                credits[f"restaurants/{file.name}"] = credit
                done += 1
                self.stdout.write(f"  ✓ {restaurant.name} — {credit[:60]}")

        if "items" in groups:
            self.stdout.write(self.style.MIGRATE_HEADING("Dish photos"))
            for item in MenuItem.objects.all():
                if item.image and not force:
                    continue
                if limit and done >= limit:
                    break
                query = DISH_QUERIES.get(item.name, item.name)
                file = media / "menu" / f"{item.restaurant.slug}-{item.id}.jpg"
                credit = self._fetch(query, file, (600, 450), False, {"colors": palette})
                item.image.name = f"menu/{file.name}"
                item.image_credit = credit[:255]
                item.save(update_fields=["image", "image_credit"])
                credits[f"menu/{file.name}"] = credit
                done += 1
                if done % 10 == 0:
                    self.stdout.write(f"  … {done} images")
                self.stdout.write(f"  ✓ {item.name} — {credit[:52]}")

        if "offers" in groups:
            self.stdout.write(self.style.MIGRATE_HEADING("Offer banners"))
            for index, offer in enumerate(Offer.objects.all()):
                if offer.image and not force:
                    continue
                if limit and done >= limit:
                    break
                query = OFFER_QUERIES[index % len(OFFER_QUERIES)]
                file = media / "offers" / f"offer-{offer.id}.jpg"
                credit = self._fetch(query, file, (1000, 560), False, {"colors": palette})
                offer.image.name = f"offers/{file.name}"
                offer.image_credit = credit[:255]
                offer.save(update_fields=["image", "image_credit"])
                credits[f"offers/{file.name}"] = credit
                done += 1
                self.stdout.write(f"  ✓ {offer.title} — {credit[:60]}")

        CREDITS_FILE.parent.mkdir(parents=True, exist_ok=True)
        CREDITS_FILE.write_text(json.dumps(credits, indent=2, sort_keys=True))

        self.stdout.write(self.style.SUCCESS(
            f"Synced {done} image(s). Credits written to media/IMAGE_CREDITS.json"
        ))
