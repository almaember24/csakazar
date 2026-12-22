# ATLAS AR — Installation

## 1. What you need

| Component | Requirement |
|---|---|
| Godot | 4.3 stable (Forward Mobile renderer) |
| Android device | Android 8.0+ (API 24+) with ARCore support and Google Play Services for AR |
| iOS device | iOS 16.0+ with ARKit |
| Backend dev | Node.js 22.5+ (24 recommended, uses built-in `node:sqlite`) and npm |
| Backend prod | PostgreSQL 14+ (optional; SQLite works for development) |
| Android build | JDK 17, Android SDK platform 34 + build-tools 34.0.0, Godot 4.3 Android export templates |
| iOS build | macOS 14+, Xcode 15+, Godot 4.3 iOS export templates |

## 2. Open the project in Godot

1. Unzip `ATLAS_AR_Godot_Project.zip` (or `ATLAS_AR_iOS_Xcode_Project.zip` if you want the iOS export preset + plugin configs).
2. Godot 4.3 → **Import** → select `project.godot`.
3. On first open Godot imports assets and enables the addons `android_ar`, `android_ai`, `ios_ar`, `ios_ai` (Project → Project Settings → Plugins).
4. Press **F5** to run on desktop. On desktop there is no AR: the game runs the **Practice / non-AR fallback** and clearly labels it as "NO AR — PRACTICE FALLBACK".

## 3. Run the tests

```bash
godot --headless --path . --import           # import assets (first time)
godot --headless --path . res://tests/test_runner.tscn
# expected: "=== RESULT: 279 passed, 0 failed ===", exit code 0
```

Test groups cover: AR abstraction and tracking state, AI tracking/smoothing/occlusion/reacquisition, body-part classification, consent targeting policy, weapons/health/hit validation, match rules for all 5 modes, protocol encode/decode, settings/profile persistence, effect pool reuse, perf governor scaling.

## 4. Run the backend (development)

```bash
cd backend
npm install
cp .env.example .env          # optional: edit PORT, DB_DRIVER, DATABASE_URL, TOKEN_SECRET
npm test                      # 29 tests, node:test
npm run build                 # tsc -> dist/
npm start                     # or: npm run dev (tsx watch)
# http://localhost:8080/health  -> {"ok":true,"service":"atlas-ar-backend","version":"1.0.0"}
```

Client server URL: `scripts/core/Constants.gd` → `DEFAULT_SERVER_URL` (default is a placeholder `wss://atlas-ar-atlas-ar-backend.fly.dev/ws`; change it to your deployed backend URL, e.g. `ws://10.0.2.2:8080/ws` for the Android emulator, or `ws://<your-lan-ip>:8080/ws` for a phone on the same network). The URL can also be changed in-game in **Settings → Server URL**.

### Production with Postgres

```bash
# backend/.env
PORT=8080
DB_DRIVER=postgres
DATABASE_URL=postgres://user:pass@host:5432/atlas_ar
TOKEN_SECRET=<long random string>
ALLOWED_ORIGINS=https://your-site
```

`npm run build && npm start`. A `Dockerfile` is included (`docker build -t atlas-ar-backend backend && docker run -p 8080:8080 --env-file backend/.env atlas-ar-backend`). Put TLS in front (any reverse proxy); the client uses `wss://` when the URL starts with `wss://`.

## 5. Install the Android APK

`ATLAS_AR_Android.apk` is a **debug-test signed release build** (see `ANDROID_BUILD.md`):

```bash
adb install -r ATLAS_AR_Android.apk
```

or copy the APK to the device and allow "install unknown apps".

First launch flow:
1. Safety briefing → accept.
2. Camera consent → allow (required for AR; without it AR is unavailable and practice mode is offered).
3. Guest profile is created locally on first launch (name can be edited).
4. **PLAY** → choose mode; **PRACTICE** → non-AR range; **MULTIPLAYER** → rooms / quick match (needs the backend URL).

## 6. iOS

No prebuilt iOS app or IPA is shipped. See `IOS_BUILD.md` for building on a Mac with Xcode from `ATLAS_AR_iOS_Xcode_Project.zip`.

## 7. Controls

| Action | Touch | Desktop fallback (editor) |
|---|---|---|
| Aim | Move device | Mouse |
| Fire | FIRE button / tap | Left click |
| Reload | RELOAD button | R |
| Switch weapon / loadout | LOADOUT screen | 1–5 in practice |
| Pause / back | Back button | Esc |

## 8. Troubleshooting

| Symptom | Fix |
|---|---|
| "AR unavailable" on a real ARCore phone | Install/update *Google Play Services for AR*; grant camera permission; rebuild with the Gradle Android export (ARCore plugin) — see `ANDROID_BUILD.md` |
| No AI detections | Model files are not bundled. Run `models/README.md` export steps and rebuild. The game never fakes detections. |
| Multiplayer "connection failed" | Set the correct server URL in Settings; server must be reachable over `ws://`/`wss://` |
| Godot cannot find Android SDK/JDK | Editor Settings → Export → Android: set Android SDK Path and Java SDK Path (JDK 17) |
| Android build: "Could not find keystore" | Export preset → Keystore: the release keystore fields must all be set (`keys/atlas-release.keystore` is included, test-only) |
