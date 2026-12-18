export STRS="HcwLc_,.network.localconnection.idle" ; bash tools/ghidra_run.sh FindStr.java 2>&1 | grep -av "^INFO\|^WARN" | head -40
