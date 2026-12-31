Android APK for local download/testing
=====================================
File: zomato.apk (served at /download/file/)
Size: 25,722,833 bytes
SHA-1: 4f976526f7d5eb21f3668a202e4da4b11914bda1

This v23 file contains fresh Flutter AOT output for arm, arm64 and x86_64,
email-only auth, the production Render API URL and Zomato launch assets.
It is signed with the Android debug certificate for local testing, not with a
private production/release certificate. Use your own release keystore before
public or Play Store distribution. It has passed aapt/apksigner/content checks,
but has not been installed on a physical test device.

Normal rebuild from the mobile directory:
  flutter build apk --release --dart-define=API_BASE_URL=https://zomato-clone-k1u4.onrender.com/api/v1 --dart-define=EMAIL_ONLY_AUTH=true
  copy build\app\outputs\flutter-apk\app-release.apk ..\backend\downloads\zomato.apk
