# Nia — v2

Your personal AI life companion, rebuilt from scratch. Flutter app + Node API on the Contabo VPS.

## What's in this first build

| # | Feature | Android | iPhone |
|---|---------|---------|--------|
| 1 | Read every notification on the phone (WhatsApp, email, bank…) | ✅ Notification access | ❌ Apple doesn't allow it |
| 1 | Set real timers and alarms in the Clock app | ✅ | Later, via AlarmKit (iOS 26+) |
| 2 | Push notifications from the VPS (Firebase Cloud Messaging) | ✅ | ✅ (needs APNs key) |
| 3 | Pop-up cards over any app + floating Nia bubble | ✅ Display over other apps | ❌ notifications only |

Try in the app: "set a timer for 5 minutes", "wake me at 6:30 am", "popup drink water", "show the bubble", "summarise my notifications".

## Layout

```
app/                      Flutter app
  lib/services/           device_bridge (native calls), push_service, commands
  lib/screens/            Nia chat, Inbox (captured notifications), Setup
  android/app/src/main/   AndroidManifest + Kotlin: notification listener, clock, overlay
server/                   Node (Fastify) push API + Postgres schema + systemd/nginx files
scripts/patch_android.py  CI-only: adds signing + Firebase to generated Gradle files
.github/workflows/        android-apk.yml builds and signs the APK
```

## Building the APK (GitHub Actions)

Every push to `main` touching `app/` builds a signed APK. It's uploaded as an artifact and published as a GitHub release.

Repository secrets:
- `NIA_SIGNING_PASSPHRASE`: unlocks `app/android/signing/nia-signing.tar.enc` (the release keystore and its passwords, AES-256 encrypted). Without it, builds use a temporary debug key.
- `GOOGLE_SERVICES_JSON`: from the Firebase console (Android app id `com.viarnex.nia`). Push stays off until it's set.

Optional variable: `NIA_API` (default `https://nia-api.viarnex.com`).

## Server on the VPS

```bash
cd /opt/nia/server && npm ci && cp .env.example .env   # fill it in
createdb nia && npm run migrate
sudo cp nia-api.service /etc/systemd/system/ && sudo systemctl enable --now nia-api
sudo cp nginx-nia-api.conf /etc/nginx/sites-enabled/ && sudo certbot --nginx -d nia-api.viarnex.com
```

Send a test pop-up to every phone:

```bash
curl -X POST https://nia-api.viarnex.com/v1/push \
  -H "x-admin-key: $ADMIN_KEY" -H "Content-Type: application/json" \
  -d '{"title":"Hello","body":"Nia can reach you anywhere","type":"popup","all":true}'
```

## First run on the phone

Open **Setup** and allow: 1) Notification access, 2) notifications (asked on start), 3) Display over other apps.
