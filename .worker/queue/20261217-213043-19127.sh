DEC=1000ab5dc,1000aba40 N=600 bash tools/ghidra_dec.sh | grep -av "^    /opt\|^openjdk\|^OpenJDK"; LO=1000a9000 HI=1000aca50 bash tools/ghidra_run.sh ListFns.java | grep -a " FN "
