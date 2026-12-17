# ExternalInterface probe: AS2 SWF (tools/mkswf_ei.py) does available/call("hello",42)/addCallback("fromJS"); page calls embed.fromJS(7) after 6s.
# MODE=direct (default, no sandbox) or MODE=sandbox (Chromium sandbox + autostarted flash-broker)
python3 tools/mkswf_ei.py work/ei.swf
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -2 $OUT/build.log
cat > work/el/ei.html <<X
<html><body style='margin:0'><script>
function objid(x){ console.log('OBJID='+x); return 1; }
function hello(x){ document.title='HELLO'+x; console.log('JS hello('+x+') called'); return x+1; }
setTimeout(function(){ var e=document.querySelector('embed'); console.log('FROMJS typeof='+typeof e.fromJS);
  try { console.log('FROMJS result='+e.fromJS(7)); } catch(x) { console.log('FROMJS err '+x); } }, 6000);
</script><embed id='flashobj' type='application/x-shockwave-flash' src='file://$PWD/work/ei.swf' width=400 height=300></body></html>
X
pkill -f "Flash Player.app"; pkill -f flash-broker; rm -f /tmp/shim.log
P=work/plug/Flash.plugin
if [ "$MODE" = sandbox ]; then export SANDBOX=1 AUTOBROKER=1 BROKER_LOG=$OUT/broker.log; fi
(cd work/el && FLASH_TRACE=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 PAGE="$PWD/ei.html" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 11; screencapture -x $OUT/ei.png; sleep 6
grep -a -E "OBJID|\[page\]|\[host\] ei|\[shim\] ei|GetInstanceObject|ei ifaces" $OUT/el.log | head -40; grep -a "ei " /tmp/shim.log | head -20
grep -a "broker mode\|broker connect\|spawn rc" $OUT/el.log | head -4; tail -4 $OUT/broker.log
