#!/usr/bin/env bash
# Standard checks use only Flutter and javac. --android also runs Robolectric.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -gt 1 || ( $# -eq 1 && "${1:-}" != --android ) ]]; then
  echo 'Usage: tools/check.sh [--android]' >&2
  exit 2
fi
if [[ -n "${FLUTTER_ROOT:-}" ]]; then
  export PATH="$FLUTTER_ROOT/bin:$PATH"
fi
if [[ "${1:-}" == --android ]]; then
  : "${FLUTTER_ROOT:?Set FLUTTER_ROOT to your Flutter SDK}"
  export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
  : "${ANDROID_HOME:?Set ANDROID_HOME to your Android SDK}"
fi

flutter pub get
dart format --set-exit-if-changed --output=none lib test
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --reporter expanded
bash tools/check-engine.sh

if [[ "${1:-}" == --android ]]; then
  engine="$(tr -d '[:space:]' < "$FLUTTER_ROOT/bin/internal/engine.version")"
  args=("-PengineRevision=$engine")
  if [[ -n "${ROBOLECTRIC_SDK_DIR:-}" ]]; then
    args+=("-PtestSdkDir=$ROBOLECTRIC_SDK_DIR")
  fi
  cd android
  # Leave enough room for the native graphics test worker on a small machine.
  "${GRADLE_CMD:-./gradlew}" --no-daemon --console plain --max-workers=1 \
    '-Dorg.gradle.jvmargs=-Xmx385m -XX:MaxMetaspaceSize=262m -XX:+UseSerialGC -XX:TieredStopAtLevel=1 -XX:ActiveProcessorCount=2 -Dfile.encoding=UTF-8' \
    -c stage.settings.gradle "${args[@]}" :app:testDebugUnitTest
fi
