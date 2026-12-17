# Sandbox ON + broker: Sploder play/ppg + cookies
export BROKER=1 SANDBOX=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1
bash tests/sploder.sh
tail -3 $OUT/broker.log
