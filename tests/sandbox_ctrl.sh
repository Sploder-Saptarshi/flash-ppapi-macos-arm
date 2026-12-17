# Sandbox ON + broker: controls test (mouse/keys) — compare with tests/ctrl.sh
export BROKER=1 SANDBOX=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1
bash tests/ctrl.sh
grep -E "\[shim\] (spawn|broker)" $OUT/el.log | head -3; tail -3 $OUT/broker.log
