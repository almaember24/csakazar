## 2.5.0-dev
- ARCore plugin: create GL context + camera texture, single frame loop. AAR MUST BE REBUILT (.github/workflows/arcore.yml). Not compiled or tested here.

## 2.4.0-dev
- Host sets the start spot first, guests wait and then calibrate there; match timer starts after calibration. Phones UNTESTED.

## 2.3.0-dev
- Match is pure player-vs-player (no drones); KO scoring. Drones remain in Training. Phones UNTESTED.

## 2.2.0-dev
- Players may move: shared start-spot calibration + live positions + ray test + AI person check. Math and sync tests only; real AR tracking UNTESTED.

## 2.1.0-dev
- Fixed-spot tagging: bearing + clothing colour + AI person check; host-side HP. Logic tests only, camera/AI path UNTESTED.

## 2.0.0-dev
- Safety warning, pistol-only arsenal, 90 s online drone duel. tests/duel_e2e.gd PASS (local Worker, one process). Phones UNTESTED. No player-vs-player hits.

## 1.9.0-dev
- AR drone mode (ARDrones.gd): camera feed, two-handed blaster, reload animation. Camera/pose path UNTESTED (no device).

## 1.8.0-dev
- Thumb-reach combat HUD (left-handed aware), team blue replaced. Phones UNTESTED.

## 1.7.0-dev
- Cyan removed, flat warm UI, lobby ring removed, one accent colour. Phones UNTESTED.

## 1.6.0-dev
- Menu uses the CC BY 4.0 blaster model (see CREDITS.md), calmer art direction, HUD frame removed. Phones UNTESTED.

## 1.5.0-dev
- Game-style main menu with live 3D weapon. Phones UNTESTED.

## 1.4.0-dev
- Game-wide menu theme, glow buttons, HUD frame + scan transition. Desktop render only; phones UNTESTED.

## 1.3.0-dev
- English squad lobby, hex-radar background, chamfered UI style (UIStyle.gd). Phone layout: UNTESTED.

## 1.2.0-dev
- Új multiplayer lobby (LobbyScreen.gd), bekötve a Main.gd-be. Worker 0.3.0 telepítve. Lobby-interakciók és telefonos működés TESZTELETLEN.

## 1.1.1-dev
- Új: worker/ (Node/Fly proxy nélkül, azóta telepítve), scripts/multiplayer/RoomSession.gd.
- tests/room_e2e.gd PASS: helyi wrangler + két kliens egy folyamaton belül (szoba, csatlakozás, offer/answer/ICE, DataChannel). Éles hálózat, telefonok: TESZTELETLEN.
- A UI és a NetworkClient.gd még nincs átkötve.

## 1.1.0-dev (FÉLKÉSZ – online mód még nem működik)

- Node.js backend mappa törölve (a meccsszabályok még nincsenek átírva GDScriptre; forrás: az eredeti v1.0.3 ZIP).
- Új: scripts/multiplayer/P2PLink.gd (WebRTC host/kliens) + webrtc/ GDExtension.
- Teszt: tests/p2p_loopback.gd – PASS asztali Linuxon, egy folyamaton belül, STUN nélkül. Android, iOS, Worker, NAT: TESZTELETLEN.
- Hátra: Worker signaling adapter, NetworkClient.gd átkötése (még WebSocket szerverre vár), host oldali meccsszabályok, kalibráció, játékoskövetés.

## 1.0.3-dev — 2026-12-21
- Route default multiplayer WebSocket traffic through the existing Cloudflare Worker gateway.
- Correct guest-token reconnect handshake to avoid duplicate first-auth requests.
- Add native ARCore/ARKit camera passthrough and tracked-world practice bot placement, with explicit simulated fallback.

# Changelog

## 1.0.1-dev — 2026-12-21

- Reworked the main menu into a landscape-first tactical command deck.
- Added a spacious split layout, six compact navigation tiles, system status panel and restrained cyan/green accents.
- Forced menu orientation to sensor-landscape to match the gameplay orientation.
- Refined shared panel palette toward graphite/black with subtle borders.
- Clarified that the deployed Cloudflare signaling Worker is not yet a compatible v1 authoritative game server.

# Changelog

All notable changes to ATLAS AR. Format based on Keep a Changelog.

## [1.0.0] — 2026-12-21

First release.

### Added

**Game (Godot 4.3, GDScript)**
* Screen flow: Main menu (PLAY / MULTIPLAYER / PRACTICE / LOADOUT / PROFILE / SETTINGS), safety
  briefing, camera consent, mode select, multiplayer screen (rooms, lobby, quick match),
  leaderboard, results, HUD, performance overlay.
