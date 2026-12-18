cp tests/swf/lc_self_anim.swf tests/swf/lc_recv_anim.swf tests/swf/lc_send_anim.swf work/
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
P=work/plug/Flash.plugin; export SANDBOX=1 AUTOBROKER=1 BROKER_LOG=$OUT/broker.log
for T in self pair; do
if [ $T = self ]; then EM="<embed type='application/x-shockwave-flash' src='file://$PWD/work/lc_self_anim.swf' width=200 height=100>"; else EM="<embed type='application/x-shockwave-flash' src='file://$PWD/work/lc_recv_anim.swf' width=200 height=100><embed type='application/x-shockwave-flash' src='file://$PWD/work/lc_send_anim.swf' width=200 height=100>"; fi
echo "<html><body><script>function objid(x){return 1}</script>$EM</body></html>" > work/el/lc_$T.html
pkill -f "Flash Player.app"; pkill -f flash-broker; ipcrm -M 0x53414e44 2>/dev/null
(cd work/el && FLASH_TRACE=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 PAGE="$PWD/lc_$T.html" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el_$T.log 2>&1 &)
sleep 19; echo "=== $T (animated stage)"; grep -a "\[page\] LC" $OUT/el_$T.log | sort | uniq -c
done
