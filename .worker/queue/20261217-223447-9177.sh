export RANGES=100a6d0d0:36; bash tools/ghidra_run.sh Ptrs.java | grep -a "+0x" | cut -c1-120
