SYMS="shmget,shmat,shmctl,sem_close,sem_unlink,kill" LINES_OUT=60 bash tools/ghidra_run.sh SymRefs.java | grep -a "SymRefs.java>" | grep -a "SYM\|REF 100b" | cut -c1-120
