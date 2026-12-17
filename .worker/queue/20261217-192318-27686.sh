# Host the converted core from inside a copy of the original .app bundle
python3 tools/mkswf.py work/red.swf 255 0 0
rm -rf work/hosted && mkdir -p work/hosted && cp -R "work/sa/Flash Player.app" work/hosted/
APP="$PWD/work/hosted/Flash Player.app"; xattr -cr "$APP"
cp work/core.bundle "$APP/Contents/MacOS/core.bundle"
cp work/runcore "$APP/Contents/MacOS/Flash Player"
codesign --force -s - "$APP/Contents/MacOS/core.bundle"; codesign --force -s - "$APP"
"$APP/Contents/MacOS/Flash Player" "$APP/Contents/MacOS/core.bundle" "$PWD/work/red.swf" > $OUT/hosted.log 2>&1 &
p=$!; sleep 8; screencapture -x $OUT/hosted.png; echo "alive: $(kill -0 $p 2>/dev/null && echo yes || echo no)"
kill $p 2>/dev/null; head -20 $OUT/hosted.log
