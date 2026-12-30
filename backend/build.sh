#!/usr/bin/env bash
# Render build step: install deps, collect static, migrate, seed the demo data.
set -o errexit

pip install --upgrade pip
pip install -r requirements.txt

python manage.py collectstatic --noinput
python manage.py migrate --noinput

if [ "${SEED_ON_DEPLOY:-1}" = "1" ]; then
  python manage.py seed_demo --no-images || true
fi

echo "build finished"
