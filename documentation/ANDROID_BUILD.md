# ATLAS AR — Android build

Everything in this document was executed on Linux with Godot 4.3, JDK 17 and Android SDK 34 to
produce the released artifacts unless marked **unverified**.

## 1. Toolchain

| Tool | Version | Notes |
|---|---|---|
| Godot | 4.3 stable | Linux headless editor binary |
| JDK | 17 | `JAVA_HOME` must point to it |
| Android SDK | platform `android-34`, build-tools `34.0.0`, platform-tools | `ANDROID_HOME`/`ANDROID_SDK_ROOT` |
| Export templates | Godot 4.3 stable | placed in `~/.local/share/godot/export_templates/4.3.stable/` |
| Gradle | 8.2 (Android template wrapper) | downloaded automatically by Godot's gradle build on first use |

Godot Editor Settings → Export → Android: set `android_sdk_path` and `java_sdk_path`.

## 2. Export presets (included in `export_presets.cfg`)

| Preset | Purpose | Settings |
|---|---|---|
| `Android` | Release **APK** with native plugins | `use_gradle_build=true`, `export_format=0`, signed with `keys/atlas-release.keystore` |
| `Android AAB` | Play Store **AAB** | `use_gradle_build=true`, `export_format=1`, same keystore |
| `iOS` | Xcode project export | `export_project_only=true`, bundle `com.atlasar.game`, min iOS 16.0, ARKit + camera capability, camera usage string |

Package id: `com.atlasar.game`. Version: `1.0.0` (`version/code=1`).

### Signing key

`keys/atlas-release.keystore` — alias `atlas-ar`, store/key password `atlas-ar-signing`.
**This is a self-signed test key committed to the project for reproducible builds. Replace it with your own keystore before publishing to Google Play** (Play Console → Setup → App signing).

## 3. Native plugins

Two Android v2 Godot plugins, both compiled and packaged into the released APK:

| Plugin | Source | Built AAR (in project) | Maven dependencies declared by export plugin |
|---|---|---|---|
| `AtlasARCore` (ARCore) | `native/android/arcore_plugin/plugin/src/main/java/com/atlasar/arcore/AtlasARCorePlugin.kt` | `addons/android_ar/bin/release/AtlasARCore.aar` | `com.google.ar:core:1.42.0`, `androidx.core:core-ktx:1.12.0`, `androidx.activity:activity-ktx:1.8.2` |
| `AtlasVision` (TFLite) | `native/android/ai_plugin/plugin/src/main/java/com/atlasar/vision/AtlasVisionPlugin.kt` | `addons/android_ai/bin/release/AtlasVision.aar` | `org.tensorflow:tensorflow-lite:2.14.0`, `org.tensorflow:tensorflow-lite-gpu:2.14.0` |

Godot packaging: `addons/android_ar/export_plugin.gd` and `addons/android_ai/export_plugin.gd` are `EditorPlugin`s that register an inner `EditorExportPlugin` implementing `_supports_platform`, `_get_android_libraries(platform, debug)` (returns `android_ar/bin/<debug|release>/AtlasARCore.aar` relative to `res://addons/`), `_get_android_dependencies`, and `_get_android_manifest_element_contents` (CAMERA permission, `android.hardware.camera.ar` feature not required).

Rebuild the AARs (from `native/android/<plugin>`):

```bash
export JAVA_HOME=/path/to/jdk-17 ANDROID_HOME=/path/to/android-sdk
gradle --no-daemon :plugin:assembleRelease
cp plugin/build/outputs/aar/plugin-release.aar ../../addons/android_ar/bin/release/AtlasARCore.aar   # arcore_plugin
cp plugin/build/outputs/aar/plugin-release.aar ../../addons/android_ai/bin/release/AtlasVision.aar  # ai_plugin
```

Both AARs were compiled successfully in the build sandbox (Gradle 8.2, AGP 8.2.1, Kotlin 1.9.22).

## 4. Build commands

```bash
export JAVA_HOME=/path/to/jdk-17
export ANDROID_HOME=/path/to/android-sdk ANDROID_SDK_ROOT=/path/to/android-sdk
export PATH=$JAVA_HOME/bin:$PATH
GODOT=godot   # 4.3 stable

godot --headless --path . --import

# Release APK (gradle build + native plugins)
godot --headless --path . --export-release "Android" build/ATLAS_AR_Android.apk

# Release AAB (gradle build + native plugins)
godot --headless --path . --export-release "Android AAB" build/ATLAS_AR_Android.aab
```

Gotchas already handled in this project:

* `android/.gdignore` and `android/build/.gdignore` prevent Godot from generating `.import` files inside the Gradle template directory (which broke `:mergeReleaseResources`).
* `android/.build_version` must contain `4.3.stable` so the Godot Gradle plugin downloads matching artifacts.
* Release presets must contain the complete keystore trio (`keystore/release`, `keystore/release_user`, `keystore/release_password`).

## 5. Verify the artifact

```bash
BT=$ANDROID_HOME/build-tools/34.0.0
$BT/apksigner verify --verbose --print-certs build/ATLAS_AR_Android.apk
$BT/aapt2 dump badging build/ATLAS_AR_Android.apk | head -5
```

Check: `package: name='com.atlasar.game' versionCode='1' versionName='1.0.0'`, `uses-permission: android.permission.CAMERA`, `uses-feature: android.hardware.camera.ar` (required=false), `native-code: arm64-v8a` (and other ABIs present in template), and that the APK contains `libgdcore`/`classes*.dex` with `com.atlasar.arcore.AtlasARCorePlugin` and `com.atlasar.vision.AtlasVisionPlugin`.

## 6. What is NOT verified

The sandbox has no physical Android device and no hardware-accelerated emulator (gVisor, no KVM). Therefore:

* The APK was **not installed or run on a device**. ARCore session, camera frames, model inference, touch UI and multiplayer were not exercised at runtime on Android.
* ARCore runtime behavior (permission prompts, frame timestamps, plane materials) and TFLite inference speed are **unverified on hardware**.
* AI detections require model files not bundled in the release (`models/README.md`). Without them the vision plugin loads but reports no detections (and `initialize_model` returns false).
