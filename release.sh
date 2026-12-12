#!/bin/zsh
# Developer ID build, notarized and stapled. Produces build/release/Personal-Ops-Manual-<version>.zip.
#   ./release.sh            build, sign, notarize, staple, zip
#   ./release.sh --install  also replace /Applications/Personal Ops Manual.app with the stapled build
#   ./release.sh --publish  also create the GitHub release v<version> with the zip attached
# Needs: a Developer ID Application certificate in the login Keychain, a notarytool
# Keychain profile (xcrun notarytool store-credentials), and release.env (see below).
set -euo pipefail
cd "$(dirname "$0")"

# Signing identity comes from the environment or a git-ignored release.env next to this script:
#   OPS_TEAM_ID=XXXXXXXXXX   OPS_SIGNING_NAME="Your Name"   OPS_NOTARY_PROFILE=ops-manual-notary
#   OPS_SIGNING_IDENTITY=<certificate SHA-1>   (optional, see below)
#   OPS_TAP_DIR=/path/to/homebrew-tap   (optional: --publish also bumps the cask there)
[[ -f release.env ]] && source release.env
TEAM_ID="${OPS_TEAM_ID:?set OPS_TEAM_ID (Apple Team ID)}"
# OPS_SIGNING_IDENTITY (optional, a certificate SHA-1) wins over the name: use it when
# two certificates in the Keychain share the same name.
if [[ -n "${OPS_SIGNING_IDENTITY:-}" ]]; then
  IDENTITY="$OPS_SIGNING_IDENTITY"
else
  IDENTITY="Developer ID Application: ${OPS_SIGNING_NAME:?set OPS_SIGNING_NAME (name on the certificate)} ($TEAM_ID)"
fi
PROFILE="${OPS_NOTARY_PROFILE:-ops-manual-notary}"
VERSION=$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"/\1/p' project.yml | head -1)
OUT="build/release"
APP="build/Build/Products/Release/Personal Ops Manual.app"
ZIP="$OUT/Personal-Ops-Manual-$VERSION.zip"

Tests/PublicGate/run.sh     # nothing private in the tracked files
Tests/PublicGate/test.sh    # the gate itself still catches a name
./scripts/test-logic.sh     # the unit tests that need no window
./scripts/bundle-mcp.sh
./scripts/check-mcp-version.sh   # the bundle must say this version
./scripts/sync-skill.sh    # Settings > Skills hands out the repo's own text
./scripts/check-icons.py   # icons Apple's SVG reader would draw wrong
xcodegen generate
xcodebuild -project OpsManual.xcodeproj -scheme OpsManual -configuration Release \
  -derivedDataPath build build -quiet \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="$IDENTITY" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  ENABLE_HARDENED_RUNTIME=YES \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  ENABLE_DEBUG_DYLIB=NO \
  OTHER_CODE_SIGN_FLAGS="--timestamp"

codesign --verify --deep --strict --verbose=2 "$APP"
mkdir -p "$OUT"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "Submitting to Apple notary service…"
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"

# Re-zip with the ticket stapled so the download is the stapled app.
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Release artifact: $ZIP"

for arg in "$@"; do
  case "$arg" in
    --install)
      if [[ -d "/Applications/Personal Ops Manual.app" ]]; then
        mv "/Applications/Personal Ops Manual.app" "$HOME/.Trash/Personal Ops Manual $(date +%Y%m%d-%H%M%S).app"
      fi
      ditto "$APP" "/Applications/Personal Ops Manual.app"
      # Only the installed copy may be known to LaunchServices: stray build products
      # with the same bundle id are what make the Dock show a stale icon.
      LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
      "$LSREG" -u "$APP" >/dev/null 2>&1 || true
      rm -rf "build/Build/Products/Debug/Personal Ops Manual.app" "$HOME/Library/Developer/Xcode/DerivedData"/OpsManual-*/Build/Products/*/"Personal Ops Manual.app"(N) 2>/dev/null || true
      "$LSREG" -f -R "/Applications/Personal Ops Manual.app" >/dev/null 2>&1 || true
      rm -rf "$HOME/Library/Caches/com.apple.iconservices.store" 2>/dev/null || true
      killall Dock 2>/dev/null || true
      echo "Installed to /Applications (build copies unregistered, Dock refreshed)"
      ;;
    --publish)
      NOTES="docs/release-notes/$VERSION.md"
      if [[ -f "$NOTES" ]]; then NOTES_ARGS=(--notes-file "$NOTES")
      else NOTES_ARGS=(--notes "Notarized Developer ID build. Unzip and drop into /Applications. macOS 26 or newer."); fi
      gh release create "v$VERSION" "$ZIP" --title "Personal Ops Manual $VERSION" "${NOTES_ARGS[@]}" \
        || echo "gh release create failed (does v$VERSION already exist?)"
      # Homebrew cask: OPS_TAP_DIR in release.env points at a local clone of the
      # tap that serves the cask; version and sha256 are rewritten and pushed.
      if [[ -n "${OPS_TAP_DIR:-}" && -f "$OPS_TAP_DIR/Casks/personal-ops-manual.rb" ]]; then
        SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
        sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" \
                  -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$OPS_TAP_DIR/Casks/personal-ops-manual.rb"
        git -C "$OPS_TAP_DIR" add Casks/personal-ops-manual.rb
        git -C "$OPS_TAP_DIR" commit -q -m "personal-ops-manual $VERSION" && git -C "$OPS_TAP_DIR" push -q \
          && echo "Cask updated: personal-ops-manual $VERSION" || echo "Cask update failed; fix the tap by hand"
      fi
      ;;
  esac
done
