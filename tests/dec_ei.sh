export AT=1000acbc0 B=0 A=48; bash tools/ghidra_run.sh Disasm.java | grep -a "Disasm" | cut -c1-160
