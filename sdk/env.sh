# Source from a Bash build script. All SDK data comes from the pinned checkout.
export O="$(cd "$(dirname "${BASH_SOURCE[0]}")/../phone" && pwd -P)"
export R="$(dirname "$O")/sdk/vibekits"
export X="$R/apps/orca-sdk" U="$(dirname "$O")/upstream"
export M="$X/mobile-web" VK_FRONTEND="$X/frontend"
export VK_CLUSTER_DEFINES="$X/android/cluster.json"
export VCPKG_ROOT="$X/ios/vcpkg" SIM_SODIUM="$X/ios/sodium/lib/libsodium.a"
python3 -B "$(dirname "$O")/sdk/check.py" || return 1
ORCA_MOBILE_REF="$(python3 -B "$(dirname "$O")/sdk/check.py" --print-ref)" || return 1
export ORCA_MOBILE_REF
