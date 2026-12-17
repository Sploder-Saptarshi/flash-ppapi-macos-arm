# wait for analysis then run FindStr
while pgrep -f analyzeHeadless >/dev/null; do sleep 10; done
tail -2 ~/gproj/import.log | cut -c1-200
STRS="ASnative,ASSetNative,ASSetNativeAccessor,ASSetPropFlags,getSWFVersion" LINES_OUT=200 bash tools/ghidra_run.sh FindStr.java
