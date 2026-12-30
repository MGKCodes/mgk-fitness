#!/usr/bin/env bash
# Renders the films named (or all eleven), a contact sheet beside each, and a
# smaller copy of each in out/review/ for the page they are chosen on.
#
#   ./render.sh                  # everything
#   ./render.sh Line-building    # one
#
# The plates are the app's own drawings: draw them first with
#   flutter test test/plates/plan_setup_f.dart test/plates/coach_tab.dart
set -e
cd "$(dirname "$0")"
sheet="${CONTACT_SHEET:-$HOME/.claude/skills/motion-sketchbook/scripts/contact_sheet.py}"

mkdir -p public out/review
cp ../../../../packages/mgk_ui/assets/fonts/Inter-ExtraBold.ttf ../../../../packages/mgk_ui/assets/fonts/Inter-Regular.ttf public/
cp ../../plates/setup-f-building.png ../../plates/setup-f-thinking.png ../../plates/coach-tab-thinking.png public/

names="${@:-Badge-building Badge-thinking Badge-coach Stride-building Stride-thinking Stride-coach Line-building Line-thinking Progress-building StrideWords-thinking StrideWords-coach}"
for n in $names; do
  npx remotion render src/index.ts "$n" "out/$n.mp4" --codec=h264 --crf=14 --log=error > "out/$n.log" 2>&1 \
    || { echo "render failed: $n"; cat "out/$n.log"; exit 1; }
  test -s "out/$n.mp4" || { echo "no film: $n"; exit 1; }
  ffmpeg -loglevel error -y -i "out/$n.mp4" -an -c:v libx264 -crf 22 -pix_fmt yuv420p -movflags +faststart "out/review/$n.mp4"
  if [ -f "$sheet" ]; then python "$sheet" film "out/$n.mp4" --every 0.45 > /dev/null; fi
done
ls -la out/*.mp4 out/review/*.mp4
