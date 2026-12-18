C="work/sa/Flash Player.app/Contents/MacOS/Flash Player"
echo "== imports of interest"; nm -u "$C" | grep -iE "shm_|sem_|bootstrap|CFMessagePort|CFNotification|NSDistributed|mmap|flock|mach_port|notify_" | head -30
echo "== strings"; strings -a "$C" | grep -iE "localconn|LocalConnection|MacromediaLC|/tmp/|shm|lc_|ConnectionPrefix|\.lc" | head -40
echo "== ghidra string xrefs"
