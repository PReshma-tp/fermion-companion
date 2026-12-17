# Fermion Companion: Android screen-sharing POC

The POC is complete for native Android screen capture and publication into an existing Fermion browser classroom. A tester verified local capture, app switching, fresh capture consent on restart, deployed-classroom playback, and clean stopping on Samsung SM-X110 / Android 15.

See [POC findings and PRD questions](../POC_REPORT.md) for the evidence, exact scope, fixes, and limitations.

## What this app does

- Captures and previews a screen-video track with `flutter_webrtc 1.6.3`.
- Connects using a manually supplied server-issued Fermion WebSocket URL.
- Publishes VP8 screen video through `mediasfu_mediasoup_client 0.1.7` and Fermion signaling.
- Provides Connect, Share screen, Stop capture, and status controls.
- Uses a mediaProjection foreground service and notification stop action.

Camera, microphone, system-audio capture, and classroom media consumption are not enabled in the app. The POC token is still a regular participant credential; server-side restricted companion access is not implemented. Same-tutor pairing and device/share policies are feature decisions.

## Install and run

From WSL with the Android tablet connected through ADB:

```bash
cd ~/workspace/companion-mode-poc/app
flutter devices
flutter run -d YOUR_TABLET_DEVICE_ID
```

Use the current ID from `flutter devices`. Run only one Android build at a time. The installed app can run without `flutter run` attached. While attached, capital `R` restarts Dart code; manifest or native dependency changes need rebuilding/reinstallation.

The project limits Gradle to two workers, disables parallel builds and Jetifier, and uses a 1536 MB Java heap to reduce memory pressure. Avoid running the full local Fermion stack alongside an Android build on the tested development machine.

## Reproduce the deployed-classroom experiment

1. Keep the original tutor/browser participant connected to an isolated test meeting.
2. Join the same meeting using a separate authorized test account in another browser session.
3. Ensure that test participant is allowed onto the stage and has screen-sharing permission. The successful experiment promoted it to host; this is not a restricted companion role.
4. In that browser's developer tools, Network → Socket, obtain the complete signaling connection URL beginning `wss://` and containing `/ws?token=...`.
5. Close that test account's meeting tab before reusing its connection URL in the app. Keep the original tutor connected.
6. Paste the complete URL into **Test classroom → WebSocket connection URL**, then tap **Connect**.
7. After the ready-to-publish status, tap **Share screen** and approve Android's capture prompt.
8. Check the laptop classroom for the shared tablet screen, then tap **Stop capture**.

A meeting page URL is not a signaling URL. Use credentials only for an authorized test meeting. Do not commit or share token-bearing URLs. If access or screen-sharing permissions change, obtain a new server-issued URL.

No local Fermion services or ADB port forwarding are needed for this deployed `wss://` workflow. ADB is only needed for installation/development here. Selected media route and TURN usage were not recorded.

## Local-only forwarding

The development backend includes an added loopback TCP transport listener in `mediasoup-container/worker.ts`. Restarting the backend is needed to load that source change.

For a local signaling server on port 10000:

```bash
~/Android/Sdk/platform-tools/adb reverse tcp:10000 tcp:10000
```

Connect using the authorized local `ws://127.0.0.1:10000/ws?token=...` URL. The app displays the allocated media TCP port. Before sharing, forward that port too:

```bash
~/Android/Sdk/platform-tools/adb reverse tcp:MEDIA_PORT tcp:MEDIA_PORT
```

Replace `MEDIA_PORT` with the actual displayed number. Reconnecting can allocate another port. Debug builds permit local cleartext traffic. This forwarding workaround was not required for the successful deployed test; the full local stack caused memory pressure on the development machine.

## Capture behavior and fixes

Capture consent is requested for each new session. The foreground service starts after consent and before projection creation. The service does not automatically restart after process death.

An entire-screen preview can repeat like two mirrors. Protected content may be blank. Selecting one app changes what Android captures; behavior when the selected app is hidden is not fully validated.

Required fixes in the successful version:

- Remove custom RTP encodings: adapter 0.1.7's `UnifiedPlan.send` dereferenced a null `scalabilityMode` in the earlier configuration. The default encoding path was used successfully.
- Declare `ACCESS_NETWORK_STATE`: omitting it caused a native WebRTC crash while monitoring connectivity. Adding a permission requires reinstalling, not clearing the app cache.
- Preserve publication errors during capture cleanup so the original failure remains visible.

## Debugging

To read Flutter diagnostics without graphics-log noise:

```bash
~/Android/Sdk/platform-tools/adb logcat -s flutter
```

Logcat includes historical entries: identify the new attempt by timestamp. Current publication logs include `Companion publish: VP8 with adapter default encoding`. A timeout means the producer callback did not complete; it does not identify the underlying failure by itself.

For an Android process crash, the crash buffer can contain evidence absent from Flutter logs:

```bash
~/Android/Sdk/platform-tools/adb logcat -b crash -d
```

## Remaining validation

Sustained duration, latency/readability measurements, rotation, lock/system-stop paths, reconnect behavior, TURN relay, recording, other devices, and server-side resource cleanup are not established by the manual success report. The pinned plugin's projection-stop callback also needs validation against Android's own system controls.

The POC result is based on the manual device and classroom checks described above. Feature validation should be planned separately.
