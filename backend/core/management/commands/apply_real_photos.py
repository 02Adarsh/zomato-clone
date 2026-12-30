"""Import real dish photographs into the catalogue.

The pipeline is deliberately offline-friendly: photographs are first collected
into ``image-search/`` (or any folder), catalogued in ``photo_map.json`` with
provenance in ``photo_sources.json``, and this command turns each of them into a
small, web-optimised JPEG inside ``backend/media/`` before pointing the model at
it.  Nothing in the Flutter client hard-codes an image: every url comes back
from the API as ``/media/<folder>/<slug>.jpg``.

Usage::

    python3 manage.py apply_real_photos            # import / refresh
    python3 manage.py apply_real_photos --reset    # wipe media folders first
    python3 manage.py apply_real_photos --dry-run  # report only
"""
from __future__ import annotations

import json
from pathlib import Path

from django.conf import settings
from django.core.files.base import ContentFile
from django.core.management.base import BaseCommand
from django.db import transaction
from django.utils.text import slugify
from PIL import Image

COMMAND_DIR = Path(__file__).resolve().parent
PHOTO_MAP = COMMAND_DIR / "photo_map.json"
PHOTO_SOURCES = COMMAND_DIR / "photo_sources.json"

# Target boxes.  Item thumbnails stay deliberately small (~20-40 KB) because the
# client renders them in compact list rows, and mobile data plans are metered.
SIZES = {
    "items": (480, 360),
    "cuisines": (300, 300),
    "restaurants": (840, 520),
    "offers": (960, 520),
}
QUALITY = {"items": 80, "cuisines": 80, "restaurants": 82, "offers": 82}
MEDIA_SUBDIR = {
    "items": "menu",
    "cuisines": "cuisines",
    "restaurants": "restaurants",
    "offers": "offers",
}


def _source_roots() -> list[Path]:
    """Folders searched for mapped photos: repo, workspace, cwd, media."""
    import os

    backend = Path(settings.BASE_DIR)
    roots = [backend, backend.parent, backend.parent.parent]
    extra = os.environ.get("CATALOGUE_PHOTO_ROOT")
    if extra:
        roots.insert(0, Path(extra))
    roots += [Path.cwd(), Path(settings.MEDIA_ROOT)]
    seen, unique = set(), []
    for root in roots:
        if root not in seen:
            seen.add(root)
            unique.append(root)
    return unique


def _find_source(rel: str) -> Path | None:
    """Resolve a mapping entry against every known photo root."""
    for root in _source_roots():
        path = root / rel
        if path.exists():
            return path
    return None


