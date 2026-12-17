# .swf as the top-level document (HandleDocumentLoad)
python3 tools/mkswf_ctrl.py work/ctrl.swf
bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -3 $OUT/build.log; grep -a "error" $OUT/build.log | head
pkill -f "Flash Player.app"; cp tests/electron/main.js work/el/main.js
(cd work/el && PAGE="$OLDPWD/work/ctrl.swf" PLUGIN="$OLDPWD/work/plug/Flash.plugin" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 9; screencapture -x $OUT/d1.png; sleep 5
grep -a "DidCreate\|HandleDocumentLoad\|resolved\|spawn\|view inst" /tmp/shim.log | head -20; sleep 3; grep -o -i -E "<(embed|object|body|html)[^>]{0,300}" /tmp/dom.html | head -6
