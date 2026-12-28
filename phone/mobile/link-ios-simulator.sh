#!/bin/bash
set -euo pipefail
: "${W:?}" "${SIMULATOR_ID:?}" "${ORCA_SIM_PEER:?provide a simulator static archive}" "${ORCA_SIM_PEER_SHA256:?}"
[[ "$ORCA_SIM_PEER" = /* && "$ORCA_SIM_PEER" != *[[:space:]]* ]]
test "$(shasum -a 256 "$ORCA_SIM_PEER" | awk '{print $1}')" = "$ORCA_SIM_PEER_SHA256"
xcrun lipo "$ORCA_SIM_PEER" -verify_arch arm64
xcrun nm --no-llvm-bc -gU "$ORCA_SIM_PEER" > "$W/peer.symbols"
flags="$ORCA_SIM_PEER"
for symbol in _vibekits_mobile_peer_call _vibekits_mobile_peer_free; do
  grep -q " T $symbol$" "$W/peer.symbols"
  flags+=" -Wl,-u,$symbol -Wl,-exported_symbol,$symbol"
done
flags+=" -framework Security -framework CoreFoundation -framework SystemConfiguration -framework AudioToolbox -framework CoreAudio -framework Foundation -framework Network -lc++ -lz -liconv"
cd "$W/source/ios"
xcodebuild -workspace Runner.xcworkspace -scheme Runner -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=$SIMULATOR_ID" -derivedDataPath "$W/DerivedData" -jobs 2 ARCHS=arm64 ENABLE_DEBUG_DYLIB=NO DEAD_CODE_STRIPPING=YES CODE_SIGNING_ALLOWED=NO "COMPANION_PEER_LINK_FLAGS=$flags" build
bin="$W/DerivedData/Build/Products/Debug-iphonesimulator/Runner.app/Runner"
for symbol in _vibekits_mobile_peer_call _vibekits_mobile_peer_free; do
  xcrun nm -gU "$bin" | grep " T $symbol$"
done
