export ADDRS="$DEC"; LINES_OUT=400 bash tools/ghidra_run.sh Decomp.java | grep -a "Decomp.java>" | sed 's/^.*Decomp.java> //' > $OUT/dec.txt; wc -l $OUT/dec.txt; head -${N:-150} $OUT/dec.txt
