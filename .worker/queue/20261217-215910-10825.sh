export BROKER=1 SANDBOX=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 FLASH_TRACE=1
bash tests/sploder.sh 2>&1 | cut -c1-200
for n in play ppg; do echo "== $n ei:"; grep -a "ei \|\[host\] ei" $OUT/$n/*.log 2>/dev/null | cut -c1-220 | head -12; done
