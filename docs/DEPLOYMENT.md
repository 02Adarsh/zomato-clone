# Deployment Guide

## 0. Pre-flight checklist

- [ ] `DEBUG=False`, fresh 50+ char `SECRET_KEY`, `ALLOWED_HOSTS` set to your domains
- [ ] PostgreSQL (not SQLite), daily backups + PITR
- [ ] `OTP_DEBUG_RETURN=False`, `EMAIL_ONLY_AUTH=1`, and real Brevo SMTP credentials
- [ ] Razorpay/Stripe keys + webhook secret configured
- [ ] FCM server key for push notifications
- [ ] Media in object storage (S3/R2) — local disk does not survive container restarts
- [ ] HTTPS everywhere; HSTS; secure cookies; rate limits at the edge
- [ ] `python manage.py createsuperuser` for the admin console
- [ ] Logging/metrics (Sentry, structured logs), uptime check on `/api/v1/health/`

---

## 1. Docker Compose (fastest path)

```bash
docker compose up --build
# Postgres 16 + gunicorn on :8000; migrates without seeding
```

The compose file does not seed a database. Use Django admin for real content; for an
old development seed, run `python manage.py remove_seed_demo` (dry-run first), never
`flush` on production.

## 2. Manual VPS deployment

```bash
# system deps
sudo apt install python3-venv python3-dev libpq-dev nginx postgresql

# backend
git clone <your-repo> /srv/zomato && cd /srv/zomato/backend
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env && nano .env             # set SECRET_KEY, DB_*, DEBUG=False
python manage.py migrate
python manage.py collectstatic --noinput
python manage.py createsuperuser
```

`/etc/systemd/system/zomato.service`:

```ini
[Unit]
Description=Zomato Clone API
After=network.target postgresql.service

[Service]
User=www-data
WorkingDirectory=/srv/zomato/backend
EnvironmentFile=/srv/zomato/backend/.env
ExecStart=/srv/zomato/backend/.venv/bin/gunicorn config.wsgi:application \
          --bind unix:/run/zomato.sock --workers 3 --timeout 60
Restart=always

[Install]
WantedBy=multi-user.target
```

`/etc/nginx/sites-available/zomato`:

```nginx
server {
    listen 80;
    server_name api.yourdomain.com;
    client_max_body_size 20m;

    location /static/ { alias /srv/zomato/backend/staticfiles/; expires 30d; }
    location /media/  { alias /srv/zomato/backend/media/;      expires 7d;  }

    location / {
        include proxy_params;
        proxy_pass http://unix:/run/zomato.sock;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

```bash
sudo ln -s /etc/nginx/sites-available/zomato /etc/nginx/sites-enabled/
sudo systemctl enable --now zomato && sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d api.yourdomain.com
```

## 3. Deploying the Flutter app

**Option A — web (also gives you a desktop-friendly preview)**

```bash
cd mobile
flutter build web --release --web-renderer html \
  --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1 \
  --dart-define=EMAIL_ONLY_AUTH=true
rsync -av build/web/ /var/www/zomato/
```

When the web build is served by Django (`backend/webapp/`), the app talks to the API
**same-origin** — no CORS, no mixed content, one deployable.

**Option B — Android**

```bash
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1 --dart-define=EMAIL_ONLY_AUTH=true
# upload build/app/outputs/bundle/release/app-release.aab to Play Console
```
Checklist: application id (`com.zomatoclone.*`), signing key in `android/key.properties`,
`INTERNET` permission, Play Data-Safety form, privacy policy URL.

**Option C — iOS**

```bash
cd mobile
cd ios && pod install && cd ..
flutter build ipa --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1 --dart-define=EMAIL_ONLY_AUTH=true
```
Checklist: bundle id, provisioning profile, `NSLocationWhenInUseUsageDescription` if you enable
geolocation, App Store screenshots + privacy nutrition labels.

---

## 4. Scaling notes

| Concern | Move to |
|---|---|
| Order dispatch, push fan-out, email OTP delivery | Celery + Redis (`orders/tasks.py` is already the seam) |
| Live rider positions | Django Channels/WebSocket or Firebase Realtime DB |
| Menu & restaurant caching | Redis cache on `/home/` and `/restaurants/` |
| Media | S3/R2 + CDN (set `STORAGES["default"]`) |
| Search at scale | Postgres `pg_trgm`/full-text, then OpenSearch |
| Payments | Razorpay/Stripe live keys + verified webhook configuration; mock gateway is for development only |
| Analytics | Segment/GA4 events from Flutter, warehouse exports from Postgres |

---

## 5. Go-live checklist (product)

1. Run `python manage.py remove_seed_demo` as a dry run, review it, then use `--apply`;
   onboard real restaurants via the admin/partner API. Never run `flush` on production.
2. Rebrand: app name, icon, splash, colours, domain — the Zomato trademark is not yours to ship.
3. Legal: T&Cs, privacy policy, refund policy, FSSAI/licence display for restaurants.
4. Support: help centre, refund SLA, rider escalation path.
5. Monitoring: Sentry (API + Flutter), uptime checks, Postgres slow-query alerts, payment failure alerts.
6. Marketing: referral programme is built (`referral_code`), push notifications are wired, coupons are admin-managed.
