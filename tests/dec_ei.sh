export FNS=1000ad7f4,1000ad768,1000ac1dc,1000ac41c,1000ad588; bash tools/ghidra_run.sh Callers.java | grep -a "CALLERS\|from"
export LO=1000ac000 HI=1000ae000; bash tools/ghidra_run.sh ListFns.java | grep -a "FN " | tr '\n' ' '
export AT=1000ad840 B=0 A=8; bash tools/ghidra_run.sh Disasm.java | grep -a "Disasm" | cut -c1-120
