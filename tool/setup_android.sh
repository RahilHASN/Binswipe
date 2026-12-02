#!/usr/bin/env bash
# Generates android/ (if missing) with `flutter create`, then applies Clearlane's
# manifest, minSdk 24 and launcher icons. Safe to run repeatedly.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d android ]; then
  tmp="$(mktemp -d)"
  flutter create --platforms=android --org dev.clearlane --project-name clearlane "$tmp/scaffold" > /dev/null
  cp -r "$tmp/scaffold/android" ./android
  rm -rf "$tmp"
fi

cp tool/AndroidManifest.xml android/app/src/main/AndroidManifest.xml

for f in android/app/build.gradle.kts android/app/build.gradle; do
  if [ -f "$f" ]; then
    sed -E -i 's/minSdk(Version)?[ =]+flutter\.minSdkVersion/minSdk = 24/' "$f"
  fi
done

flutter pub get
dart run flutter_launcher_icons
