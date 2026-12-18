# LC with host tracing of sem/shm calls
cp tests/swf/lc_recv.swf tests/swf/lc_send.swf work/
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -3 $OUT/build.log | cut -c1-200
P=work/plug/Flash.plugin; export SANDBOX=1 AUTOBROKER=1 BROKER_LOG=$OUT/broker.log
cat > work/el/lc_file.html <<X
<html><body><script>function objid(x){return 1}</script>
<embed type='application/x-shockwave-flash' src='file://$PWD/work/lc_recv.swf' width=200 height=100>
<embed type='application/x-shockwave-flash' src='file://$PWD/work/lc_send.swf' width=200 height=100></body></html>
X
pkill -f "Flash Player.app"; pkill -f flash-broker; rm -f /tmp/shim.log
(cd work/el && FLASH_TRACE=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 PAGE="$PWD/lc_file.html" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=16000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 21
grep -a "lc sem\|lc shm\|\[page\] LC" $OUT/el.log | cut -c1-200 | head -40
ipcs -m -a 2>&1 | head -12; sysctl kern.sysv.shmmax kern.sysv.shmseg kern.sysv.shmall
