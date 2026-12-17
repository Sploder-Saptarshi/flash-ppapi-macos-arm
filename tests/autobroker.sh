# Sandbox ON, broker started by Electron main (electron/flash-broker.js), no manual broker
export SANDBOX=1 AUTOBROKER=1 SHIM_STDERR=1 BROKER_LOG=$OUT/broker.log
bash tests/electron_shim.sh
grep -a "spawn\|broker" /tmp/shim.log | head -5; tail -3 $OUT/broker.log
