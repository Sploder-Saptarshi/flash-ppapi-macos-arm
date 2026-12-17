export ADDRS="$DEC"; export LINES_OUT=2000; bash tools/ghidra_run.sh Decomp.java > $OUT/dec_raw.txt 2>&1; wc -l $OUT/dec_raw.txt; sed -n "1,${N:-150}p" $OUT/dec_raw.txt | grep -av "^INFO\|^WARN"
