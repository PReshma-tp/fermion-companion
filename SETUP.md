# Developer Setup & Testing Guide

This guide covers the environment setup, wireless tablet connection, and steps used to run and test the POC.

## 1. Tools Installed

The development setup used Windows with **Ubuntu 22.04 in WSL2**, with the following installed and configured:

- **Flutter** `3.50.3` (and its bundled **Dart** `3.14.3` SDK)
- **OpenJDK** `17` for the Android build
- **Android command-line tools**, **SDK platform 36**, and **build-tools 36.0.0**
- **Android platform-tools** (includes `adb` for connecting to the tablet)

Configured Flutter to use `~/Android/Sdk`, verified the toolchain with `flutter doctor`, and accepted the Android SDK licenses.

---

## 2. Connect the Tablet for Development (Wireless Debugging)

We used **wireless debugging** over Wi-Fi rather than a USB cable:

1. Enable **Developer options** and **Wireless debugging** on the tablet (keep the development machine and tablet on the same Wi-Fi network).
2. On the tablet, select **Pair device with pairing code** and run:

   ```bash
   ~/Android/Sdk/platform-tools/adb pair TABLET_IP:PAIRING_PORT
   ```

3. After pairing, return to the main **Wireless debugging** screen and connect using the **IP address and port shown there**:

   ```bash
   ~/Android/Sdk/platform-tools/adb connect TABLET_IP:CONNECTION_PORT
   flutter devices
   ```

> **Notes:**
> - The pairing port and connection port are different — pairing alone will not make the tablet appear in Flutter until you run `adb connect`.
> - The IP/port can change after reconnecting.
> - Flutter lists Android tablets as `"mobile"`; this is normal.

---

## 3. Build and Run the Companion App

From the repository root:

```bash
cd app
flutter pub get
flutter run -d TABLET_DEVICE_ID
```

Replace `TABLET_DEVICE_ID` with the device ID shown by `flutter devices` (usually `TABLET_IP:CONNECTION_PORT`). This builds, installs, and launches the app on the tablet. Once installed, the app can also be opened directly on the tablet without leaving `flutter run` attached.

---

## 4. Connect the App to a Fermion Classroom

1. Keep the tutor connected to an isolated Fermion test meeting on the laptop.
2. Join the same meeting in another browser session using a **separate test account** and give it screen-sharing permission (promoted to host in this POC).
3. Copy that test account's full `wss://.../ws?token=...` connection URL from **Developer Tools → Network → Socket**.
4. Close that test account's browser tab before reusing its URL in the tablet app (keep the original tutor connected on the laptop).
5. Paste the URL into the app, tap **Connect**, then **Share screen**, and approve Android's screen-capture prompt.
6. Verify the shared tablet screen appears in the laptop classroom, then tap **Stop capture** in the app.

> **Notes:**
> - The WebSocket URL contains an access token — never commit it or include it in documentation.
> - Testing against a deployed meeting does not require local Fermion servers or ADB port forwarding.
> - Wireless debugging is only for installing/developing the app, not for carrying the classroom screen share.

For local backend / ADB reverse port-forwarding instructions, see [app/README.md](app/README.md).
