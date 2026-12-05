#!/bin/bash
# Builds Cloak GPS, signs it with Developer ID, has Apple notarize it, and
# writes a zip you can send to anyone: dist/Cloak-GPS-<version>.zip
#
#   scripts/release.sh
#
# Needs: Xcode signed in to the Apple Developer account (Xcode ▸ Settings ▸
# Accounts) whose role can use Developer ID signing. Uses Xcode's account for
# notarization, so no passwords or API keys are stored here.
set -euo pipefail

TEAM=KR89YTK5QX
cd "$(dirname "$0")/.."
VERSION=$(awk '/MARKETING_VERSION:/ {print $2; exit}' project.yml)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "==> Generating project"
xcodegen -q

echo "==> Archiving Cloak GPS $VERSION"
xcodebuild -project Cloak.xcodeproj -scheme CloakGPS -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$WORK/CloakGPS.xcarchive" \
  -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM=$TEAM \
  CODE_SIGN_IDENTITY="Apple Development" -quiet archive

cat > "$WORK/export.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
EOF

echo "==> Signing with Developer ID and uploading to Apple for notarization"
xcodebuild -exportArchive -archivePath "$WORK/CloakGPS.xcarchive" \
  -exportOptionsPlist "$WORK/export.plist" -exportPath "$WORK/export" \
  -allowProvisioningUpdates -quiet

echo "==> Waiting for Apple to approve it (usually a few minutes)"
for _ in $(seq 1 40); do
  if xcodebuild -exportNotarizedApp -archivePath "$WORK/CloakGPS.xcarchive" \
       -exportPath "$WORK/notarized" >/dev/null 2>&1; then
    break
  fi
  sleep 30
done
APP="$WORK/notarized/Cloak GPS.app"
[[ -d $APP ]] || { echo "error: notarization didn't finish. Check Xcode's Organizer." >&2; exit 1; }

echo "==> Checking it"
codesign --verify --deep --strict "$APP"
xcrun stapler validate "$APP" >/dev/null
spctl -a -t exec "$APP"

mkdir -p dist
ZIP="dist/Cloak-GPS-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Done: $ZIP (signed, notarized, ready to send)"
