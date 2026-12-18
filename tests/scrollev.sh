# Does the Sploder editor page ever call the SWF's addCallback("scrollEvent")? wheel/scroll events are sent at 20s; look for host "ei invoke" lines.
export BROKER=1 SANDBOX=1 SHIM_STDERR=1 ELECTRON_ENABLE_LOGGING=1 FLASH_TRACE=1 WHEEL=20000
bash tests/electron_shim.sh > $OUT/build.log 2>&1
export URL='https://www.sploder.net/make/ppg.php'; mkdir -p $OUT/ppg; OUT2=$OUT/ppg; OUT=$OUT2 WAIT_MS=32000 bash tests/url.sh 2>&1 | grep -a "ERROR" | head -3
echo "== ei lines:"; grep -a "DIRECT\|ei \|\[host\] ei\|scrollEvent\|invoke" $OUT/ppg/*.log | cut -c1-240 | sort | uniq -c | sort -rn | head -25
