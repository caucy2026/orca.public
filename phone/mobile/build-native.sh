#!/bin/bash
set -euo pipefail
umask 077
: "${X:?verified OHOS native 737 inputs}" "${B:?external build cache}" "${CLI:?DevEco CLI}" "${root:?new native build workspace}"
O=$(cd "$(dirname "$0")/.." && pwd)
test "$(dirname "$root")" = "$B" && test ! -e "$root" || exit 1
mkdir -p "$root/tmp"
export root TMPDIR="$root/tmp" s="$B/shared" r="$B/vibekits-companion" ndk="$CLI/sdk/default/openharmony/native" py="$(command -v python3.12)"
export RUSTUP_HOME="$r/ohos-rustup" CARGO_HOME="$s/cargo-home" RUSTUP_TOOLCHAIN=1.90.0 CARGO_TARGET_DIR="$root/target"
export PATH="$ndk/build-tools/cmake/bin:$RUSTUP_HOME/toolchains/1.90.0-aarch64-apple-darwin/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
export SSLDIR="$X/target/aarch64-unknown-linux-ohos/debug/build/openssl-sys-66aca3ae7fcdf644/out/openssl-build/install/lib"
test -s "$SSLDIR/libssl.a"
cp -cR "$X/source" "$root/source"
ln -s "$X/deps" "$root/deps"
ln -s "$X/vcpkg" "$root/vcpkg"
cp -cR "$X/target" "$root/target"
(cd "$root/source/client"; patch -p1 < "$O/mobile/ohos-orca-identity.patch")
bash "$X/link660.sh"
"$ndk/llvm/bin/llvm-strip" --strip-all -o "$root/liblibrustdesk.so" "$root/target/aarch64-unknown-linux-ohos/debug/liblibrustdesk.so"
"$ndk/llvm/bin/llvm-readelf" -h "$root/liblibrustdesk.so" |grep AArch64
test "$(shasum -a 256 "$root/liblibrustdesk.so"|awk '{print $1}')" = "$(cat "$O/mobile/native.sha256")"
mkdir -p "$O/artifacts"
cp "$root/liblibrustdesk.so" "$O/artifacts/"
