rm -f ~/gproj/fp/*.lock ~/gproj/fp/*.lock~ 2>/dev/null
pkill -f ghidra 2>/dev/null; sleep 1
[ -f ~/gproj/fp.gpr ] || bash tools/ghidra_boot.sh > $OUT/boot.log 2>&1
ls ~/gproj
DEC=${DEC:-1000acbc0} N=${N:-400} bash tools/ghidra_dec.sh | grep -av "^    /opt\|^openjdk\|^OpenJDK"
