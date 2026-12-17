python3 tools/mkswf.py work/red.swf 255 0 0
mkdir -p work/h && clang -arch arm64 -fobjc-arc -framework Cocoa -framework OpenGL -o work/h/host host/host.m
rm -rf work/hosted && mkdir -p work/hosted && cp -R "work/sa/Flash Player.app" work/hosted/
APP="$PWD/work/hosted/Flash Player.app"; xattr -cr "$APP"
cp work/core.bundle "$APP/Contents/MacOS/core.bundle"; cp work/h/host "$APP/Contents/MacOS/Flash Player"
codesign --force -s - "$APP/Contents/MacOS/core.bundle"; codesign --force -s - "$APP"
rm -f /tmp/fshm
"$APP/Contents/MacOS/Flash Player" "$APP/Contents/MacOS/core.bundle" /tmp/fshm "$PWD/work/red.swf" > $OUT/h.log 2>&1 &
p=$!; sleep 6; python3 tests/dumpframe.py /tmp/fshm $OUT/frame.png; kill $p; head $OUT/h.log
