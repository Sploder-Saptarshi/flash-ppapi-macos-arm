# LocalConnection test: receiver + sender SWFs as two embeds (= two plugin instances/host processes) on one page,
# sender -> receiver ping, receiver -> sender reply. Runs over file:// and over http://127.0.0.1 (different SWF origin), in sandbox+broker mode.
cp tests/swf/lc_recv.swf tests/swf/lc_send.swf work/
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -2 $OUT/build.log
P=work/plug/Flash.plugin; export SANDBOX=1 AUTOBROKER=1 BROKER_LOG=$OUT/broker.log
(cd work && python3 -m http.server 8124 --bind 127.0.0.1 > $OUT/http.log 2>&1 &)
for MODE in file http; do
  if [ $MODE = file ]; then B="file://$PWD/work"; else B="http://127.0.0.1:8124"; fi
  cat > work/el/lc_$MODE.html <<X
<html><body style='margin:0'><script>
function objid(x){return 1}
</script>
<embed type='application/x-shockwave-flash' src='$B/lc_recv.swf' width=200 height=100 allowscriptaccess=always>
<embed type='application/x-shockwave-flash' src='$B/lc_send.swf' width=200 height=100 allowscriptaccess=always></body></html>
X
  PG="$PWD/work/el/lc_$MODE.html"; [ $MODE = http ] && PG="$B/el/lc_http.html" && mkdir -p work/el_ok && cp work/el/lc_http.html work/lc_http.html && PG="$B/lc_http.html"
  pkill -f "Flash Player.app"; pkill -f flash-broker; rm -f /tmp/shim.log
  (cd work/el && FLASH_TRACE=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 PAGE="$PG" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=16000 ./node_modules/.bin/electron . > $OUT/el_$MODE.log 2>&1 &)
  sleep 13; screencapture -x $OUT/lc_$MODE.png; sleep 8
  echo "=== LC over $MODE"; grep -a "\[page\] LC" $OUT/el_$MODE.log | sort | uniq -c | head -30
  ps aux | grep -c "[F]lash Player"
done
pkill -f "python3 -m http.server 8124"
