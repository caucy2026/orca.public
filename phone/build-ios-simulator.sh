#!/bin/bash
set -euo pipefail
umask 077
source "$(dirname "$0")/../sdk/env.sh"
: "${R:?VibeKits checkout}" "${U:?Orca v1.4.323}" "${W:?fresh external build directory}" "${SESSION_NAME:?}" "${SESSION_ID:?}" "${SCOPE:?}"
export O=$(cd "$(dirname "$0")" && pwd)
export B="${B:?absolute external cache path ending in kemi-build-cache}"
[[ "$B" == /*/kemi-build-cache && "$(cd "$B" && pwd -P)" == "$B" ]] || exit 2
export X="${X:?verified native input root}" PUB_CACHE="$B/shared/pub-cache"
export PATH="$HOME/.gem/ruby/2.6.0/bin:$PATH"
test "$(dirname "$W")" = "$B" && test ! -e "$W" || exit 1
python3.12 -B "$R/tool/check_build_executor_qualification.py" --repository "$R" --session-id "$SESSION_ID" --session-name "$SESSION_NAME" --phase prebuild --scope "$SCOPE" --ack-rules 2026-10-23-v1
mkdir "$W";mkdir "$W/tmp" "$W/deps"
export TMPDIR="$W/tmp" npm_config_cache="$W/npm" CI=true
cd "$R/apps/mobile-companion"
python3.12 -B tool/prepare_monorepo_app_source.py --ref a73399b32b4293b3d67258f3c48c64521a08755c --report "$W/inputs.json" --output "$W/source"
python3.12 -B tool/stage_original_frontend.py --bundle "${VK_FRONTEND:?validated companion frontend}" --workspace "$W/source" --repository "$R" --report "$W/frontend.json"
cd "$O"
cp mobile/package*.json "$W/deps/"
(cd "$W/deps";npm ci --ignore-scripts --no-audit --no-fund)
node "$U/mobile/scripts/build-compressed-locale-catalogs.mjs"
node mobile/bundle.cjs
python3.12 -B mobile/stage-ios.py
cd "$W/source"
export COCOAPODS_DISABLE_STATS=true
flutter --no-version-check pub get
flutter --no-version-check build ios --debug --simulator --no-pub --config-only
cd ios
pod install --no-repo-update
if [[ -n "${ORCA_SIM_PEER:-}" ]]; then
  exec bash "$O/mobile/link-ios-simulator.sh"
fi
echo 'Account UI only. Provide ORCA_SIM_PEER and ORCA_SIM_PEER_SHA256 to test device connections.' >&2
xcodebuild -workspace Runner.xcworkspace -scheme Runner -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=${SIMULATOR_ID:?}" -derivedDataPath "$W/DerivedData" CODE_SIGNING_ALLOWED=NO build
