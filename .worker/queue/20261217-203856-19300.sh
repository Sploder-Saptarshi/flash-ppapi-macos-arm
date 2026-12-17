# Electron with the Chromium sandbox ENABLED (no --no-sandbox): plugin talks to flash-broker over loopback TCP
export SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 BROKER=1
SANDBOX=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
grep -E "\[shim\] (spawn|broker|net|bad|FPS)" $OUT/el.log | tail -12; echo --- broker; tail -5 $OUT/broker.log
