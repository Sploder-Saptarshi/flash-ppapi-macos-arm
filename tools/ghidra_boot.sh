brew list ghidra >/dev/null 2>&1 || brew install ghidra 2>&1 | tail -2
bash tests/electron_shim.sh > $OUT/build.log 2>&1
bash tools/ghidra_import.sh
