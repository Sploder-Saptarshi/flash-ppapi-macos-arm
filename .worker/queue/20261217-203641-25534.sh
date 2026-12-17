# Electron with the Chromium sandbox ENABLED (no --no-sandbox): what does the plugin manage to do?
export SHIM_PROBE=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1
SANDBOX=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
grep -E "\[shim\]|sandbox|Sandbox|plugin|ppapi|PPAPI" $OUT/el.log | grep PROBE | head -30
