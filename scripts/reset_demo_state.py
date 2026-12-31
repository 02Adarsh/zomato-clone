"""Safe compatibility wrapper for the old demo-state cleanup script.

Use the Django management command directly for new deployments:
    python manage.py remove_seed_demo          # dry run
    python manage.py remove_seed_demo --apply  # targeted deletion

This wrapper deliberately does not flush or reset any database tables.
"""
import os
import sys
from pathlib import Path

import django

BASE_DIR = Path(__file__).resolve().parent.parent / "backend"
sys.path.insert(0, str(BASE_DIR))
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()

from django.core.management import call_command  # noqa: E402

call_command("remove_seed_demo", apply="--apply" in sys.argv[1:])
