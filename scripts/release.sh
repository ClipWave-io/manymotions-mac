#!/bin/bash
set -euo pipefail

# Usage: scripts/release.sh <version>
#
# Builds the release app, signs it with Developer ID, notarizes and staples the
# app and the DMG (via scripts/bundle.sh release --dist), then writes:
#   dist/ManyMotions-<version>.dmg   notarized, stapled, Sparkle-signed DMG
#   dist/ManyMotions-<version>.zip   the stapled .app (manual download alternative)
#   dist/appcast.xml                 appcast.xml with the new <item> on top
# The appcast enclosure is the DMG, served from the GitHub release v<version>.
#
# Env: SIGNING_IDENTITY, NOTARY_PROFILE (see bundle.sh), SWIFT_BUILD_JOBS (default 3),
#      RELEASE_NOTES_URL (optional sparkle:releaseNotesLink).

VERSION="${1:-}"
if [ -z "$VERSION" ]; then
  echo "usage: scripts/release.sh <version>" >&2
  exit 1
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
INFO_PLIST="$ROOT/Sources/ManyMotions/Resources/Info.plist"
DIST="$ROOT/dist"
REPO_URL="https://github.com/ClipWave-io/manymotions-mac"
DOWNLOAD_BASE="$REPO_URL/releases/download/v$VERSION"
SPARKLE_BIN="$ROOT/.build/artifacts/sparkle/Sparkle/bin"
SPARKLE_ACCOUNT="${SPARKLE_ACCOUNT:-manymotions-mac}"

PLIST_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INFO_PLIST")"
BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$INFO_PLIST")"
MIN_OS="$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "$INFO_PLIST")"
if [ "$PLIST_VERSION" != "$VERSION" ]; then
  echo "!! Info.plist CFBundleShortVersionString is $PLIST_VERSION, not $VERSION." >&2
  echo "   Bump CFBundleShortVersionString and CFBundleVersion in $INFO_PLIST first." >&2
  exit 1
fi

echo "==> Releasing ManyMotions $VERSION (build $BUILD_NUMBER)"
SWIFT_BUILD_JOBS="${SWIFT_BUILD_JOBS:-3}" nice -n 10 "$ROOT/scripts/bundle.sh" release --dist

APP="$ROOT/.build/ManyMotions.app"
DMG_SRC="$ROOT/.build/ManyMotions.dmg"
DMG_NAME="ManyMotions-$VERSION.dmg"
ZIP_NAME="ManyMotions-$VERSION.zip"
mkdir -p "$DIST"
cp "$DMG_SRC" "$DIST/$DMG_NAME"
rm -f "$DIST/$ZIP_NAME"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP" "$DIST/$ZIP_NAME"

echo "==> Verifying"
codesign --verify --deep --strict --verbose=2 "$APP"
spctl -a -vvv "$APP"
spctl -a -vvv -t install "$DIST/$DMG_NAME"
xcrun stapler validate "$APP"
xcrun stapler validate "$DIST/$DMG_NAME"

echo "==> Sparkle EdDSA signature"
# Prints: sparkle:edSignature="..." length="..."
SIG_ATTRS="$("$SPARKLE_BIN/sign_update" --account "$SPARKLE_ACCOUNT" "$DIST/$DMG_NAME")"
"$SPARKLE_BIN/sign_update" --account "$SPARKLE_ACCOUNT" --verify "$DIST/$DMG_NAME" \
  "$(sed -E 's/.*edSignature="([^"]+)".*/\1/' <<<"$SIG_ATTRS")"

echo "==> Writing $DIST/appcast.xml"
PUB_DATE="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
NOTES=""
if [ -n "${RELEASE_NOTES_URL:-}" ]; then
  NOTES="            <sparkle:releaseNotesLink>$RELEASE_NOTES_URL</sparkle:releaseNotesLink>
"
fi
ITEM="        <item>
            <title>Version $VERSION</title>
            <pubDate>$PUB_DATE</pubDate>
            <sparkle:version>$BUILD_NUMBER</sparkle:version>
            <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>$MIN_OS</sparkle:minimumSystemVersion>
$NOTES            <enclosure url=\"$DOWNLOAD_BASE/$DMG_NAME\" type=\"application/octet-stream\" $SIG_ATTRS />
        </item>"

# Insert the item into the checked-in appcast (newest first), replacing an
# existing item with the same build number, then publish a copy in dist/.
ITEM="$ITEM" BUILD_NUMBER="$BUILD_NUMBER" /usr/bin/python3 -I - "$ROOT/appcast.xml" <<'PY'
import os, re, sys
path = sys.argv[1]
xml = open(path, encoding="utf-8").read()
build = re.escape(os.environ["BUILD_NUMBER"])
xml = re.sub(r"\n?[ \t]*<item>(?:(?!</item>).)*<sparkle:version>" + build + r"</sparkle:version>.*?</item>",
             "", xml, flags=re.S)
item = os.environ["ITEM"]
m = re.search(r"\n[ \t]*<item>", xml)
if m:
    xml = xml[:m.start()] + "\n" + item + xml[m.start():]
else:
    xml = xml.replace("    </channel>", item + "\n    </channel>", 1)
open(path, "w", encoding="utf-8").write(xml)
PY
/usr/bin/xmllint --noout "$ROOT/appcast.xml"
cp "$ROOT/appcast.xml" "$DIST/appcast.xml"

echo ""
echo "==> Done"
ls -l "$DIST/$DMG_NAME" "$DIST/$ZIP_NAME" "$DIST/appcast.xml"
echo ""
echo "Next: upload $DMG_NAME and $ZIP_NAME to the GitHub release v$VERSION,"
echo "then publish dist/appcast.xml at the SUFeedURL in Info.plist and commit appcast.xml."
