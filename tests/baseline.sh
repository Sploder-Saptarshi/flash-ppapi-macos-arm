python3 tools/mkswf.py work/red.swf 255 0 0
# 1) real standalone, as shipped
APP="$PWD/work/sa/Flash Player.app"; xattr -cr "$APP"; chmod +x "$APP/Contents/MacOS/Flash Player"
"$APP/Contents/MacOS/Flash Player" "$PWD/work/red.swf" > $OUT/real.log 2>&1 &
rp=$!; sleep 8; screencapture -x $OUT/real.png; echo "real alive: $(kill -0 $rp 2>/dev/null && echo yes || echo no)"
sample $rp 1 -file $OUT/real.sample >/dev/null 2>&1; kill $rp 2>/dev/null; sleep 1
# 2) hosted core, with sample
work/runcore "$PWD/work/core.bundle" "$PWD/work/red.swf" > $OUT/core.log 2>&1 &
cp_=$!; sleep 8; screencapture -x $OUT/core.png
sample $cp_ 1 -file $OUT/core.sample >/dev/null 2>&1; kill $cp_ 2>/dev/null
echo "--- real.log"; head -5 $OUT/real.log; echo "--- real main-thread stack"; grep -m25 -A25 "Thread_.*main\|com.apple.main-thread" $OUT/real.sample | head -30
echo "--- core main-thread stack"; grep -m25 -A25 "com.apple.main-thread" $OUT/core.sample | head -30
