#!/bin/bash
set -euo pipefail
umask 077
: "${R:?VibeKits checkout}" "${U:?Orca v1.4.323 checkout}" "${W:?new external build root}" "${X:?validated Harmony native inputs}" "${SDK:?Flutter OH}" "${CLI:?DevEco CLI}" "${JAVA_HOME:?}" "${SESSION_NAME:?}" "${SESSION_ID:?}" "${SCOPE:?}"
export O=$(cd "$(dirname "$0")" && pwd)
export M=/Applications/Orca.app/Contents/Resources/app.asar.unpacked/out/mobile-web
export B="${B:?absolute external cache path ending in kemi-build-cache}"
[[ "$B" == /*/kemi-build-cache && "$(cd "$B" && pwd -P)" == "$B" ]] || exit 2
test "$(git -C "$U" rev-parse HEAD)" = d0ea8932dcc60124d16507afa9c7b3b31a541d27
test "$(git -C "$SDK" rev-parse HEAD)" = eea47c62cc5ff1000db068306ffe7279d53e889b
test "$(dirname "$W")" = "$B" && test ! -e "$W" || exit 1
codesign --verify --deep --strict /Applications/Orca.app
python3.12 -B "$R/tool/check_build_executor_qualification.py" --repository "$R" --session-id "$SESSION_ID" --session-name "$SESSION_NAME" --phase prebuild --scope "$SCOPE" --ack-rules 2026-10-23-v1
mkdir "$W"; mkdir "$W/tmp" "$W/deps"
export TMPDIR="$W/tmp" PUB_CACHE="$B/shared/pub-cache" HVIGOR_USER_HOME="$W/hvigor-home" DEVECO_NODE_HOME="$CLI/tool/node" DEVECO_SDK_HOME="$CLI/sdk" OHOS_SDK_HOME="$CLI/sdk" HOS_SDK_HOME="$CLI/sdk" OHOS_NDK_HOME="$CLI/sdk/default/openharmony" npm_config_cache="$W/npm-cache" CI=true FLUTTER_SUPPRESS_ANALYTICS=true
export PATH="$SDK/bin:$CLI/bin:$CLI/tool/node/bin:$JAVA_HOME/bin:$PATH"
cd "$R/apps/mobile-companion"
python3.12 -B tool/prepare_monorepo_app_source.py --ref a73399b32b4293b3d67258f3c48c64521a08755c --report "$W/inputs.json" --output "$W/source"
python3.12 -B tool/stage_original_frontend.py --bundle "${VK_FRONTEND:?validated companion frontend}" --workspace "$W/source" --repository "$R" --report "$W/frontend.json"
python3.12 -B tool/prepare_harmony_webview.py --checkout "$B/vibekits-companion/flutter-ohos-webview-5a9d005" --workspace "$W/source"
cd "$O"
cp mobile/package*.json "$W/deps/"
(cd "$W/deps"; npm ci --ignore-scripts --no-audit --no-fund)
node "$U/mobile/scripts/build-compressed-locale-catalogs.mjs"
node mobile/bundle.cjs
python3.12 -B mobile/stage.py
python3.12 -B mobile/route.py
cd "$W/source"
flutter --no-version-check pub get --offline
flutter --no-version-check build hap --release --no-pub --no-codesign --target-platform ohos-arm64 --target lib/main.dart
