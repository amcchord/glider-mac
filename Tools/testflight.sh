#!/usr/bin/env bash
#
# testflight.sh [iOS|tvOS] - Archive with App Store distribution signing
# and upload the build to App Store Connect, where it lands in TestFlight.
# The iOS archive also contains the independently runnable Apple Watch app.
# GLIDER_SIGN_ON_EXPORT=1 defers signing to the App Store Connect export,
# for platforms without a device registered for local development.
#
# Prerequisites (one-time):
#   - Apple Developer Program membership for team 7PTN7E8EDS.
#   - An app record in App Store Connect with bundle ID com.mcchord.glider
#     (https://appstoreconnect.apple.com -> Apps -> "+" -> New App -> iOS).
#   - Authentication, either:
#       a) Xcode signed into the Apple ID (Xcode > Settings > Accounts), or
#       b) an App Store Connect API key: set ASC_KEY_PATH (the .p8 file),
#          ASC_KEY_ID and ASC_ISSUER_ID (from App Store Connect > Users and
#          Access > Integrations).
#
# Each upload gets a unique build number (UTC second-precision timestamp) so
# re-running never collides with a previous build. Idempotent: safe to re-run
# end to end.

set -euo pipefail

# Xcode's IPA packaging shells out to rsync with flags only the system
# openrsync understands; a Homebrew rsync earlier in PATH breaks the export
# with a bare "Copy failed". Prefer the system binaries for this script.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_DIR="$ROOT_DIR/GliderApp"
TEAM_ID="${TEAM_ID:-7PTN7E8EDS}"
EXPLICIT_BUILD_NUMBER="${BUILD_NUMBER:-}"
BUILD_NUMBER="${EXPLICIT_BUILD_NUMBER:-$(date -u +%Y%m%d%H%M%S)}"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 0. Preflight: project and authentication
# ---------------------------------------------------------------------------
[ "$#" -le 1 ] || die "Usage: Tools/testflight.sh [iOS|tvOS]"
case "${1-iOS}" in
  iOS)  SCHEME=Glider-iOS; PLATFORM=iOS ;;
  tvOS) SCHEME=Glider-TV; PLATFORM=tvOS ;;
  *) die "Use iOS (includes Watch) or tvOS." ;;
esac
[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || die "Use a numeric build number."
if [ -z "$EXPLICIT_BUILD_NUMBER" ]; then
  while [ -e "$ROOT_DIR/dist/testflight-$BUILD_NUMBER" ]; do
    BUILD_NUMBER="$((BUILD_NUMBER + 1))"
  done
fi
DIST_DIR="$ROOT_DIR/dist/testflight-$BUILD_NUMBER"
ARCHIVE="$DIST_DIR/$SCHEME.xcarchive"
EXPORT_PLIST="$DIST_DIR/ExportOptions-TestFlight.plist"
[ ! -e "$ARCHIVE" ] || die "Build number $BUILD_NUMBER already has an archive. Choose another BUILD_NUMBER."
log "Generating Xcode project"
(cd "$PROJECT_DIR" && xcodegen generate)

# Default to the App Store Connect API key kept in the git-ignored
# Reference folder (AuthKey_<KEYID>.p8); env vars still override.
if [ -z "${ASC_KEY_PATH:-}" ]; then
  for candidate in "$ROOT_DIR"/Reference/AuthKey_*.p8; do
    if [ -f "$candidate" ]; then
      ASC_KEY_PATH="$candidate"
      key_file="$(basename "$candidate")"
      key_id="${key_file#AuthKey_}"
      ASC_KEY_ID="${ASC_KEY_ID:-${key_id%.p8}}"
      ASC_ISSUER_ID="${ASC_ISSUER_ID:-69a6de74-3671-47e3-e053-5b8c7c11a4d1}"
      break
    fi
  done
fi

AUTH_ARGS=()
if [ -n "${ASC_KEY_PATH:-}" ]; then
  [ -n "${ASC_KEY_ID:-}" ] || die "ASC_KEY_PATH is set but ASC_KEY_ID is not."
  [ -n "${ASC_ISSUER_ID:-}" ] || die "ASC_KEY_PATH is set but ASC_ISSUER_ID is not."
  [ -f "$ASC_KEY_PATH" ] || die "API key not found at $ASC_KEY_PATH."
  AUTH_ARGS=(
    -authenticationKeyPath "$ASC_KEY_PATH"
    -authenticationKeyID "$ASC_KEY_ID"
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
  )
  log "Using App Store Connect API authentication"
else
  log "Using Xcode's signed-in Apple ID for signing and upload"
fi

# ---------------------------------------------------------------------------
# 1. Archive (Release, distribution signing)
# ---------------------------------------------------------------------------
log "Archiving $SCHEME (build number $BUILD_NUMBER)"
mkdir -p "$DIST_DIR"
ARCHIVE_SETTINGS=()
if [ "${GLIDER_SIGN_ON_EXPORT:-0}" = 1 ]; then
  log "Deferring App Store signing to Xcode's distribution export"
  ARCHIVE_SETTINGS=(CODE_SIGNING_ALLOWED=NO)
fi
xcodebuild archive \
  -project "$PROJECT_DIR/Glider.xcodeproj" \
  -scheme "$SCHEME" \
  -destination "generic/platform=$PLATFORM" \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  ${ARCHIVE_SETTINGS[@]+"${ARCHIVE_SETTINGS[@]}"} \
  ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"} \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER"

[ -d "$ARCHIVE" ] || die "Archive was not produced."

# Check the archived products before export, not just Xcode settings.
APP_PATH="$(plutil -extract ApplicationProperties.ApplicationPath raw "$ARCHIVE/Info.plist")"
APP="$ARCHIVE/Products/$APP_PATH"
check_product() {
  local product="$1" expected_id="$2" info="$1/Info.plist"
  [ -f "$info" ] || die "Missing app: $product"
  [ "$(plutil -extract CFBundleIdentifier raw "$info")" = "$expected_id" ] || die "Wrong bundle: $product"
  [ "$(plutil -extract CFBundleVersion raw "$info")" = "$BUILD_NUMBER" ] || die "Wrong build number: $product"
  if [ "${GLIDER_SIGN_ON_EXPORT:-0}" != 1 ]; then
    codesign --verify --strict "$product"
  fi
}
check_product "$APP" com.mcchord.glider
if [ "$PLATFORM" = iOS ]; then
  WATCH="$APP/Watch/GliderWatch.app"
  check_product "$WATCH" com.mcchord.glider.watchkitapp
  [ "$(plutil -extract WKCompanionAppBundleIdentifier raw "$WATCH/Info.plist")" = com.mcchord.glider ] ||
    die "Watch companion ID does not match Glider."
  [ "$(plutil -extract CFBundleShortVersionString raw "$WATCH/Info.plist")" = \
    "$(plutil -extract CFBundleShortVersionString raw "$APP/Info.plist")" ] ||
    die "Watch and iOS versions do not match."
fi

# ---------------------------------------------------------------------------
# 2. Export and upload to App Store Connect
# ---------------------------------------------------------------------------
log "Writing export options"
cat > "$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>upload</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>$TEAM_ID</string>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
</dict>
</plist>
PLIST

log "Uploading to App Store Connect (this can take a few minutes)"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  -exportPath "$DIST_DIR" \
  -allowProvisioningUpdates \
  ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"}

log "Done. Build $BUILD_NUMBER is processing in App Store Connect."
log "TestFlight: https://appstoreconnect.apple.com -> Apps -> Glider -> TestFlight"
