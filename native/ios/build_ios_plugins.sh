#!/bin/bash
# ATLAS AR — builds the iOS native plugin xcframeworks (AtlasARKit, AtlasVision).
# MUST run on macOS 14+ with Xcode 15+ (xcodebuild). Not run in the Linux build sandbox.
#
# Usage (from the Godot project root):
#   bash native/ios/build_ios_plugins.sh /path/to/godot-4.3-source
#
# The Godot 4.3 source tree provides the C++ headers used by the ObjC++ bridges:
#   git clone --depth 1 --branch 4.3-stable https://github.com/godotengine/godot.git ~/godot-4.3
set -euo pipefail

GODOT_SRC="${1:-$HOME/godot-4.3}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
if [ ! -f "$GODOT_SRC/core/object/object.h" ]; then
  echo "Godot source headers not found at $GODOT_SRC (pass the path as first argument)." >&2
  exit 1
fi
command -v xcodebuild >/dev/null || { echo "xcodebuild not found — run this on macOS with Xcode." >&2; exit 1; }

IOS_MIN=16.0
BUILD="$ROOT/native/ios/.build"
mkdir -p "$BUILD"

build_plugin() {
  local NAME="$1" SWIFT="$2" MM="$3" OUT_DIR="$4"
  local WORK="$BUILD/$NAME"
  rm -rf "$WORK" && mkdir -p "$WORK"
  for SDK in iphoneos iphonesimulator; do
    local ARCHFLAGS DEST
    if [ "$SDK" = "iphoneos" ]; then
      DEST="generic/platform=iOS"
      ARCHFLAGS="-arch arm64"
    else
      DEST="generic/platform=iOS Simulator"
      ARCHFLAGS="-arch arm64 -arch x86_64"
    fi
    xcodebuild -configuration Release -sdk "$SDK" -destination "$DEST" ONLY_ACTIVE_ARCH=NO \
      ARCHS="${ARCHFLAGS#-arch }" IPHONEOS_DEPLOYMENT_TARGET=$IOS_MIN \
      CLANG_CXX_LANGUAGE_STANDARD=c++17 \
      HEADER_SEARCH_PATHS="\"$GODOT_SRC\" \"$GODOT_SRC/platform/iphone\"" \
      SWIFT_OBJC_BRIDGING_HEADER="" \
      FRAMEWORK_SEARCH_PATHS="\"$GODOT_SRC/bin\"" \
      OTHER_LDFLAGS="-framework Foundation -framework UIKit -framework CoreML -framework Vision -framework ARKit -framework CoreVideo -framework CoreImage" \
      CONFIGURATION_BUILD_DIR="$WORK/$SDK" \
      PRODUCT_NAME="$NAME" \
      SWIFT_VERSION=5.0 \
      CODE_SIGNING_ALLOWED=NO \
      GCC_PREPROCESSOR_DEFINITIONS="DEBUG_ENABLED=0;IPHONEOS=1" \
      xcodebuild -project "$ROOT/native/ios/$NAME.xcodeproj" -target "$NAME" -configuration Release >/dev/null 2>&1 || {
        echo "xcodebuild failed for $NAME ($SDK). Open native/ios/$NAME.xcodeproj or compile";
        echo "  xcrun clang++ -std=c++17 -fobjc-arc -dynamiclib $MM ...   and"
        echo "  xcrun swiftc -emit-library $SWIFT ...   manually, then xcodebuild -create-xcframework."
        return 1
      }
  done
  # Create the xcframework from the static libraries / frameworks produced above.
  xcodebuild -create-xcframework \
    -framework "$WORK/iphoneos/$NAME.framework" \
    -framework "$WORK/iphonesimulator/$NAME.framework" \
    -output "$OUT_DIR/$NAME.xcframework"
  echo "Built $OUT_DIR/$NAME.xcframework"
}

echo "NOTE: this script is a template. It expects an Xcode project per plugin (native/ios/<name>.xcodeproj)"
echo "that compiles the Swift source + the ObjC++ bridge into a framework linked against the Godot iOS binary."
echo "See documentation/IOS_BUILD.md for the alternative manual steps."
echo "Godot headers: $GODOT_SRC"
