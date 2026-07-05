#!/usr/bin/env bash
#
# notarize.sh - Build a Release Glider.app, sign it with the Developer ID
# certificate, submit it to Apple's notary service, staple the ticket, and
# produce a distributable zip on the Desktop (same flow as ClassicMac's
# scripts/notarize.sh).
#
# Prerequisites:
#   - A "Developer ID Application" certificate in the login keychain.
#   - Notary credentials stored in the keychain:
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
DIST_DIR="$ROOT_DIR/dist"
APP="$DIST_DIR/Glider.app"
ZIP="$DIST_DIR/Glider.zip"
DESKTOP_ZIP="$HOME/Desktop/Glider.zip"
PROFILE="${NOTARY_PROFILE:-classicmac-notary}"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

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
  if [ -n "${NOTARY_APPLE_ID:-}" ] && [ -n "${NOTARY_TEAM_ID:-}" ] && [ -n "${NOTARY_PASSWORD:-}" ]; then
    log "Keychain profile '$PROFILE' unavailable; using NOTARY_* env credentials"
    NOTARY_AUTH=(--apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD")
  else
    die "Notary keychain profile '$PROFILE' is unavailable. Unlock the login keychain, run 'xcrun notarytool store-credentials $PROFILE', or set NOTARY_APPLE_ID, NOTARY_TEAM_ID and NOTARY_PASSWORD."
  fi
fi

# ---------------------------------------------------------------------------
# 1. Build Release
# ---------------------------------------------------------------------------
if [ ! -d "$PROJECT_DIR/Glider.xcodeproj" ]; then
  log "Generating Xcode project"
  (cd "$PROJECT_DIR" && xcodegen generate)
fi

log "Building Release"
xcodebuild -project "$PROJECT_DIR/Glider.xcodeproj" -scheme Glider \
  -configuration Release build >/dev/null

BUILT_DIR="$(xcodebuild -project "$PROJECT_DIR/Glider.xcodeproj" -scheme Glider \
  -configuration Release -showBuildSettings 2>/dev/null | awk '/ BUILT_PRODUCTS_DIR =/{print $3}')"
[ -d "$BUILT_DIR/Glider.app" ] || die "Built Glider.app not found in $BUILT_DIR."

mkdir -p "$DIST_DIR"
rm -rf "$APP"
cp -R "$BUILT_DIR/Glider.app" "$APP"

# ---------------------------------------------------------------------------
# 2. Developer ID signing (hardened runtime + secure timestamp)
# ---------------------------------------------------------------------------
log "Code signing (identity: $SIGN_IDENTITY)"
codesign --force --deep --sign "$SIGN_IDENTITY" --timestamp --options runtime "$APP"
codesign --verify --deep --strict --verbose=2 "$APP" || die "Bundle failed signature verification."

# ---------------------------------------------------------------------------
# 3. Zip and submit to the notary service
# ---------------------------------------------------------------------------
log "Zipping app for submission"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

log "Submitting to Apple notary service (this can take a few minutes)"
SUBMIT_OUTPUT="$(xcrun notarytool submit "$ZIP" "${NOTARY_AUTH[@]}" --wait 2>&1 | tee /dev/stderr)"

SUBMISSION_ID="$(printf '%s\n' "$SUBMIT_OUTPUT" | awk '/^  id:/{print $2; exit}')"
STATUS="$(printf '%s\n' "$SUBMIT_OUTPUT" | awk '/^  status:/{print $2}' | tail -1)"

if [ "$STATUS" != "Accepted" ]; then
  log "Notarization failed (status: ${STATUS:-unknown}). Fetching log:"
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
cp -f "$ZIP" "$DESKTOP_ZIP"

# Keep the ready-to-run copy at the workspace root current too.
rm -rf "$ROOT_DIR/Glider.app"
cp -R "$APP" "$ROOT_DIR/Glider.app"

# ---------------------------------------------------------------------------
# 5. Verify Gatekeeper acceptance
# ---------------------------------------------------------------------------
log "Verifying with Gatekeeper"
spctl --assess --type execute --verbose=2 "$APP" || die "Gatekeeper rejected the app."
xcrun stapler validate "$APP" || die "Stapled ticket failed validation."

log "Done. Distributable: $DESKTOP_ZIP (also $ZIP)"
