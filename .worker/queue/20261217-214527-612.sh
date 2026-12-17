[ -d ~/gproj/fp ] || bash tools/ghidra_boot.sh > $OUT/boot.log 2>&1
DEC=${DEC:-1000acbc0} N=${N:-400} bash tools/ghidra_dec.sh | grep -av "^    /opt\|^openjdk\|^OpenJDK"
