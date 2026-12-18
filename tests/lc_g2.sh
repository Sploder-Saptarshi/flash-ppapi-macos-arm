SYMS="sem_open,sem_wait,sem_post,mmap" LINES_OUT=80 bash tools/ghidra_run.sh SymRefs.java | grep -a "SymRefs.java>" | cut -c1-160
echo ===DEC; DEC="10035f9b0" N=120 bash tools/ghidra_dec.sh
