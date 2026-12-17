if [ ! -f ~/gproj/ok ]; then pkill -f analyzeHeadless; sleep 1; rm -rf ~/gproj; bash tools/ghidra_boot.sh > $OUT/boot.log 2>&1; touch ~/gproj/ok; fi
for i in $(seq 1 400); do grep -aq "Import succeeded\|Saving file\|REPORT: Analysis\|Analysis succeeded" ~/gproj/import.log 2>/dev/null && ! pgrep -f analyzeHeadless >/dev/null && break; sleep 3; done
tail -3 ~/gproj/import.log
DEC=${DEC:-1000acbc0} N=${N:-400} bash tools/ghidra_dec.sh | grep -av "^    /opt\|^openjdk\|^OpenJDK"
