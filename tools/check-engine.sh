#!/usr/bin/env bash
# Java-only compatibility checks: no Gradle or Android dependencies.
set -euo pipefail
cd "$(dirname "$0")/.."
out=build/reference-test
mkdir -p "$out"
javac -encoding UTF-8 -d "$out" \
  android/app/src/main/java/org/offline/pixelshuffle/PixelEngine.java \
  test/engine/EngineTest.java
java -Xmx512m -cp "$out" org.offline.pixelshuffle.EngineTest test/engine/vectors.tsv
