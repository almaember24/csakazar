# ATLAS AR — Architecture

Version 1.0.0. Engine: **Godot 4.3** (GDScript, Forward Mobile renderer). Backend: **Node.js + TypeScript + Fastify 5 + ws**.
No Unity, no Unreal.

## 1. System overview

```
┌──────────────────────────── Android / iOS device ────────────────────────────┐
│  Godot 4.3 app (scenes/main/main.tscn, all UI + gameplay in GDScript)         │
│                                                                              │
│  Main.gd  ── screen router (menus, HUD, results, safety/consent gate)         │
│    │                                                                          │
│    ├── PlatformAR (autoload)  ── AR abstraction ── NativeARBackend            │
│    │        │                                       ├─ Android: AtlasARCore    │
│    │        │                                       └─ iOS:     AtlasARKit     │
│    │        └── SimulatedARBackend (non-AR capability probe fallback only)   │
│    ├── VisionService (autoload) ── AI abstraction ── native AtlasVision       │
│    │        ├── PersonTracker   (IDs, smoothing, occlusion, reacquisition)    │
│    │        ├── BodyPartModel   (full/partial/head/arms/hands/legs/feet)      │
│    │        └── TargetPolicy    (only ACTIVE_CONSENTED registered players)    │
│    ├── ARSession.gd  ── gameplay controller for AR matches                    │
│    ├── PracticeArena.gd ── non-AR practice range (explicit "NO AR" label)     │
│    ├── WeaponDB / WeaponController / WeaponModels / HitValidator / Health     │
│    ├── EffectPool (object pooling) / PerfGovernor (thermal + dynamic res)     │
│    └── NetworkClient / Protocol (WebSocket, Protocol v1)                      │
└──────────────────────────────────────────────────────────────────────────────┘
                                   │ wss:// (JSON, Protocol v1)
                                   ▼
┌────────────────────────────── Backend (Node.js) ─────────────────────────────┐
│  app.ts (Fastify REST)   /health  /api/status  /api/versions  /api/leaderboard │
│                          /api/profile/:id                                     │
│  networking/gateway.ts   WebSocket endpoint /ws, auth, routing, disconnect    │
│  auth/tokens.ts          guest accounts + HMAC-signed session tokens          │
│  players/profiles.ts     profiles, stats, consent flag                        │
│  rooms/rooms.ts          rooms, join/leave, ready, quick matchmaking queue    │
│  combat/match.ts         server-authoritative match simulation & validation   │
│  combat/weapons.ts       weapon table (mirrors scripts/combat/WeaponDB.gd)    │
│  db/{sqlite,postgres}.ts dev SQLite (node:sqlite) / prod Postgres (pg)        │
└──────────────────────────────────────────────────────────────────────────────┘
```

## 2. Shared gameplay core

One set of GDScript gameplay systems is used on every platform:

* `scripts/combat/WeaponDB.gd` — the 5 weapons: Standard Laser Rifle, Rapid-Fire Blaster, Heavy Laser Cannon, Precision Laser Rifle, Experimental Energy Weapon (damage, fire rate, spread, mag, reload, projectile speed, range, shields interaction).
* `scripts/combat/HealthSystem.gd` — health + shield pools, regen delay, damage application.
* `scripts/combat/HitValidator.gd` — server-compatible shot validation (range, cooldown, spread cone, hit zone multiplier). The same rules exist in `backend/src/combat/weapons.ts` and are checked by `backend/tests/compat.test.ts`.
* `scripts/combat/MatchRules.gd` — mode rules and score limits for TDM, FFA, Capture The Zone (CTZ), Elimination, Practice. Mirrored in `backend/src/combat/match.ts`.
* `scripts/weapons/WeaponController.gd`, `scripts/weapons/WeaponModels.gd` — firing, reload, procedural weapon meshes.
* `scripts/players/PracticeBot.gd` — bots for practice mode.

Team constants are numeric across GDScript and TypeScript: `0 = RED`, `1 = BLUE`, `-1 = NONE` (`scripts/core/AtlasConstants.gd`, `backend/src/combat/match.ts`).

## 3. AR abstraction (`PlatformAR`)

`scripts/ar/PlatformAR.gd` (autoload) exposes exactly:

`initialize_ar()`, `start_camera()`, `stop_camera()`, `get_camera_frame()`, `get_device_pose()`, `get_tracking_state()`, `get_detected_planes()`, `get_camera_intrinsics()`, `get_platform_info()`, plus capability probing (`get_capabilities()`).

Backends:

| Backend | When used | What it does |
|---|---|---|
| `NativeARBackend` | Native plugin singleton `AtlasARCore` (Android) / `AtlasARKit` (iOS) is present | Real ARCore/ARKit world tracking, plane detection, camera frames |
| `SimulatedARBackend` | Capability probe only (tests, desktop editor) | **Never presents itself as AR.** Motion is simulated and `real_ar=false`; the UI shows a clear "AR unavailable — practice fallback" message |

