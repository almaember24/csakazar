> **1.1.0-dev:** a README backendre vonatkozó részei elavultak, lásd CHANGELOG.md.

# ATLAS AR

Real AR multiplayer laser tag for **Android (ARCore)** and **iOS (ARKit)** with on-device person /
partial-body detection (TFLite on Android, Core ML on iOS) and a server-authoritative multiplayer
backend. Built with **Godot 4.3 (GDScript)** and **Node.js / TypeScript (Fastify 5 + ws)**.

Version **1.0.3-dev** — Cloudflare gateway routing + camera-AR practice path, 2026-12-21.

## Highlights

* Shared gameplay core for both platforms; AR behind the `PlatformAR` abstraction with explicit
  capability detection and an honest non-AR **practice fallback** (never fake AR).
* On-device AI: person detection + 17-keypoint pose, tracking IDs, smoothing, occlusion tolerance,
  reacquisition, body coverage classes (full body, partial body, head/arms/hands/legs/feet/upper
  body). Frames stay on the device. Only `ACTIVE_CONSENTED` registered players are targetable.
* 5 weapons: Standard Laser Rifle, Rapid-Fire Blaster, Heavy Laser Cannon, Precision Laser Rifle,
  Experimental Energy Weapon. Health + shields, hits/kills/assists/streaks.
* Modes: Team Deathmatch, Free-For-All, Capture The Zone, Elimination, Practice. RED/BLUE teams.
* Guest accounts, rooms with codes, quick matchmaking, disconnect/reconnect, leaderboards, profiles.
* UI: landscape-first tactical command deck; graphite/black surfaces, restrained cyan/green accents, spacious two-column navigation and landscape gameplay;
  safety briefing and camera consent are required before AR.
* Performance: object pooling, dynamic resolution, thermal-aware scaling (`PerfGovernor`).
* Native plugin sources for ARCore, ARKit, TFLite and Core ML + Godot plugin packaging (`addons/`).
* Documentation in `documentation/` (architecture, installation, Android build, iOS build,
  performance, privacy, network protocol).

## Latest development update (1.0.3-dev)

* PracticeArena now attempts native ARCore/ARKit initialization and camera passthrough
  when a supported native plugin is present. It places the virtual practice bots in
  the tracked AR world around the initial camera pose; if tracking starts late, the
  bot anchors are initialized on the first valid pose. If native AR is unavailable,
  it keeps the simulated range and labels it as such.
* The practice target lock scans only game-created `PracticeBot` collision volumes
  every 80 ms and reports the ray-hit distance. It never uses camera person detection.
* The multiplayer default URL now uses the existing Cloudflare Worker `/ws` gateway.
  The Worker must still successfully proxy to a live authoritative Node backend.
  The Cloudflare Worker architecture check confirms its Durable Object room binding
  and workers.dev endpoint, but does not establish that the upstream backend is healthy.
* Guest-token reconnect now authenticates before the multiplayer screen is told to
  proceed with first-time guest authentication, avoiding duplicate auth requests.
* The earlier two-client WebSocket signaling smoke test passed, but that is not proof
  of a complete Godot match, end-to-end Cloudflare game traffic, or shared AR alignment.

## Project layout

See `documentation/ARCHITECTURE.md` §9. Main folders: `scripts/`, `scenes/`, `addons/`, `native/`,
`models/`, `assets/`, `backend/`, `tests/`, `documentation/`, `tools/`.

## Quick start

```bash
godot --headless --path . --import
godot --headless --path . res://tests/test_runner.tscn     # 279 tests
cd backend && npm install && npm test && npm run build && npm start   # 29 tests, server on :8080
```

Android release build, iOS Mac steps, model export and backend deployment are documented in
`documentation/`. In short:

```bash
godot --headless --path . --export-release "Android" build/ATLAS_AR_Android.apk
python tools/export_models.py --license-accept --all     # AI model weights (not bundled)
```

## Verification status (read this)

Verified in the build environment: Godot headless import; **279/279** GDScript tests; backend
**29/29** tests, TypeScript typecheck and build; Gradle compile of both Android plugin AARs;
release **APK** and **AAB** exported with Gradle and both native plugins packaged (verified with
`apksigner`, `aapt2` and DEX inspection); Godot headless export of the iOS project settings
cannot run without macOS/Xcode.

**Not** verified: nothing was run on a physical Android or iOS device (no device, no KVM in the
sandbox). ARCore/ARKit runtime behaviour, camera frames, inference latency, touch input and
multiplayer sessions are untested at runtime. The iOS Swift/ObjC++ plugin code was not compiled
(no Xcode) and no IPA is shipped. AI model weights are not bundled (AGPL-3.0, exported by you
with `tools/export_models.py`); without them the vision pipeline yields no detections. The
backend is included as source; no public backend instance is deployed.

## Licenses and notices

* Game code: original project code (no Unity/Unreal assets).
* Base AI model: Ultralytics YOLO11n-pose — AGPL-3.0; not included, see `models/README.md`.
* Third-party libraries: Godot Engine (MIT), Fastify/ws/pg (MIT), ARCore SDK (Google API ToS),
  TensorFlow Lite (Apache-2.0), Apple ARKit/Vision/Core ML (Apple SDK terms).

## LAN play

`cd backend && npm ci && npm run build && npm start` on a computer on the same Wi-Fi. Allow TCP 8080 and UDP 8081 in the firewall. Phones find it automatically in MULTIPLAYER.

## Bundled AI model

YOLO11n-pose (float16 TFLite, float I/O), AGPL-3.0 (Ultralytics). Distributing builds with it requires AGPL compliance or a commercial license.
