#!/usr/bin/env bash
set -euo pipefail

# Biên dịch lõi Rust `yunconnect_core` cho Android (.so vào android/app/src/main/jniLibs/).
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export PATH="$HOME/.cargo/bin:$PATH"

find_ndk() {
  if [[ -n "${ANDROID_NDK_HOME:-}" && -d "${ANDROID_NDK_HOME}" ]]; then
    echo "$ANDROID_NDK_HOME"
    return 0
  fi
  if [[ -n "${ANDROID_NDK_ROOT:-}" && -d "${ANDROID_NDK_ROOT}" ]]; then
    echo "$ANDROID_NDK_ROOT"
    return 0
  fi
  local sdk_candidates=(
    "${ANDROID_HOME:-}"
    "${ANDROID_SDK_ROOT:-}"
    "$HOME/Library/Android/sdk"
    "/usr/local/lib/android/sdk"
  )
  for sdk in "${sdk_candidates[@]}"; do
    if [[ -n "$sdk" && -d "$sdk/ndk" ]]; then
      local latest
      latest="$(ls -1 "$sdk/ndk" | sort -V | tail -n1 || true)"
      if [[ -n "$latest" && -d "$sdk/ndk/$latest" ]]; then
        echo "$sdk/ndk/$latest"
        return 0
      fi
    fi
  done
  return 1
}

NDK_DIR="$(find_ndk || true)"
if [[ -z "$NDK_DIR" ]]; then
  echo "Lỗi: Không tìm thấy Android NDK (ANDROID_NDK_HOME hoặc sdk/ndk)." >&2
  exit 1
fi

HOST_OS="$(uname -s)"
HOST_ARCH="$(uname -m)"
if [[ "$HOST_OS" == "Darwin" ]]; then
  if [[ "$HOST_ARCH" == "arm64" ]] && [[ -d "$NDK_DIR/toolchains/llvm/prebuilt/darwin-arm64" ]]; then
    PREBUILT="$NDK_DIR/toolchains/llvm/prebuilt/darwin-arm64/bin"
  else
    PREBUILT="$NDK_DIR/toolchains/llvm/prebuilt/darwin-x86_64/bin"
  fi
else
  PREBUILT="$NDK_DIR/toolchains/llvm/prebuilt/linux-x86_64/bin"
fi

if [[ ! -d "$PREBUILT" ]]; then
  echo "Lỗi: Không tìm thấy toolchain NDK tại $PREBUILT" >&2
  exit 1
fi

INSTALLED_TARGETS="$(rustup target list --installed)"

build_abi() {
  local rust_target="$1"
  local abi_dir="$2"
  local cc_bin="$3"

  if ! echo "$INSTALLED_TARGETS" | grep -qx "$rust_target"; then
    echo "Bỏ qua target chưa cài: $rust_target (chạy 'rustup target add $rust_target' nếu cần)"
    return 0
  fi

  local upper_triple
  upper_triple="$(echo "$rust_target" | tr '[:lower:]-' '[:upper:]_')"
  local lower_triple
  lower_triple="$(echo "$rust_target" | tr '-' '_')"

  echo "Biên dịch yunconnect_core cho $rust_target ($abi_dir)..."
  env \
    "CC_${lower_triple}=${PREBUILT}/${cc_bin}" \
    "AR_${lower_triple}=${PREBUILT}/llvm-ar" \
    "CARGO_TARGET_${upper_triple}_LINKER=${PREBUILT}/${cc_bin}" \
    cargo build --manifest-path rust/yunconnect_core/Cargo.toml --target "$rust_target" --release

  mkdir -p "android/app/src/main/jniLibs/${abi_dir}"
  cp "rust/yunconnect_core/target/${rust_target}/release/libyunconnect_core.so" \
     "android/app/src/main/jniLibs/${abi_dir}/libyunconnect_core.so"
}

build_abi "aarch64-linux-android" "arm64-v8a" "aarch64-linux-android24-clang"
build_abi "armv7-linux-androideabi" "armeabi-v7a" "armv7a-linux-androideabi24-clang"
build_abi "x86_64-linux-android" "x86_64" "x86_64-linux-android24-clang"

echo "Đã đóng gói libyunconnect_core.so vào android/app/src/main/jniLibs/"
