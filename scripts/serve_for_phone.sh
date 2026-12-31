#!/usr/bin/env bash
# Start the Django backend so a phone on the same Wi-Fi can use it.
#
#   ./scripts/serve_for_phone.sh          # 0.0.0.0:8000, prints the LAN URL
#
# Then on the phone either open the printed URL in the browser (the Flutter web
# build is served at "/") or point a native build at it:
#   flutter run --dart-define=API_BASE_URL=http://<LAN-IP>:8000/api/v1
set -euo pipefail

cd "$(dirname "$0")/../backend"

PORT="${PORT:-8000}"

lan_ip() {
  # Linux / macOS friendly: first non-loopback IPv4 address
  if command -v ip >/dev/null 2>&1; then
    ip -4 route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}'
  else
    ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null
  fi
}

IP="$(lan_ip || true)"
IP="${IP:-<your-computer-ip>}"

echo "──────────────────────────────────────────────────────────────"
echo " Phone-ready server"
echo "   App (mobile browser) : http://$IP:$PORT/"
echo "   API                  : http://$IP:$PORT/api/v1/"
echo "   Dart define          : --dart-define=API_BASE_URL=http://$IP:$PORT/api/v1"
echo "   Login                : Use email OTP in the app"
echo "──────────────────────────────────────────────────────────────"

# ALLOWED_HOSTS defaults to "*" in .env.example, so LAN requests are accepted.
python3 manage.py runserver "0.0.0.0:$PORT"
