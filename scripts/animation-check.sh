#!/usr/bin/env bash
# Animation harness CLI: lints every Lottie motion template (keyframes + every rendered frame over our
# footage), compares golden frames, and checks preview == export.
#
#   scripts/animation-check.sh                 # run the checks, report in .build/animation-report/
#   scripts/animation-check.sh --record        # rewrite the golden frames after an intended change
#   scripts/animation-check.sh --previews      # rebuild templates, render gallery previews + posters
#   scripts/animation-check.sh --reel <dir>    # 1080p side-by-side reel of every template over footage
#   scripts/animation-check.sh --file x.json   # check one Lottie you wrote (prints the report)
#
# One Swift build at a time on small Macs: this waits for any other swift-build to finish.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$(pwd)
REPORT="$ROOT/.build/animation-report"
FOOTAGE="${MM_FOOTAGE_DIR:-$ROOT/Tests/ManyMotionsTests/Fixtures/Animation}"

wait_for_build() { while pgrep -x swift-build >/dev/null || pgrep -x swift-frontend >/dev/null; do sleep 5; done; }

encode_previews() {  # $1 frames root, $2 out root (template folders), $3 size
  for dir in "$1"/*/16x9; do
    id=$(basename "$(dirname "$dir")")
    [ -d "$dir" ] || continue
    kind=$(python3 -c "import json,sys;print(json.load(open('$ROOT/Sources/ManyMotions/Resources/LottieTemplates/$id/template.json'))['kind'])")
    out="$2/$id"; mkdir -p "$out"
    bg="color=c=0xF4F2EE:s=1920x1080"
    if [ "$kind" = "overlay" ]; then
      ffmpeg -v error -y -stream_loop -1 -i "${MM_PREVIEW_FOOTAGE:-$FOOTAGE/../../../../motion/public/preview/presenter.mp4}" -framerate 30 -i "$dir/%04d.png" \
        -filter_complex "[0:v]scale=1920:1080,setsar=1,fps=30[b];[b][1:v]overlay=shortest=1,scale=$3:-2,format=yuv420p" \
        -c:v libx264 -crf 24 -preset slow -movflags +faststart -an "$out/preview.mp4"
    else
      ffmpeg -v error -y -framerate 30 -i "$dir/%04d.png" -filter_complex "[0:v]scale=$3:-2,format=yuv420p" \
        -c:v libx264 -crf 24 -preset slow -movflags +faststart -an "$out/preview.mp4"
    fi
    n=$(ls "$dir" | wc -l | tr -d ' ')
    ffmpeg -v error -y -ss "$(python3 -c "print(min(2.0, $n/30*0.5))")" -i "$out/preview.mp4" -frames:v 1 -q:v 4 "$out/poster.jpg"
  done
}

case "${1:-}" in
  --record)
    wait_for_build
    MM_RECORD_GOLDENS=1 nice swift test -j 3 --filter MotionTemplateHarnessTests/goldenFrames
    ;;
  --previews)
    python3 motion/lottie/build.py
    FRAMES=$(mktemp -d)
    wait_for_build
    MM_LOTTIE_PREVIEWS="$FRAMES" MM_LOTTIE_PREVIEW_SIZE=1920 nice swift test -j 3 --filter MotionTemplateHarnessTests/renderPreviewFrames
    encode_previews "$FRAMES" "$ROOT/Sources/ManyMotions/Resources/LottieTemplates" 640
    rm -rf "$FRAMES"
    ;;
  --reel)
    OUT="${2:?usage: --reel <dir>}"; mkdir -p "$OUT"
    FRAMES="$OUT/frames"; mkdir -p "$FRAMES"
    wait_for_build
    MM_LOTTIE_PREVIEWS="$FRAMES" MM_LOTTIE_PREVIEW_SIZE=1920 MM_LOTTIE_PREVIEW_IDS="${MM_LOTTIE_PREVIEW_IDS:-}" \
      nice swift test -j 3 --filter MotionTemplateHarnessTests/renderPreviewFrames
    encode_previews "$FRAMES" "$OUT/clips" 1920
    echo "frames and clips in $OUT"
    ;;
  --file)
    F="${2:?usage: --file <lottie.json>}"
    wait_for_build
    MM_CHECK_LOTTIE="$(cd "$(dirname "$F")" && pwd)/$(basename "$F")" nice swift test -j 3 --filter LottieFileCheckTests
    ;;
  *)
    rm -rf "$REPORT"; mkdir -p "$REPORT"
    wait_for_build
    set +e
    MM_ANIMATION_REPORT_DIR="$REPORT" nice swift test -j 3 --filter "MotionTemplateHarnessTests|TextAnimationMotionTests" 2>&1 | tee "$REPORT/swift-test.log" | grep -E "✘|passed|failed|error:" | tail -80
    status=${PIPESTATUS[0]}
    echo "report: $REPORT"
    exit $status
    ;;
esac
