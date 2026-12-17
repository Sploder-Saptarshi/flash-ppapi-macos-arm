pkill -f ghidra 2>/dev/null; sleep 1
if ! ls ~/gproj/fp.rep/idata/* >/dev/null 2>&1 || [ -n "$REBOOT" ]; then rm -rf ~/gproj; bash tools/ghidra_boot.sh > $OUT/boot.log 2>&1; tail -5 $OUT/boot.log; fi
DEC="1000ac1dc 1000ad7f4 1000ad768 1000ac41c" N=900 bash tools/ghidra_dec.sh | grep -av "^    /opt\|^openjdk\|^OpenJDK"
