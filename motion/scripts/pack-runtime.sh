#!/bin/bash
# Builds motion-runtime-darwin-arm64.tar.gz: everything the app needs to render motion templates offline.
#   motion-runtime/bin/node            Node (copied from NODE, default: the node on PATH; must be arm64, system libs only)
#   motion-runtime/render.mjs          the render CLI
#   motion-runtime/bundle/             the Remotion bundle (no preview media; Remotion needs its source maps)
#   motion-runtime/node_modules/       @remotion/renderer and its compositor, production deps only
#   motion-runtime/chrome/             Chrome Headless Shell (the build Remotion downloads)
# Upload the archive to the GitHub release named in MotionRuntime.downloadURL (a pre-release, so
# releases/latest keeps pointing at the app DMG).
set -euo pipefail
cd "$(dirname "$0")/.."
NODE="${NODE:-$(command -v node)}"
STAGE=build/runtime/motion-runtime
VERSION=$(node -p "require('./package.json').dependencies['@remotion/renderer']")

rm -rf build/runtime && mkdir -p "$STAGE/bin"
node scripts/bundle.mjs >/dev/null
cp "$NODE" "$STAGE/bin/node"
cp scripts/render.mjs "$STAGE/render.mjs"
rsync -a --exclude 'public/preview' build/bundle/ "$STAGE/bundle/"
cat > "$STAGE/package.json" <<EOF
{"name": "manymotions-motion-runtime", "private": true, "type": "module", "dependencies": {"@remotion/renderer": "$VERSION"}}
EOF
(cd "$STAGE" && npm install --omit=dev --no-audit --no-fund --no-package-lock >/dev/null)
CHROME=$(find node_modules/.remotion/chrome-headless-shell -type d -name 'chrome-headless-shell-mac-arm64' | head -1)
[ -n "$CHROME" ] || { echo "Chrome Headless Shell missing: run one render first so Remotion downloads it"; exit 1; }
rsync -a "$CHROME/" "$STAGE/chrome/"
cp node_modules/remotion/LICENSE.md "$STAGE/REMOTION-LICENSE.md"
tar -C build/runtime -czf build/motion-runtime-darwin-arm64.tar.gz motion-runtime
du -sh "$STAGE" build/motion-runtime-darwin-arm64.tar.gz
