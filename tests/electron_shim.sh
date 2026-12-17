defaults write com.apple.CrashReporter DialogType none 2>/dev/null; killall UserNotificationCenter 2>/dev/null
# Build full plugin and run in Electron 11.5.0 arm64 with a SWF.
python3 tools/mkswf.py work/red.swf 255 0 0; python3 tools/mkswf_anim.py work/anim.swf
P=work/plug/Flash.plugin; rm -rf work/plug; mkdir -p $P/Contents/MacOS $P/Contents/Resources/host
clang -arch arm64 -Ithird_party/ppapi -bundle -o $P/Contents/MacOS/FlashShim plugin/shim.c || exit 1
cp -R "work/sa/Flash Player.app" $P/Contents/Resources/host/; xattr -cr $P
H="$P/Contents/Resources/host/Flash Player.app/Contents/MacOS"
clang -arch arm64 -fobjc-arc -w -framework Cocoa -framework OpenGL -o "$H/Flash Player" host/host.m || exit 1
~/venv/bin/python tools/macho_to_bundle.py "work/sa/Flash Player.app/Contents/MacOS/Flash Player" "$H/core.bundle" && codesign --force -s - "$H/core.bundle"
cat > $P/Contents/Info.plist <<'X'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>FlashShim</string><key>CFBundleIdentifier</key><string>unofficial.flash.arm64</string>
<key>CFBundlePackageType</key><string>BNDL</string><key>CFBundleName</key><string>Flash</string><key>CFBundleVersion</key><string>1</string></dict></plist>
X
clang -O2 -o $P/Contents/Resources/flash-broker broker/broker.c -lpthread || exit 1
cp electron/flash-broker.js work/el/ 2>/dev/null
codesign --force --deep -s - $P
[ -d work/el/node_modules/electron ] || { mkdir -p work/el && cp tests/electron/package.json work/el/ && (cd work/el && npm install --no-audit --no-fund 2>&1 | tail -3); }
cp tests/electron/main.js work/el/main.js; cp electron/flash-broker.js electron/flash-cookies.js work/el/
[ -n "$BUILD_ONLY" ] && exit 0
echo "<html><body style='margin:0'><embed type='application/x-shockwave-flash' src='file://$PWD/work/anim.swf' width=400 height=300></body></html>" > work/el/page.html
pkill -f "Flash Player.app" ; pkill -f flash-broker; rm -f /tmp/shim.log
if [ -n "$BROKER" ]; then clang -O2 -o work/flash-broker broker/broker.c -lpthread || exit 1; (FLASH_HOST_DIR="$PWD/$H" nohup work/flash-broker 47625 > $OUT/broker.log 2>&1 &); sleep 1; fi
(cd work/el && PAGE="$PWD/page.html" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 9; screencapture -x $OUT/el.png; sleep 6
echo "--- shim.log"; cat /tmp/shim.log; ps aux | grep -c "[F]lash Player"
