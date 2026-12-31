#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../core"
export PATH="$HOME/.cargo/bin:$PATH"
case "${PLATFORM_NAME:-iphoneos}" in
  iphoneos) target=aarch64-apple-ios;;
  iphonesimulator) target=aarch64-apple-ios-sim;;
  *) echo "Unsupported platform"; exit 1;;
esac
rustup target add "$target"
export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-16.0}"
cargo build --locked --release --target "$target"
