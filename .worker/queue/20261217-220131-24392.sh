# .swf as the top-level document (HandleDocumentLoad)
python3 tools/mkswf_ctrl.py work/ctrl.swf
bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -3 $OUT/build.log; grep -a "error" $OUT/build.log | head
pkill -f "Flash Player.app"; cp tests/electron/main.js work/el/main.js
(cd work/el && PAGE="$OLDPWD/work/ctrl.swf" PLUGIN="$OLDPWD/work/plug/Flash.plugin" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 9; screencapture -x $OUT/d1.png; sleep 5
grep -a "DidCreate\|HandleDocumentLoad\|resolved\|spawn" /tmp/shim.log | head
