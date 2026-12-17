# Sample the stack while an AS2 SWF spins on ExternalInterface.available (native 14,100)
python3 tools/mkswf_eiloop.py work/eiloop.swf
bash tests/electron_shim.sh > $OUT/build.log 2>&1
C=$(find "$PWD/work/plug" -name core.bundle | head -1); APP="${C%/Contents/MacOS/core.bundle}"
echo APP=$APP
pkill -f "Flash Player.app"; rm -f /tmp/fshm
FLASH_CORE="$APP/Contents/MacOS/core.bundle" FLASH_SHM=/tmp/fshm "$APP/Contents/MacOS/Flash Player" "$PWD/work/eiloop.swf" > $OUT/h.log 2>&1 &
sleep 1; P=$(pgrep -f "MacOS/Flash Player" | head -1); echo pid=$P
for k in 1 2 3 4 5 6 7 8 9 10 11 12; do
  lldb -p $P -b -o "thread backtrace all 40" -o detach > $OUT/bt$k.full 2>&1
  n=$(grep -c "core.bundle\|0x0000000" $OUT/bt$k.full); echo "--- sample $k lines=$n"; grep -E "frame #" $OUT/bt$k.full | grep -v -E "libsystem|CoreFoundation|AppKit|HIToolbox|libdispatch|dyld|Foundation|CoreGraphics|libobjc" | head -14 | cut -c1-170
  sleep 0.4
done
pkill -f "Flash Player.app"
