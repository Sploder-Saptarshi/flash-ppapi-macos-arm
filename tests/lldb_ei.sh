# Sample the stack while an AS2 SWF spins on ExternalInterface.available (native 14,100)
python3 tools/mkswf_eiloop.py work/eiloop.swf
bash tests/electron_shim.sh > $OUT/build.log 2>&1
C=$(find "$PWD/work/plug" -name core.bundle | head -1); APP="${C%/Contents/MacOS/core.bundle}"
echo APP=$APP
pkill -f "Flash Player.app"; rm -f /tmp/fshm
FLASH_CORE="$APP/Contents/MacOS/core.bundle" FLASH_SHM=/tmp/fshm "$APP/Contents/MacOS/Flash Player" "$PWD/work/eiloop.swf" > $OUT/h.log 2>&1 &
sleep 2; P=$(pgrep -f "MacOS/Flash Player" | head -1); echo pid=$P
for k in 1 2 3 4 5 6; do
  lldb -p $P -b -o "bt 30" -o "image list -b core.bundle" -o detach 2>&1 | grep -E "frame #|core.bundle \(0x|error" | head -40 > $OUT/bt$k.txt
  echo "--- sample $k"; cat $OUT/bt$k.txt; sleep 0.2
done
pkill -f "Flash Player.app"