`ARSession.gd` refuses to show a live AR match when `PlatformAR.is_real_ar()` is false; it offers practice mode instead and states that AR is unavailable. There is no fake AR overlay.

Native return types: the plugins return plain arrays/bytes (`PackedByteArray` frame + width/height, `[x,y,z]` position, `[x,y,z,w]` quaternion). `NativeARBackend` converts them to `Vector3`/`Quaternion`, and `PlatformAR._with_texture()` builds/updates the `ImageTexture` passthrough background from RGBA bytes.

## 4. AI pipeline

`scripts/ai/VisionService.gd` (autoload):

1. `initialize_model(detection_model, pose_model)` — calls the native `AtlasVision.process_frame(rgba, w, h)` capable plugin (TFLite on Android, Core ML on iOS). If the model file is missing, the service reports `available = false` and yields **zero detections** — nothing is fabricated.
2. `process_frame(frame)` — passes RGBA bytes of the current camera frame to native inference (throttled to the configured target FPS by `PerfGovernor`), reads inference time.
3. `PersonTracker.gd` — associated detections across frames to stable tracking IDs (Hungarian-style greedy IoU + centroid matching), smooths boxes/keypoints (One Euro / EMA), keeps a short memory per track for occlusion tolerance (default 0.6 s), reacquires by appearance/position proximity.
4. `BodyPartModel.gd` — derives coverage class from visible keypoints: full body, partial body, head, arms, hands, legs, feet, upper body.
5. `TargetPolicy.gd` — a track can be targeted **only** when bound to a registered match participant with `consent_state == ACTIVE_CONSENTED`, alive, in the same match, and connected. Tracks that are not consent-bound are visible as silhouettes/markers only and cannot receive damage.
6. Privacy: frames are processed in memory on the device, are never written to disk and never uploaded. Only derived data (hit events, positions, stats) reaches the backend.

## 5. Networking

`NetworkClient` + `Protocol.gd` on the client; `gateway.ts` + `protocol.ts` server-side. See `NETWORK_PROTOCOL.md`. Combat is **server-authoritative**: clients send `position`, `fire`, `reload`; the server validates rate of fire, weapon rules, range and line of sight against its own state and broadcasts `shot_result`, `damage`, `match_event`, `match_state`, `match_end`.

Guest accounts: first connection `auth_guest` creates a guest profile and returns a signed token; profiles can be renamed. Disconnect/reconnect: the gateway keeps the seat in the room/match for a grace period; the client re-authenticates with the stored token and receives `room_state` / `match_state` to resume.

## 6. Performance and thermal management

* `PerfGovernor` (autoload) polls frame time and device thermal state (from `get_platform_info()`: Android `PowerManager` thermal status, iOS `ProcessInfo.thermalState`), and scales:
  * render resolution (`viewport` 3D scale between 0.5 and 1.0),
  * AI inference rate (target FPS 15 → 5 under thermal pressure),
  * effect density and update rate.
* Object pooling: `EffectPool.gd` recycles hit flashes/beams/decals; projectiles and UI markers reuse instances.
* Forward Mobile renderer, mono dark UI, no heavy post-processing. See `PERFORMANCE.md`.

## 7. UI

All screens are built in GDScript under `scripts/ui/` with `UIStyle.gd` (dark monochrome, white type, red/blue accents). Portrait menus, landscape gameplay, safe-area aware (`DisplayServer.get_display_safe_area()`), required safety briefing + camera consent before AR entry.

## 8. Native plugin layout

| Path | Purpose |
|---|---|
| `native/android/arcore_plugin` | Gradle project → `AtlasARCore.aar` (ARCore session, camera image → RGBA, pose, planes, intrinsics) |
| `native/android/ai_plugin` | Gradle project → `AtlasVision.aar` (TFLite person/pose inference, NNAPI/GPU/XNNPACK) |
| `native/ios/arkit_plugin` | Swift `AtlasARKit` + ObjC++ singleton bridge → `AtlasARKit.xcframework` |
| `native/ios/ai_plugin` | Swift `AtlasVision` (Vision + Core ML) + ObjC++ bridge → `AtlasVision.xcframework` |
| `addons/android_ar`, `addons/android_ai` | Godot Android plugin v2 packaging (EditorPlugin + EditorExportPlugin returning AAR paths + Maven deps) |
| `addons/ios_ar`, `addons/ios_ai` | `.gdip` plugin descriptors for Godot iOS export |
| `models/` | Model manifest, export script, runtime contract |

## 9. Project layout

```
ATLAS-AR/
  project.godot            scenes/main/main.tscn        tests/
  scripts/core|ar|ai|combat|multiplayer|players|weapons|ui|audio|gameplay|effects
  addons/android_ar|android_ai|ios_ar|ios_ai
  native/android/{arcore_plugin,ai_plugin}  native/ios/{arkit_plugin,ai_plugin}
  models/{detection,pose}  assets/{audio,materials,textures}
  backend/{src/{auth,matchmaking,rooms,combat,players,networking,db},tests}
  documentation/  tools/  build/
```
