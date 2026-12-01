#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="$(grep -E '^version:' pubspec.yaml | head -n1 | sed -E 's/^version:[[:space:]]*([^+[:space:]]+).*/\1/')"
if [[ -z "$VERSION" ]]; then
  VERSION="1.0.0"
fi

mkdir -p dist

bash scripts/build_rust_android.sh
flutter build apk --release

SRC_APK="build/app/outputs/flutter-apk/app-release.apk"
DEST_APK="dist/YunConnect-${VERSION}.apk"
cp "$SRC_APK" "$DEST_APK"

echo "Đã đóng gói Android APK: $DEST_APK"
