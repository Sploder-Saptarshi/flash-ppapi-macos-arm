DEC="10010bdc0,10010bde8,100110d70,10010e708" N=500 bash tools/ghidra_dec.sh >/dev/null; grep -av "^INFO\|^WARN\|ghidra_scripts\|^openjdk\|^OpenJDK\|^    /" $OUT/dec_raw.txt | cut -c1-150 > $OUT/dec_clean.txt; wc -l $OUT/dec_clean.txt
STRS="LocalConnection.send,LocalConnection.close,allowDomain" LINES_OUT=40 bash tools/ghidra_run.sh FindStr.java | grep -a "FindStr.java>" | cut -c1-120