* AR abstraction `PlatformAR` with backends `NativeARBackend` (ARCore / ARKit singletons) and
  `SimulatedARBackend` (capability probe only, never presented as AR). Capability detection and a
  non-AR practice fallback with an explicit message.
* On-device AI pipeline `VisionService`: native inference → `PersonTracker` (tracking IDs,
  smoothing, occlusion memory 0.6 s, reacquisition) → `BodyPartModel` (full body, partial body,
  head, arms, hands, legs, feet, upper body) → `TargetPolicy` (only `ACTIVE_CONSENTED` registered
  players are targetable).
* 5 weapons with distinct stats and procedural models: Standard Laser Rifle, Rapid-Fire Blaster,
  Heavy Laser Cannon, Precision Laser Rifle, Experimental Energy Weapon.
* Health + shields, hit zones, hit/kill/assist/streak tracking.
* Modes: TDM, FFA, Capture The Zone, Elimination, Practice (bots).
* Multiplayer client `NetworkClient` + `Protocol.gd` (Protocol v1), guest login, token reconnect,
  room codes, quick matchmaking, position streaming, fire/reload requests, server results.
* Dark monochrome UI style (white type, red/blue accents), portrait menus, landscape gameplay,
  safe-area layout, generated sound effects (23 WAVs), effect pooling, dynamic resolution,
  thermal-aware `PerfGovernor`.
* Settings (sensitivity, graphics, AI rate, server URL, overlay), profiles (local + server),
  leaderboards.
* Test suite: 279 assertions (`tests/test_runner.tscn`), all passing headless.

**Backend (Node.js, TypeScript, Fastify 5, ws)**
* REST: `/health`, `/api/status`, `/api/versions`, `/api/leaderboard`, `/api/profile/:id`.
* WebSocket `/ws`, Protocol v1 with envelope `{t,d,v}`, guest auth with HMAC tokens, profiles,
  consent flag, rooms, quick matchmaking queue, server-authoritative `Match` (weapons, cooldowns,
  ammo/reload, range/cone/line-of-sight validation, hit zones, shields, respawn, zone capture,
  disconnect grace 30 s + rejoin), stats persistence, leaderboards.
* Storage: SQLite via built-in `node:sqlite` (dev) or PostgreSQL via `pg` (prod).
* Tests: 29 passing (`node --test` via tsx), including GDScript↔TypeScript compatibility checks.

**Native plugins**
* Android ARCore plugin `AtlasARCore` (Kotlin): ARCore session, runtime install/consent, camera
  YUV→RGBA frames at 320 px, pose, tracking state, planes, intrinsics, capability info, thermal
  status. Compiled to `AtlasARCore.aar`.
* Android vision plugin `AtlasVision` (Kotlin, TFLite 2.14): person/pose inference with
  NNAPI/GPU/XNNPACK selection, letterbox, output parsing. Compiled to `AtlasVision.aar`.
* Godot Android plugin v2 packaging (`addons/android_ar`, `addons/android_ai`) with AAR binaries and
  Maven dependency declarations; both plugins packaged into the released APK/AAB.
* iOS plugin sources (Swift + ObjC++ singleton bridges + `.gdip` descriptors): `AtlasARKit`
  (ARKit world tracking, frames, pose, planes, intrinsics) and `AtlasVision` (Vision + Core ML).
  Not compiled (no Xcode in the build environment).
* AI model tooling: `models/manifest.json`, `models/README.md`, `tools/export_models.py`
  (YOLO11n-pose → TFLite INT8 / Core ML). Weights not bundled.

**Documentation and artifacts**
* `documentation/ARCHITECTURE.md`, `INSTALLATION.md`, `ANDROID_BUILD.md`, `IOS_BUILD.md`,
  `PERFORMANCE.md`, `PRIVACY.md`, `NETWORK_PROTOCOL.md`, `README.md`, this changelog.
* Artifacts: `ATLAS_AR_Godot_Project.zip`, `ATLAS_AR_Android.apk`, `ATLAS_AR_Android.aab`,
  `ATLAS_AR_iOS_Xcode_Project.zip`, `ATLAS_AR_Backend.zip`, `ATLAS_AR_Documentation.zip`.
* Website with HOME, DOWNLOADS, INSTALLATION, CHANGELOG, PROJECT STATUS and SHA-256 checksums.

### Known limitations
* No on-device runtime testing (no physical device or hardware-accelerated emulator available).
* No iOS binary, IPA or compiled `.xcframework`; Swift/ObjC++ bridge code is uncompiled.
* AI model weights are not bundled; export them before expecting detections.
* No public backend instance deployed; the client's default server URL is a placeholder.
* Android release APK/AAB are signed with a self-signed test keystore (`keys/atlas-release.keystore`).
