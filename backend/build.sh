#!/usr/bin/env bash
# Render build step: install deps, collect static and migrate.
# Demo data is opt-in only; production must never seed it automatically.
set -o errexit

pip install --upgrade pip
pip install -r requirements.txt

python manage.py collectstatic --noinput
python manage.py migrate --noinput


echo "build finished"
