# Electron with the Chromium sandbox ENABLED (no --no-sandbox): what does the sandbox deny?
SANDBOX=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
sleep 1; ps aux | grep -i -E "Electron|Flash" | grep -v grep | awk '{print $11,$12,$13,$14}' | cut -c1-200 | head
log show --last 2m --style compact --predicate 'eventMessage CONTAINS "Sandbox:" AND eventMessage CONTAINS "deny"' 2>/dev/null | cut -c1-300 | tail -25
ls -la /tmp/shim.log /tmp/flashshim-* 2>&1 | head
