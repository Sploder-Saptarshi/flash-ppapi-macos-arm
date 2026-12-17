# SharedObject persistence: run the AS3 probe twice (separate Electron launches); second run must show RUN COUNT=2.
cp tests/swf/so3.swf work/ei.swf
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -2 $OUT/build.log
cat > work/el/so.html <<X
<html><body style='margin:0'><embed type='application/x-shockwave-flash' src='file://$PWD/work/ei.swf' width=400 height=300></body></html>
X
pkill -f "Flash Player.app"; pkill -f flash-broker
if [ "$MODE" = sandbox ]; then export SANDBOX=1 AUTOBROKER=1 BROKER_LOG=$OUT/broker.log; fi
for n in 1 2; do
  (cd work/el && SHIM_STDERR=1 PAGE="$PWD/so.html" PLUGIN="$OLDPWD/work/plug/Flash.plugin" WAIT_MS=9000 ./node_modules/.bin/electron . > $OUT/el$n.log 2>&1 &)
  sleep 7; screencapture -x $OUT/so$n.png; sleep 5; pkill -f "Flash Player.app"; pkill -f flash-broker; sleep 1
done
find ~/Library/Preferences/Macromedia ~/Library/Application\ Support -path "*persisttest*" 2>/dev/null | head
