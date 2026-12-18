cp tests/swf/lc_self.swf work/
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
clang -o work/shmdump tests/shmdump.c
P=work/plug/Flash.plugin; export SANDBOX=1 AUTOBROKER=1 BROKER_LOG=$OUT/broker.log
echo "<html><body><script>function objid(x){return 1}</script><embed type='application/x-shockwave-flash' src='file://$PWD/work/lc_self.swf' width=200 height=100></body></html>" > work/el/lc_self.html
pkill -f "Flash Player.app"; pkill -f flash-broker
ipcrm -M 0x53414e44 2>&1 | head -1
(cd work/el && FLASH_TRACE=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 PAGE="$PWD/lc_self.html" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el_self.log 2>&1 &)
sleep 12; echo "== shm dump (self test running)"; work/shmdump | head -60; ipcs -m | head -6
sleep 6; grep -a "\[page\] LC" $OUT/el_self.log | sort | uniq -c
