pkill -f ghidra 2>/dev/null; sleep 1
if ! ls ~/gproj/fp.rep/idata/* >/dev/null 2>&1 || [ -n "$REBOOT" ]; then rm -rf ~/gproj; bash tools/ghidra_boot.sh > $OUT/boot.log 2>&1; tail -5 $OUT/boot.log; fi
DEC=${DEC:-1000acbc0} N=${N:-400} bash tools/ghidra_dec.sh | grep -av "^    /opt\|^openjdk\|^OpenJDK"
