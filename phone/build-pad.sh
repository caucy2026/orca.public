#!/bin/bash
set -euo pipefail
umask 077
: "${R:?VibeKits checkout}" "${U:?Orca v1.4.323}" "${W:?fresh external build directory}" "${JAVA_HOME:?}" "${ANDROID_HOME:?}" "${SESSION_NAME:?}" "${SESSION_ID:?}" "${SCOPE:?}"
export O=$(cd "$(dirname "$0")" && pwd)
export M=/Applications/Orca.app/Contents/Resources/app.asar.unpacked/out/mobile-web
export B="${B:?absolute external cache path ending in kemi-build-cache}"
[[ "$B" == /*/kemi-build-cache && "$(cd "$B" && pwd -P)" == "$B" ]] || exit 2
export X="${X:?verified native input root}" PUB_CACHE="$B/shared/pub-cache" ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$B/shared/flutter-sdk/bin:$JAVA_HOME/bin:$ANDROID_HOME/build-tools/36.0.0:$PATH"
test "$(dirname "$W")" = "$B" && test ! -e "$W" || exit 1
test "$(git -C "$U" rev-parse HEAD)" = d0ea8932dcc60124d16507afa9c7b3b31a541d27
codesign --verify --deep --strict /Applications/Orca.app
python3.12 -B "$R/tool/check_build_executor_qualification.py" --repository "$R" --session-id "$SESSION_ID" --session-name "$SESSION_NAME" --phase prebuild --scope "$SCOPE" --ack-rules 2026-10-23-v1
mkdir "$W";mkdir "$W/tmp" "$W/deps"
export TMPDIR="$W/tmp" GRADLE_USER_HOME="$W/gradle" npm_config_cache="$W/npm" CI=true
cd "$R/apps/mobile-companion"
python3.12 -B tool/prepare_monorepo_app_source.py --ref a73399b32b4293b3d67258f3c48c64521a08755c --report "$W/inputs.json" --output "$W/source"
python3.12 -B tool/stage_original_frontend.py --bundle "${VK_FRONTEND:?validated companion frontend}" --workspace "$W/source" --repository "$R" --report "$W/frontend.json"
cd "$O"
cp mobile/package*.json "$W/deps/"
(cd "$W/deps";npm ci --ignore-scripts --no-audit --no-fund)
node "$U/mobile/scripts/build-compressed-locale-catalogs.mjs"
node mobile/bundle.cjs
python3.12 -B mobile/stage-pad.py
mkdir -p "$W/gradle/caches"
cp -cR "$B/shared/gradle-home/caches/modules-2" "$W/gradle/caches/"
python3.12 -B - <<'PY'
import os
from pathlib import Path
w=Path(os.environ['W'])
for i in (w/'gradle/caches/modules-2/files-2.1').glob('*/*/*/*/*'):
 if not i.is_file():continue
 group,name,v,h,fn=i.parts[-5:]
 d=w/'maven'/group.replace('.','/')/name/v/fn
 d.parent.mkdir(parents=True,exist_ok=True)
 if not d.exists():d.symlink_to(i)
PY
cd "$W/source"
sed -i '' '3i\
        maven { url = uri(System.getenv("W") + "/maven") }
' android/build.gradle.kts
flutter --no-version-check pub get --offline
flutter --no-version-check build apk --profile --config-only --no-pub --target-platform android-arm64
cd android
g="$B/shared/gradle-home/wrapper/dists/gradle-8.14.3-bin/cv11ve7ro1n3o1j4so8xd9n66/gradle-8.14.3/bin/gradle"
"$g" --offline --no-daemon -Ptarget-platform=android-arm64 -Ptarget="$W/source/lib/main.dart" -Ptree-shake-icons=false assembleProfile
apksigner verify ../build/app/outputs/flutter-apk/app-profile.apk
