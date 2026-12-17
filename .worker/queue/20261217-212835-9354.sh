DEC=1000ad598 N=300 bash tools/ghidra_dec.sh | grep -av "^    /opt\|^openjdk\|^OpenJDK"; RANGES=100a6d178:12,100a6d1b0:12 bash tools/ghidra_run.sh Ptrs.java | grep -a "PTRS\|  +0x"
