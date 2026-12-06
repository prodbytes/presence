#!/usr/bin/env bash
# Installs a release build on the iPhone paired with this Mac and starts it:
# `bash scripts/ios-install.sh` or `devbox run ios-release` (on the host:
# Xcode and its devicectl are macOS-only). The iPhone counterpart of
# scripts/android-install.sh.
#
# It builds with the settings from the repo's .env (scripts/dart-defines.sh)
# and the version (scripts/version.sh), installs over the current app
# (keeping its data) and starts it. The phone must be unlocked for the
# install. IOS_DEVICE=<UDID> picks a phone when several are paired.
set -euo pipefail

cd "$(dirname "$0")/../presence_app"
package=com.nu01.presence

device="${IOS_DEVICE:-}"
if [[ -z "$device" ]]; then
  list="$(mktemp)"
  trap 'rm -f "$list"' EXIT
  xcrun devicectl list devices --quiet --json-output "$list" >/dev/null
  device="$(jq -r '[.result.devices[]
      | select(.hardwareProperties.platform == "iOS"
               and .hardwareProperties.reality == "physical"
               and .connectionProperties.pairingState == "paired")
      | .hardwareProperties.udid] | first // empty' "$list")"
fi
if [[ ! "$device" =~ ^[A-Za-z0-9-]+$ ]]; then
  echo "error: no paired iPhone; connect and unlock it, or set IOS_DEVICE=<UDID>" >&2
  exit 1
fi

# The build calls production's auth API (ApiConfig), whose roles are GA
# rbacr's: so does the app's own rbacr client, unless RBACR_URL says.
# Without it, dart-defines.sh would take .env's RBACR_RC_URL (for local
# web builds), and the phone would show "No roles yet" for everyone.
export RBACR_URL="${RBACR_URL:-https://rbacr.nu01.com}"
source ../scripts/dart-defines.sh
source ../scripts/version.sh
flutter build ios --release "${DART_DEFINES[@]}" \
  --dart-define="PRESENCE_VERSION=$VERSION"

echo "Installing $VERSION on $device" >&2
xcrun devicectl device install app --device "$device" build/ios/iphoneos/Runner.app
xcrun devicectl device process launch --terminate-existing --device "$device" "$package"
echo "Presence $VERSION is running on $device" >&2
