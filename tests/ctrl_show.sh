# Control test: keys/mouse through Electron -> Pepper shim -> core
python3 tools/mkswf_ctrl.py work/ctrl.swf
bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -2 $OUT/build.log
echo "<html><body style='margin:0'><embed type='application/x-shockwave-flash' src='file://$PWD/work/ctrl.swf' width=400 height=300></body></html>" > work/el/ctrl.html
pkill -f "Flash Player.app"; cp tests/electron/main.js work/el/main.js
(cd work/el && FLASH_SHOW=1 CTRL=1 PAGE="$PWD/ctrl.html" PLUGIN="$OLDPWD/work/plug/Flash.plugin" SHIM_LOG=/tmp/shim.log WAIT_MS=20000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 8; screencapture -x $OUT/c1_initial.png; sleep 1.5; screencapture -x $OUT/c2_mousedown.png; sleep 5; screencapture -x $OUT/c3_keys.png; sleep 1.5; screencapture -x $OUT/c4_released.png
grep -v FPS /tmp/shim.log | tail -5
