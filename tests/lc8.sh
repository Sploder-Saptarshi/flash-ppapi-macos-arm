cp tests/swf/lc_self_anim.swf work/
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
clang -o work/shmdump tests/shmdump.c
P=work/plug/Flash.plugin; export SANDBOX=1 AUTOBROKER=1 BROKER_LOG=$OUT/broker.log
echo "<html><body><script>function objid(x){return 1}</script><embed type='application/x-shockwave-flash' src='file://$PWD/work/lc_self_anim.swf' width=200 height=100></body></html>" > work/el/lc_p.html
pkill -f "Flash Player.app"; pkill -f flash-broker; ipcrm -M 0x53414e44 2>/dev/null
(cd work/el && LC_PROBE=1 FLASH_TRACE=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 PAGE="$PWD/lc_p.html" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el_p.log 2>&1 &)
sleep 11; work/shmdump > $OUT/dump.txt 2>&1; head -50 $OUT/dump.txt
sleep 8; grep -a "lcprobe \(listener\|mgr fields\)" $OUT/broker.log | sort | uniq -c | head
