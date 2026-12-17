export AT=1000ad270 B=0 A=40; bash tools/ghidra_run.sh Disasm.java | grep -a "Disasm" | cut -c1-160
