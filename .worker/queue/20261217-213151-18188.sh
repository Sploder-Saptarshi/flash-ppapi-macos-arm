FNS=10036b628 bash tools/ghidra_run.sh Callers.java | grep -a "CALLERS\|    " | grep -av /opt
AT=1000acbc0 B=0 A=14 bash tools/ghidra_run.sh Disasm.java | grep -a "DISASM\|  10"