def _cover_crop(img: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Centre-crop to the target aspect ratio, then resize without over-upscaling."""
    target_w, target_h = size
    target_ratio = target_w / target_h
    width, height = img.size

    if width / height > target_ratio:
        new_w = max(1, int(height * target_ratio))
        left = (width - new_w) // 2
        img = img.crop((left, 0, left + new_w, height))
    else:
        new_h = max(1, int(width / target_ratio))
        top = (height - new_h) // 2
        img = img.crop((0, top, width, top + new_h))

    # Never blow a small original up by more than 1.6x — blurry is worse than small.
    scale = min(target_w / img.width, 1.6)
    if scale != 1:
        img = img.resize((max(1, int(img.width * scale)), max(1, int(img.height * scale))),
                         Image.LANCZOS)
    return img


class Command(BaseCommand):
    help = "Import real food photographs and point the catalogue models at them."

    def add_arguments(self, parser):
        parser.add_argument("--reset", action="store_true",
                            help="Delete the existing cuisines/menu/restaurants/offers media")
        parser.add_argument("--dry-run", action="store_true", help="Report without writing")
        parser.add_argument("--only", nargs="*", default=None,
                            choices=list(SIZES), help="Limit to these groups")

    # ------------------------------------------------------------------ helpers
    def _write_image(self, src: Path, group: str, slug: str, dry: bool) -> tuple[str, int, int]:
        size = SIZES[group]
        dest_dir = Path(settings.MEDIA_ROOT) / MEDIA_SUBDIR[group]
        dest = dest_dir / f"{slug}.jpg"
        if dry:
            with Image.open(src) as probe:
                return str(dest), min(probe.size), min(size)

        with Image.open(src) as img:
            img = img.convert("RGB")
            out = _cover_crop(img, size)
            import io

            buffer = io.BytesIO()
            out.save(buffer, format="JPEG", quality=QUALITY[group], optimize=True,
                     progressive=True)
            payload = buffer.getvalue()

        dest_dir.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(payload)
        return str(dest), out.width, out.height

    def _credit(self, rel: str) -> str:
        url = SOURCES.get(rel, "")
        if not url:
            return "Demo photo"
        host = url.split("//", 1)[-1].split("/", 1)[0].replace("www.", "")
        return f"Photo · {host}"

    # -------------------------------------------------------------------- handle
    def handle(self, *args, **options):
        global SOURCES
        mapping = json.loads(PHOTO_MAP.read_text())
        SOURCES = json.loads(PHOTO_SOURCES.read_text()) if PHOTO_SOURCES.exists() else {}

        dry = options["dry_run"]
        only = options["only"] or list(SIZES)

        if options["reset"] and not dry:
            for sub in MEDIA_SUBDIR.values():
                folder = Path(settings.MEDIA_ROOT) / sub
                if folder.exists():
                    for stale in folder.iterdir():
                        if stale.is_file():
                            stale.unlink()
            self.stdout.write(self.style.WARNING("Cleared existing catalogue media"))

        from restaurants.models import Cuisine, MenuItem, Restaurant
        from promotions.models import Offer

        report: dict[str, dict] = {}
        missing: list[str] = []
        total_bytes = 0

        # items: model field is `image`
        table_items = mapping.get("items", {})
        if "items" in only:
            self.stdout.write(self.style.MIGRATE_HEADING(f"items ({len(table_items)} mapped)"))
            for item in MenuItem.objects.all():
                rel = table_items.get(item.name)
                if not rel:
                    continue
                src = _find_source(rel)
                if not src:
                    missing.append(f"items: {item.name} -> {rel}")
                    continue
                slug = slugify(item.name)[:60]
                dest, width, height = self._write_image(src, "items", slug, dry)
                report[f"menu/{slug}.jpg"] = {
                    "model": f"item:{item.name}",
                    "source": SOURCES.get(rel, ""),
                    "width": width,
                    "height": height,
                }
                if dry:
                    continue
                with transaction.atomic():
                    item.image.name = f"menu/{slug}.jpg"
                    item.image_url = ""
                    item.image_credit = self._credit(rel)
                    item.save(update_fields=["image", "image_url", "image_credit"])

        if "cuisines" in only:
            table = mapping.get("cuisines", {})
            self.stdout.write(self.style.MIGRATE_HEADING(f"cuisines ({len(table)} mapped)"))
            for cuisine in Cuisine.objects.all():
                rel = table.get(cuisine.name)
                if not rel:
                    continue
                src = _find_source(rel)
                if not src:
                    missing.append(f"cuisines: {cuisine.name} -> {rel}")
                    continue
                slug = slugify(cuisine.name)[:60]
                dest, width, height = self._write_image(src, "cuisines", slug, dry)
                report[f"cuisines/{slug}.jpg"] = {
                    "model": f"cuisine:{cuisine.name}",
                    "source": SOURCES.get(rel, ""),
                    "width": width,
                    "height": height,
                }
                if dry:
                    continue
                with transaction.atomic():
                    cuisine.image.name = f"cuisines/{slug}.jpg"
                    cuisine.image_credit = self._credit(rel)
                    cuisine.save(update_fields=["image", "image_credit"])

        if "restaurants" in only:
            table = mapping.get("restaurants", {})
            self.stdout.write(self.style.MIGRATE_HEADING(f"restaurants ({len(table)} mapped)"))
            for restaurant in Restaurant.objects.all():
                rel = table.get(restaurant.name)
                if not rel:
                    continue
                src = _find_source(rel)
                if not src:
                    missing.append(f"restaurants: {restaurant.name} -> {rel}")
                    continue
                slug = slugify(restaurant.name)[:60]
                dest, width, height = self._write_image(src, "restaurants", slug, dry)
                report[f"restaurants/{slug}.jpg"] = {
                    "model": f"restaurant:{restaurant.name}",
                    "source": SOURCES.get(rel, ""),
                    "width": width,
                    "height": height,
                }
                if dry:
                    continue
                with transaction.atomic():
                    restaurant.cover_image.name = f"restaurants/{slug}.jpg"
                    restaurant.cover_image_url = ""
                    restaurant.image_credit = self._credit(rel)
                    restaurant.save(update_fields=["cover_image", "cover_image_url",
                                                   "image_credit"])

        if "offers" in only:
            table = mapping.get("offers", {})
            self.stdout.write(self.style.MIGRATE_HEADING(f"offers ({len(table)} mapped)"))
            for offer in Offer.objects.all():
                rel = table.get(offer.title)
                if not rel:
                    continue
                src = _find_source(rel)
                if not src:
                    missing.append(f"offers: {offer.title} -> {rel}")
                    continue
                slug = slugify(offer.title)[:60]
                dest, width, height = self._write_image(src, "offers", slug, dry)
                report[f"offers/{slug}.jpg"] = {
                    "model": f"offer:{offer.title}",
                    "source": SOURCES.get(rel, ""),
                    "width": width,
                    "height": height,
                }
                if dry:
                    continue
                with transaction.atomic():
                    offer.image.name = f"offers/{slug}.jpg"
                    offer.image_url = ""
                    offer.image_credit = self._credit(rel)
                    offer.save(update_fields=["image", "image_url", "image_credit"])

        # ------------------------------------------------------------- credits
        for rel_path, meta in report.items():
            full = Path(settings.MEDIA_ROOT) / rel_path
            if full.exists():
                meta["bytes"] = full.stat().st_size
                total_bytes += meta["bytes"]

        if not dry:
            credits_path = Path(settings.MEDIA_ROOT) / "IMAGE_CREDITS.json"
            existing = {}
            if credits_path.exists():
                try:
                    existing = json.loads(credits_path.read_text())
                except json.JSONDecodeError:
                    existing = {}
            existing.update(report)
            existing["_generated_by"] = "manage.py apply_real_photos"
            credits_path.write_text(json.dumps(existing, indent=1, ensure_ascii=False))

        self.stdout.write("")
        self.stdout.write(f"Imported {len(report)} photographs "
                          f"({total_bytes/1024:.0f} KB total, "
                          f"avg {total_bytes/max(len(report),1)/1024:.0f} KB)")
        if missing:
            self.stdout.write(self.style.ERROR(f"{len(missing)} source file(s) missing:"))
            for line in missing[:20]:
                self.stdout.write(f"  - {line}")
        self.stdout.write(self.style.SUCCESS(
            "Catalogue now serves real photographs from /media/"))
