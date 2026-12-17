# ExternalInterface probe: AS2 SWF calls ExternalInterface.available/call and getURL(javascript:)
python3 tools/mkswf_ei.py work/ei.swf
bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -2 $OUT/build.log
echo "<html><body style='margin:0'><embed type='application/x-shockwave-flash' src='file://$PWD/work/ei.swf' width=400 height=300></body></html>" > work/el/ei.html
pkill -f "Flash Player.app"; cp tests/electron/main.js work/el/main.js; rm -f /tmp/shim.log
(cd work/el && FLASH_TRACE=1 PAGE="$PWD/ei.html" PLUGIN="$OLDPWD/work/plug/Flash.plugin" SHIM_LOG=/tmp/shim.log WAIT_MS=12000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 9; screencapture -x $OUT/ei.png; sleep 5
grep -v FPS /tmp/shim.log | tail -8; grep -i -E "openURL|javascript|EIPROBE" $OUT/el.log /tmp/shim.log | head
