# ATLAS AR — Privacy

ATLAS AR uses the camera and on-device AI. This document states exactly what is processed,
where, what is sent to the backend, and what is never done.

## 1. Camera and AI processing

* Camera frames are used for (a) AR passthrough display, (b) ARCore/ARKit world tracking,
  (c) on-device person/pose detection.
* Frames are processed **locally in memory** on the device (TFLite on Android, Core ML/Vision on iOS)
  and are **not stored to disk, not uploaded, and not shared**.
* Only derived data leaves the device: the player's numeric position/orientation in the match
  (game state), shots fired, and match results. No images, no keypoints, no detection boxes are
  sent to the backend or to other players.
* If the detection model file is absent, no inference runs.

## 2. Consent and targeting

* AR gameplay requires an explicit **safety briefing** acknowledgement and **camera consent**
  (in-game `SafetyScreen`, stored locally in the profile via `ProfileStore`).
* A camera image of a person is never turned into a target automatically. `TargetPolicy.gd`
  allows a tracked person to receive hits **only if** the track is bound to a registered match
  participant whose consent state is `ACTIVE_CONSENTED`, who is alive, connected, and in the
  same match.
* Unbound or non-consenting detections are shown at most as non-targetable silhouettes/markers.
* Consent is per-account and can be withdrawn in Settings; withdrawal takes effect immediately
  (the player becomes non-targetable and the server profile flag is updated with `set_consent`).
* In multiplayer rooms, the lobby shows each player's consent state; a match cannot start AR
  targeting with a player who has not consented.

## 3. Account data

* **Guest accounts only** in v1.0.0 — no email, phone number, real name, contacts, or social login.
  A random guest id + player-chosen display name.
* Stored on the server: guest id, display name, consent flag, aggregate combat stats
  (kills, deaths, assists, streaks, shots, hits, matches, score, wins), leaderboard entries.
* Stored on the device: guest token, settings, profile cache, calibration (not sensitive).
* Session tokens are HMAC-signed (`TOKEN_SECRET`); transport to a production backend should use
  TLS (`wss://` / `https://`).
* Positions sent during a match are gameplay coordinates relative to a per-match origin (AR
  world origin), not GPS and not persistent location history.

## 4. Permissions

| Platform | Permission | Why |
|---|---|---|
| Android | `CAMERA` | AR passthrough, ARCore tracking, on-device person detection |
| Android | `INTERNET` | Multiplayer backend |
| Android | `android.hardware.camera.ar` feature (required=false) | Prefer ARCore devices; do not exclude others |
| iOS | `NSCameraUsageDescription` | Same as Android camera |

No microphone, no location, no contacts, no photos/storage permission, no advertising ID.

## 5. Data retention and deletion

* Profiles are kept while the guest plays. Guest ids can be renamed; a deletion request can be
  implemented by removing the `players` row/table entry (the schema keys all user data by guest id).
* Logs contain only connection events and errors (no camera data).

## 6. Children / safety

* Safety briefing before AR use: keep a scan of your surroundings, keep 2 m distance from other
  players, never play near traffic or stairs, one device per player, stop if you feel dizzy.
* AR laser tag is a physical activity; the game never requires running.

## 7. Third parties

* No analytics SDK, no ads SDK, no crash reporter SDK embedded.
* The optional backend you deploy yourself is the only network endpoint the game talks to
  (plus Google Play Services for AR on Android, provided by the OS for ARCore).
* The AI base model (YOLO11n-pose, Ultralytics, AGPL-3.0) is downloaded and exported by you, not
  by the app.
