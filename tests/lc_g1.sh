brew list ghidra >/dev/null 2>&1 || brew install ghidra 2>&1 | tail -2
bash tests/electron_shim.sh > $OUT/build.log 2>&1
bash tools/ghidra_import.sh
sleep 5; while pgrep -f analyzeHeadless >/dev/null; do sleep 10; done
tail -2 ~/gproj/import.log | cut -c1-200
STRS="HcwLc_,.network.localconnection.idle,LocalConnection.connect" LINES_OUT=60 bash tools/ghidra_run.sh FindStr.java
