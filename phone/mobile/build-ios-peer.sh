#!/bin/bash
# Use a disposable copy of the full native tree and simulator-built inputs.
set -euo pipefail
: "${NATIVE_COPY:?fresh copy including client and shared}" "${VCPKG_ROOT:?simulator root}" "${SIM_SODIUM:?absolute simulator libsodium.a}" "${CARGO_TARGET_DIR:?isolated Cargo output}" "${TMPDIR:?}"
here="$(cd "$(dirname "$0")" && pwd)"
cd "$NATIVE_COPY/client"
test ! -e .git && test ! -e ../.git
[[ "$B" == /*/kemi-build-cache && "$(cd "$B" && pwd -P)" == "$B" ]] || exit 2
case "$(pwd -P)" in "${B:?external cache root}"/*/client) ;; *) exit 2;; esac
test "$(shasum -a 256 src/harness_mobile_account_peer.rs | awk '{print $1}')" = 6e99fae992cb75943457b04f28980db6eab04688dab02fb44a152d1d385f2cf6
test "$(shasum -a 256 Cargo.lock | awk '{print $1}')" = c2718bacf4ef603a0218527a5f134770631cfddd6cbab08570442f26391bf9be
for a in "$VCPKG_ROOT"/installed/arm64-ios/lib/{libvpx,libyuv,libopus,libjpeg}.a "$SIM_SODIUM"; do
  xcrun lipo "$a" -verify_arch arm64
  xcrun otool -l "$a" | awk '/LC_VERSION_MIN_/ {bad=1} $1=="platform" {seen++; if ($2!=7) bad=1} END{exit (bad||!seen)}'
done
unset SODIUM_LIB_DIR
export CARGO_PROFILE_DEV_DEBUG=0 CARGO_BUILD_JOBS=3 IPHONEOS_DEPLOYMENT_TARGET=15.0
export LIBCLANG_PATH="$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain/usr/lib"
export COREAUDIO_SDK_PATH="$(xcrun -sdk iphonesimulator --show-sdk-path)"
export BINDGEN_EXTRA_CLANG_ARGS="-target arm64-apple-ios15.0-simulator -isysroot $COREAUDIO_SDK_PATH"
python3 -B res/with-cluster-config.py --check
patch -p1 < "$here/ios-simulator-stack.patch"
printf '\n[target.aarch64-apple-ios-sim.sodium]\nrustc-link-search=["native=%s"]\nrustc-link-lib=["static=sodium"]\n' "$(dirname "$SIM_SODIUM")" >> .cargo/config.toml
python3 -B res/with-cluster-config.py -- cargo rustc --crate-type staticlib --offline --locked --target aarch64-apple-ios-sim --features flutter --lib
shasum -a 256 "$CARGO_TARGET_DIR/aarch64-apple-ios-sim/debug/liblibrustdesk.a"
