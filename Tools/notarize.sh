#!/usr/bin/env bash
#
# notarize.sh - Build a Release Glider.app, sign it with the Developer ID
# certificate, submit it to Apple's notary service, staple the ticket, and
# produce a distributable zip on the Desktop (same flow as ClassicMac's
# scripts/notarize.sh).
#
# Prerequisites:
#   - A "Developer ID Application" certificate in the login keychain.
#   - Notary credentials provided by either an App Store Connect API key
#     (ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID; a Reference/AuthKey_*.p8
#     file is discovered automatically) or stored in the keychain:
#       xcrun notarytool store-credentials <profile> \
#         --apple-id <apple-id> --team-id <team-id> --password <app-password>
#     The profile defaults to "classicmac-notary" (shared with ClassicMac);
#     override with NOTARY_PROFILE=<name>.
#
# Idempotent: safe to re-run; the app is rebuilt, re-signed, re-submitted
# and the zips are rebuilt each time.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_DIR="$ROOT_DIR/GliderApp"
mkdir -p "$ROOT_DIR/dist"
DIST_DIR="$(mktemp -d "$ROOT_DIR/dist/mac-release-XXXXXXXX")"
APP="$DIST_DIR/Glider.app"
ZIP="$DIST_DIR/Glider.zip"
BUILD_LOG="$DIST_DIR/xcodebuild.log"
DESKTOP_ZIP="$HOME/Desktop/Glider.zip"
PROFILE="${NOTARY_PROFILE:-classicmac-notary}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M%S)}"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || die "BUILD_NUMBER must be numeric."

# ---------------------------------------------------------------------------
# 0. Preflight: signing identity and notary credentials
# ---------------------------------------------------------------------------
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$SIGN_IDENTITY" ]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/{print $2; exit}')"
fi
[ -n "$SIGN_IDENTITY" ] || die "No 'Developer ID Application' certificate found in the keychain."

NOTARY_AUTH=(--keychain-profile "$PROFILE")
if ! xcrun notarytool history "${NOTARY_AUTH[@]}" >/dev/null 2>&1; then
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
  if [ -n "${ASC_KEY_PATH:-}" ] && [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ]; then
    [ -f "$ASC_KEY_PATH" ] || die "App Store Connect API key not found at $ASC_KEY_PATH."
    log "Keychain profile '$PROFILE' unavailable; using App Store Connect API key $ASC_KEY_ID"
    NOTARY_AUTH=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
  elif [ -n "${NOTARY_APPLE_ID:-}" ] && [ -n "${NOTARY_TEAM_ID:-}" ] && [ -n "${NOTARY_PASSWORD:-}" ]; then
    log "Keychain profile '$PROFILE' unavailable; using NOTARY_* env credentials"
    NOTARY_AUTH=(--apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD")
  else
    die "No notary credentials are available. Add an App Store Connect API key, run 'xcrun notarytool store-credentials $PROFILE', or set NOTARY_APPLE_ID, NOTARY_TEAM_ID and NOTARY_PASSWORD."
  fi
fi

# ---------------------------------------------------------------------------
# 1. Build Release
# ---------------------------------------------------------------------------
log "Generating Xcode project"
(cd "$PROJECT_DIR" && xcodegen generate)

log "Building Release (build number $BUILD_NUMBER; log: $BUILD_LOG)"
if ! xcodebuild -project "$PROJECT_DIR/Glider.xcodeproj" -scheme Glider \
  -destination 'generic/platform=macOS' -configuration Release \
  ONLY_ACTIVE_ARCH=NO CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  build >"$BUILD_LOG" 2>&1; then
  printf '\n--- xcodebuild failure tail (%s) ---\n' "$BUILD_LOG" >&2
  tail -n 80 "$BUILD_LOG" >&2 || true
  die "Release build failed. Full log: $BUILD_LOG"
fi

BUILT_DIR="$(xcodebuild -project "$PROJECT_DIR/Glider.xcodeproj" -scheme Glider \
  -destination 'generic/platform=macOS' -configuration Release -showBuildSettings 2>/dev/null | sed -n 's/^ *BUILT_PRODUCTS_DIR = //p' | head -1)"
[ -d "$BUILT_DIR/Glider.app" ] || die "Built Glider.app not found in $BUILT_DIR."

mkdir -p "$DIST_DIR"
ditto "$BUILT_DIR/Glider.app" "$APP"

# ---------------------------------------------------------------------------
# 2. Developer ID signing (hardened runtime + secure timestamp, no --deep)
# ---------------------------------------------------------------------------
log "Code signing (identity: $SIGN_IDENTITY)"
if [ -d "$APP/Contents/Frameworks" ]; then
  find "$APP/Contents/Frameworks" -maxdepth 2 \( -name '*.dylib' -o -name '*.framework' \) -print0 | while IFS= read -r -d '' nested; do
    codesign --force --sign "$SIGN_IDENTITY" --timestamp --options runtime "$nested"
  done
fi
codesign --force --sign "$SIGN_IDENTITY" --timestamp --options runtime "$APP"
codesign --verify --deep --strict --verbose=2 "$APP" || die "Bundle failed signature verification."

# ---------------------------------------------------------------------------
# 3. Zip and submit to the notary service
# ---------------------------------------------------------------------------
log "Zipping app for submission"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

log "Submitting to Apple notary service (this can take a few minutes)"
SUBMIT_STATUS=0
SUBMIT_OUTPUT="$(xcrun notarytool submit "$ZIP" "${NOTARY_AUTH[@]}" --wait 2>&1 | tee /dev/stderr)" || SUBMIT_STATUS=$?

SUBMISSION_ID="$(printf '%s\n' "$SUBMIT_OUTPUT" | awk '/^  id:/{print $2; exit}')"
STATUS="$(printf '%s\n' "$SUBMIT_OUTPUT" | awk '/^  status:/{print $2}' | tail -1)"

if [ "$SUBMIT_STATUS" -ne 0 ] || [ "$STATUS" != "Accepted" ]; then
  log "Notarization failed (exit: $SUBMIT_STATUS, status: ${STATUS:-unknown}). Fetching log:"
  if [ -n "$SUBMISSION_ID" ]; then
    xcrun notarytool log "$SUBMISSION_ID" "${NOTARY_AUTH[@]}" || true
  fi
  die "Notarization was not accepted."
fi

# ---------------------------------------------------------------------------
# 4. Staple the ticket and rebuild the distributable zips
# ---------------------------------------------------------------------------
log "Stapling notarization ticket to the app"
xcrun stapler staple "$APP"

log "Rebuilding distribution zip with the stapled ticket"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

# ---------------------------------------------------------------------------
# 5. Verify Gatekeeper acceptance
# ---------------------------------------------------------------------------
log "Verifying with Gatekeeper"
spctl --assess --type execute --verbose=2 "$APP" || die "Gatekeeper rejected the app."
xcrun stapler validate "$APP" || die "Stapled ticket failed validation."

if [ "${GLIDER_INSTALL_LOCAL_COPY:-1}" = "1" ]; then
  cp -f "$ZIP" "$DESKTOP_ZIP"
  if [ -e "$ROOT_DIR/Glider.app" ]; then
    mv "$ROOT_DIR/Glider.app" "$DIST_DIR/Previous-Glider.app"
  fi
  ditto "$APP" "$ROOT_DIR/Glider.app"
fi
log "Done. Distributable: $ZIP"
