#!/usr/bin/env bash
# CPU/RAM-friendly release: complete Flutter's two AOT builds, then run AGP/R8, not both at once.
# Linux / macOS. Requires: Flutter 3.38.9, Java 17/21, SDK 36, unzip, LLVM's llvm-strip.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${FLUTTER_ROOT:?Set FLUTTER_ROOT to your Flutter SDK}"
: "${ANDROID_HOME:=${ANDROID_SDK_ROOT:-}}"
: "${ANDROID_HOME:?Set ANDROID_HOME to your Android SDK}"
export ANDROID_HOME
FLUTTER="$FLUTTER_ROOT/bin/flutter"
ENGINE="$(tr -d '[:space:]' < "$FLUTTER_ROOT/bin/internal/engine.version")"
: "${STRIP:=llvm-strip}"
command -v "$STRIP" >/dev/null || { echo 'Set STRIP to the full path of an llvm-strip binary (for example the Android NDK one).' >&2; exit 2; }
: "${GRADLE_CMD:=./gradlew}"
if [ ! -f android/local.properties ]; then
  printf 'sdk.dir=%s\nflutter.sdk=%s\n' "$ANDROID_HOME" "$FLUTTER_ROOT" >android/local.properties
fi
if [ ! -f "$FLUTTER_ROOT/bin/cache/artifacts/engine/android-arm-release/flutter.jar" ] ||
   [ ! -f "$FLUTTER_ROOT/bin/cache/artifacts/engine/android-arm64-release/flutter.jar" ]; then
  "$FLUTTER" precache --android
fi
"$FLUTTER" pub get
"$FLUTTER" assemble --output=build/compiled --resource-pool-size=1 \
  -dTargetPlatform=android -dTargetFile=lib/main.dart -dBuildMode=release \
  -dTreeShakeIcons=true -dDartObfuscation=false -dTrackWidgetCreation=false -dMinSdkVersion=24 \
  android_aot_bundle_release_android-arm64 android_aot_bundle_release_android-arm
stage=build/aotPackage
rm -rf "$stage"
mkdir -p "$stage/assets"
cp -R build/compiled/flutter_assets "$stage/assets/"
for spec in arm64:arm64-v8a arm:armeabi-v7a; do
  arch=${spec%:*}; abi=${spec#*:}
  mkdir -p "$stage/lib/$abi"
  so="$stage/lib/$abi/libflutter.so"
  unzip -p "$FLUTTER_ROOT/bin/cache/artifacts/engine/android-$arch-release/flutter.jar" "lib/$abi/libflutter.so" >"$so"
  "$STRIP" --strip-unneeded "$so"
  cp "build/compiled/$abi/app.so" "$stage/lib/$abi/libapp.so"
done
(
  cd android
  "$GRADLE_CMD" --no-daemon --console plain --max-workers=1 \
    '-Dorg.gradle.jvmargs=-Xmx760m -XX:MaxMetaspaceSize=300m -XX:+UseSerialGC -XX:ActiveProcessorCount=2 -Dfile.encoding=UTF-8' \
    -PengineRevision="$ENGINE" -c stage.settings.gradle :app:assembleRelease
)
find build/app/outputs/apk/release -name '*.apk' -print
