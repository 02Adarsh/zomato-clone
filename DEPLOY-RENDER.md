# Deploy to Render + share the app with users

## 0. What you get

| URL | What it is |
|---|---|
| `https://<your-app>.onrender.com/` | Public website (landing page and phone preview) |
| `…/features/` | Full feature list |
| `…/download/` | APK download page; the button streams `backend/downloads/zomato.apk` |
| `…/download/file/` | Direct `zomato-clone.apk` download |
| `…/support/` | Email-login help and troubleshooting |
| `…/privacy/`, `…/terms/` | Legal pages |
| `…/app/` | Flutter web app; release builds use real email OTP login |
| `…/admin/` | Django admin control room |
| `…/api/v1/…` | REST API; docs at `…/api/docs/` |

On a phone the browser opens `/app/` full-screen; on a laptop it is shown inside
a 412-px phone frame. No demo accounts or shared passwords are published.

---

## 1. Push the project to GitHub

If the repository does not exist yet, create an empty private repository at
<https://github.com/new> named `zomato-clone` (do not add a README/license).

```powershell
cd C:\Users\adars\Downloads\zomato-clone
git init
git branch -M main
git add .
git commit -m "zomato clone"
git remote add origin https://github.com/02Adarsh/zomato-clone.git
# If origin already exists:
# git remote set-url origin https://github.com/02Adarsh/zomato-clone.git
git push -u origin main
```

`remote: Repository not found` means the repository was not created or the GitHub
login does not have access. Do not send your password or PAT in chat.

---

## 2. Create/update the Render service

1. Open <https://dashboard.render.com> → **New ▸ Blueprint**.
2. Select `02Adarsh/zomato-clone`, branch `main`, and the root `render.yaml`.
3. Apply. The blueprint creates web service `zomato-clone` and database `zomato-db`.
4. The build runs `backend/build.sh`: dependencies, `collectstatic`, and `migrate`.
   Demo seeding is **off by default**.

The blueprint sets these production values:

- `DEBUG=0`
- `OTP_DEBUG_RETURN=0`
- `EMAIL_ONLY_AUTH=1`
- `EMAIL_HOST=smtp-relay.brevo.com`
- `EMAIL_PORT=587`
- `EMAIL_USE_TLS=1`

### Brevo SMTP (required for real email OTP)

In Brevo open **Settings → SMTP & API → SMTP**. Copy the SMTP login and generate/
copy an **SMTP key** (not an API key). Then add these values in Render → your
service → **Environment**. Never commit them to Git or paste them in chat:

| Render variable | Value |
|---|---|
| `EMAIL_HOST_USER` | Your Brevo SMTP login |
| `EMAIL_HOST_PASSWORD` | Your Brevo SMTP key |
| `DEFAULT_FROM_EMAIL` | A verified sender address, for example `Your App <hello@yourdomain.com>` |

If port 587 is blocked by the host network, Brevo also supports port 2525; use
the encryption setting recommended by Brevo for that port. After saving, redeploy
and test email OTP from `/app/`.

---

## 3. Remove only the old seeded demo data and create your admin

Do **not** run `flush` on production: it deletes every user, restaurant, order,
coupon and other real data. The included cleanup command is a dry run by default
and targets only the exact records written by the old development seeder.

After deploying v23, open Render → your service → **Shell** (or a one-off job
with the same environment), then run:

```bash
cd backend
python manage.py remove_seed_demo
# Review the report. If it mentions a real user/order/booking/subscription,
# stop and resolve that record in Django admin instead of forcing deletion.
python manage.py remove_seed_demo --apply
python manage.py createsuperuser
```

The command refuses to delete a record when a real user's order, review,
booking, favorite, cart or subscription is connected to a seeded record. It also
keeps a cuisine if a real restaurant still uses it. `createsuperuser` asks for
your real **email**, **name**, and a new password; use your own email and do not
reuse a demo password. Then open `/admin/` and sign in with that account.

If Shell is unavailable on your plan, run the same commands in a Render one-off
job or locally with the database's external `DATABASE_URL`. Never put the
external database URL or admin password in chat. Add real restaurants and menus
in Django admin after cleanup; the feed will otherwise be empty.

## 4. Build the production web app and APK

Release builds use email-only login. For local debug builds, the older development
flows can remain available; production always uses `EMAIL_ONLY_AUTH=1`.

```powershell
cd C:\Users\adars\Downloads\zomato-clone\mobile
flutter pub get
flutter build web --release --web-renderer html --base-href /app/ --dart-define=EMAIL_ONLY_AUTH=true
Remove-Item -Recurse -Force ..\backend\webapp
New-Item -ItemType Directory -Path ..\backend\webapp | Out-Null
Copy-Item -Recurse build\web\* ..\backend\webapp\

flutter build apk --release --dart-define=EMAIL_ONLY_AUTH=true --dart-define=API_BASE_URL=https://<your-app>.onrender.com/api/v1
```

The APK lands in `build\app\outputs\flutter-apk\app-release.apk`.

## 5. Publish the APK for users

```powershell
copy C:\Users\adars\Downloads\zomato-clone\mobile\build\app\outputs\flutter-apk\app-release.apk C:\Users\adars\Downloads\zomato-clone\backend\downloads\zomato.apk
cd C:\Users\adars\Downloads\zomato-clone
git add backend/downloads/zomato.apk
git commit -m "publish production apk"
git push
```

Render redeploys, then `/download/` offers `zomato-clone.apk`. Android will ask
to allow **Install unknown apps** once. The APK uses the Render API URL baked in
at build time; rebuild it if the service URL changes.

## 6. Admin content on the live server

`https://<your-app>.onrender.com/admin/`

- Add/edit restaurants, menus, banners, coupons, and users.
- Changes are live in the app without rebuilding the Flutter bundle.
- Use only the superuser you created in step 3.

## 7. Notes

- Free Render web services sleep after inactivity; the first request can take
  30–60 seconds to wake up.
- Render disk storage is ephemeral. Keep important uploaded images in persistent
  object storage; the repository's seeded media is only for local development.
- Free Postgres has retention limits. Upgrade or migrate the database for a
  long-lived production service.
