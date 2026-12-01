#!/usr/bin/env bash
set -euo pipefail

# Đóng gói YunConnect.app thành file cài đặt YunConnect-<version>.dmg trên macOS
# (kèm phím tắt kéo-thả vào /Applications và ký ad-hoc sạch không chứa entitlement bị AMFI chặn).

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export PATH="$HOME/.cargo/bin:$PATH"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Lỗi: Chưa tìm thấy Xcode đầy đủ trên máy." >&2
  exit 1
fi

VERSION="$(grep -E '^version:' pubspec.yaml | head -n1 | sed -E 's/^version:[[:space:]]*([^+[:space:]]+).*/\1/')"
if [[ -z "$VERSION" ]]; then
  VERSION="2.0.0"
fi

mkdir -p dist

# Biên dịch lõi Rust thành libyunconnect_core.dylib (universal nếu đủ cả arm64 + x86_64).
INSTALLED_TARGETS="$(rustup target list --installed)"
RUST_DYLIB_TEMP="$(mktemp -d)"
if echo "$INSTALLED_TARGETS" | grep -qx "aarch64-apple-darwin" && echo "$INSTALLED_TARGETS" | grep -qx "x86_64-apple-darwin"; then
  cargo build --manifest-path rust/yunconnect_core/Cargo.toml --target aarch64-apple-darwin --release
  cargo build --manifest-path rust/yunconnect_core/Cargo.toml --target x86_64-apple-darwin --release
  lipo -create \
    rust/yunconnect_core/target/aarch64-apple-darwin/release/libyunconnect_core.dylib \
    rust/yunconnect_core/target/x86_64-apple-darwin/release/libyunconnect_core.dylib \
    -output "$RUST_DYLIB_TEMP/libyunconnect_core.dylib"
else
  cargo build --manifest-path rust/yunconnect_core/Cargo.toml --release
  cp rust/yunconnect_core/target/release/libyunconnect_core.dylib "$RUST_DYLIB_TEMP/libyunconnect_core.dylib"
fi
install_name_tool -id "@rpath/libyunconnect_core.dylib" "$RUST_DYLIB_TEMP/libyunconnect_core.dylib"

flutter build macos --release

APP_BUNDLE="build/macos/Build/Products/Release/YunConnect.app"
if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "Lỗi: Không tìm thấy $APP_BUNDLE sau khi build." >&2
  rm -rf "$RUST_DYLIB_TEMP"
  exit 1
fi

mkdir -p "$APP_BUNDLE/Contents/Frameworks"
cp "$RUST_DYLIB_TEMP/libyunconnect_core.dylib" "$APP_BUNDLE/Contents/Frameworks/libyunconnect_core.dylib"
rm -rf "$RUST_DYLIB_TEMP"

codesign --force --sign - "$APP_BUNDLE/Contents/Frameworks/libyunconnect_core.dylib"
codesign --force --deep --sign - \
  --entitlements "macos/Runner/Release.entitlements" \
  "$APP_BUNDLE"

STAGING_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGING_DIR"' EXIT

cp -R "$APP_BUNDLE" "$STAGING_DIR/YunConnect.app"
ln -s /Applications "$STAGING_DIR/Applications"

DEST_DMG="dist/YunConnect-${VERSION}.dmg"
hdiutil create \
  -volname "YunConnect" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DEST_DMG"

echo "Đã đóng gói macOS DMG: $DEST_DMG"
