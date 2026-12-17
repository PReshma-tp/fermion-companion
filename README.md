# Fermion Companion Mode POC

A lightweight **Flutter Android** proof of concept that captures a tablet screen and shares it into a **Fermion** web classroom.

## Status

| Scope | Status | Notes |
|---|---|---|
| **Android tablet screen share** | ✅ Verified | Tested on Samsung SM-X110 (Android 15) into a deployed Fermion classroom using a separate test account. |
| **Same-tutor dual-device join** | ⏳ Deferred | Needs backend support so the tablet can join without disconnecting the laptop. |
| **Easy pairing (QR / link / code)** | ⏳ Deferred | Currently uses a manually copied WebSocket URL. |
| **iOS / iPad support** | ⏳ Not tested | Android only for this POC. |

---

## Quick Start

**Requirements:** Flutter `3.50.3` (Dart `3.14.3`), JDK `17`, Android SDK `36`, and an Android tablet connected via ADB.

```bash
cd app
flutter pub get
flutter devices
flutter run -d YOUR_ANDROID_DEVICE_ID
```

---

## How to Test (Summary)

1. Join a test Fermion meeting on your **laptop** (tutor account).
2. Join the same meeting in another browser session with a **separate test account** (with screen-share permission), copy its `wss://.../ws?token=...` URL from **DevTools → Network → Socket**, then close that test tab.
3. Paste the URL into the app and tap **Connect**.
4. Tap **Share screen** and allow Android screen capture.
5. Verify the tablet screen appears in the laptop classroom, then tap **Stop capture**.

For full setup, troubleshooting, and local-server instructions, see [app/README.md](app/README.md).

---

## Repository Structure

- [app/](app/) — Flutter Android app (`flutter_webrtc` + `mediasfu_mediasoup_client`)
- [SETUP.md](SETUP.md) — Environment setup, wireless ADB debugging, and run steps
- [app/README.md](app/README.md) — App details and local-server port forwarding
- [POC_REPORT.md](POC_REPORT.md) — POC findings, technical notes, and open PRD questions

> **Note:** Never commit tokens or `wss://.../ws?token=...` URLs.
