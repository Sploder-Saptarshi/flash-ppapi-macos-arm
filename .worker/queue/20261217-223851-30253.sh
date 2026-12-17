export FNS=1000ac080,1000aba40,1000ac17c,1000ad868,1000ad4e4,1000ad580; bash tools/ghidra_run.sh Callers.java | grep -a "CALLERS\|from" | cut -c1-140
export TGT=1000ac080,1000aba40,1000ac17c,1000ad4e4,1000ad580; bash tools/ghidra_run.sh FindPtr.java | grep -a "PTR" | cut -c1-140
