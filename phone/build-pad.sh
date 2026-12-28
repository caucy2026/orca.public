#!/bin/bash
set -euo pipefail
umask 077
source "$(dirname "$0")/../sdk/env.sh"
: "${R:?VibeKits checkout}" "${U:?Orca v1.4.323}" "${W:?fresh external build directory}" "${JAVA_HOME:?}" "${ANDROID_HOME:?}" "${SESSION_NAME:?}" "${SESSION_ID:?}" "${SCOPE:?}"
export O=$(cd "$(dirname "$0")" && pwd)
export B="${B:?absolute external cache path ending in kemi-build-cache}"
[[ "$B" == /*/kemi-build-cache && "$(cd "$B" && pwd -P)" == "$B" ]] || exit 2
export X="${X:?verified native input root}" PUB_CACHE="$B/shared/pub-cache" ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/build-tools/36.0.0:$PATH"
test "$(dirname "$W")" = "$B" && test ! -e "$W" || exit 1
python3.12 -B "$R/tool/check_build_executor_qualification.py" --repository "$R" --session-id "$SESSION_ID" --session-name "$SESSION_NAME" --phase prebuild --scope "$SCOPE" --ack-rules 2026-10-23-v1
mkdir "$W";mkdir "$W/tmp" "$W/deps"
export TMPDIR="$W/tmp" GRADLE_USER_HOME="${GRADLE_USER_HOME:-$W/gradle}" npm_config_cache="$W/npm" CI=true
cd "$R/apps/mobile-companion"
python3.12 -B tool/prepare_monorepo_app_source.py --ref a73399b32b4293b3d67258f3c48c64521a08755c --report "$W/inputs.json" --output "$W/source"
python3.12 -B tool/stage_original_frontend.py --bundle "${VK_FRONTEND:?validated companion frontend}" --workspace "$W/source" --repository "$R" --report "$W/frontend.json"
cd "$O"
cp mobile/package*.json "$W/deps/"
(cd "$W/deps";npm ci --ignore-scripts --no-audit --no-fund)
node "$U/mobile/scripts/build-compressed-locale-catalogs.mjs"
node mobile/bundle.cjs
python3.12 -B "$O/../sdk/paths.py" pad
export VK_PAD_NATIVE_MANIFEST="$W/native-component-input.json"
python3.12 -B mobile/stage-pad.py
cd "$W/source"
flutter --no-version-check pub get
flutter --no-version-check build apk --profile --no-pub --target-platform android-arm64 --target lib/main.dart
"$ANDROID_HOME/build-tools/36.0.0/apksigner" verify build/app/outputs/flutter-apk/app-profile.apk
