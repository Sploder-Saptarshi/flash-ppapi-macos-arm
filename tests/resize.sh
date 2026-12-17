# Resize test: plugin view 400x300 -> 640x480 after 9 s; ctrl.swf must keep rendering (square + mouse marker) at the new size.
python3 tools/mkswf_ctrl.py work/ctrl.swf
bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -2 $OUT/build.log
echo "<html><body style='margin:0'><embed id=e type='application/x-shockwave-flash' src='file://$PWD/work/ctrl.swf' width=400 height=300><script>setTimeout(()=>{e.width=640;e.height=480},9000)</script></body></html>" > work/el/rs.html
pkill -f "Flash Player.app"; cp tests/electron/main.js work/el/main.js
(cd work/el && PAGE="$PWD/rs.html" PLUGIN="$OLDPWD/work/plug/Flash.plugin" SHIM_LOG=/tmp/shim.log WAIT_MS=16000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 7; screencapture -x $OUT/r1.png; sleep 6; screencapture -x $OUT/r2.png; sleep 3
grep -a "resize\|view inst" $OUT/el.log /tmp/shim.log | head
