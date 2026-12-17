# Tablet Screen Sharing — POC Report

**Date:** 17 December 2026  
**Tested Device:** Samsung SM-X110 (Android 15) against a deployed Fermion meeting

---

## How It Works (Simple Flow)

1. **Tablet App** captures the tablet screen using Android's built-in screen capture.
2. **Fermion Server** (the same meeting server the web classroom uses) receives that screen video.
3. **Web Classroom (Laptop)** displays the tablet's shared screen to the tutor and students, just like a normal screen share.

---

## 1. POC Scope (Done)

**Goal:** Prove that an Android tablet can capture and share its screen into a Fermion web classroom.

- Built a minimal Flutter Android app to capture the tablet screen.
- Connected the app to a deployed Fermion meeting using a separate authorized test account.
- Started screen sharing from the tablet and verified it appeared in the classroom on the laptop.
- Verified capture continues when switching to a drawing app on the tablet.
- Verified stopping capture removes the Android notification, and starting again properly requests capture permission.

---

## 2. Deferred to Feature Work

### Same-Tutor Account on Tablet and Laptop
- **Status:** Not done (deferred).
- **Why:** Currently, Fermion disconnects an existing session if the same account joins from a second device. Supporting same-account Companion Mode requires backend changes to allow a companion connection alongside the laptop session.
- **POC workaround:** Used a separate authorized test account for the tablet.

### Easy Pairing (QR Code / Link / Code)
- **Status:** Not done (deferred).
- **Why:** Smooth user pairing is feature work.
- **POC workaround:** Manually copied the test account's WebSocket connection URL (`wss://.../ws?token=...`) from the browser's Network panel and pasted it into the app.

---

## 3. Open Questions for the Feature (PRD)

- If a user installs the app on multiple devices and tries to share from all of them, what should happen?
- If the same tutor shares from both the laptop and tablet, should both screens be allowed, or should one replace the other?
- If other hosts also try to share, what should happen? How should the classroom display those screens?
- How should authentication and authorization work for a companion connection (verifying the user, which meeting they can join, and what actions they are allowed to take)?
- What should happen to the companion connection when the tutor leaves, ends the meeting, or loses access?

---

## 4. Technical Findings & Key Files

### Key Files (`app/lib/`)
- `main.dart` — App UI and controls (Connect, Share screen, Stop capture, status)
- `android_capture_backend.dart` & `capture_controller.dart` — Android screen capture (`flutter_webrtc 1.6.3`)
- `fermion_signaling.dart` — WebSocket connection and signaling messages with Fermion
- `classroom_publisher.dart` — Sends the captured screen video to Fermion's media server (`mediasfu_mediasoup_client 0.1.7`)

### Findings to Carry Forward
- Native Android screen capture works with Fermion's existing media server and displays through the browser classroom's normal screen-share view.
- WebSocket handles meeting connection/setup messages; WebRTC carries the live screen video (using VP8 video codec).
- **Video encoding fix:** Custom video-encoding settings caused an adapter error; using the adapter's default encoding configuration worked.
- **Android permission fix:** Missing `ACCESS_NETWORK_STATE` permission caused a native WebRTC crash; adding it resolved the crash.
- **Dev environment note:** Running the full local Fermion stack alongside Flutter builds caused memory issues on the dev machine; testing against a deployed meeting worked reliably.

### Known Limitations
- **Android only:** Only tested on Samsung SM-X110 (Android 15). Other Android devices have not been tested yet.
- **iOS / iPadOS not included:** Supporting iOS/iPadOS will require additional native setup in Xcode (an Apple ReplayKit Broadcast Extension), unlike Android.
- **Permissions & reliability:** The POC test account had host permissions; restricted companion-only permissions, long-session stability, network recovery, recording verification, and video quality/latency measurements still need validation during feature development.

---

For developer setup and steps to repeat this experiment, see [SETUP.md](SETUP.md) and [app/README.md](app/README.md).
