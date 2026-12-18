cp tests/swf/lc_self_anim.swf work/
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
P=work/plug/Flash.plugin; export SANDBOX=1 AUTOBROKER=1 BROKER_LOG=$OUT/broker.log
for M in 1 2; do
EM="<embed type='application/x-shockwave-flash' src='file://$PWD/work/lc_self_anim.swf' width=200 height=100>"
echo "<html><body><script>function objid(x){return 1}</script>$EM</body></html>" > work/el/lc_p.html
pkill -f "Flash Player.app"; pkill -f flash-broker; ipcrm -M 0x53414e44 2>/dev/null
(cd work/el && LC_PROBE=$M FLASH_TRACE=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 PAGE="$PWD/lc_p.html" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el_p$M.log 2>&1 &)
sleep 19; echo "=== LC_PROBE=$M"; grep -a "\[page\] LC" $OUT/el_p$M.log | sort | uniq -c; grep -a "lcprobe" $OUT/broker.log | sort | uniq -c | head -5
done
