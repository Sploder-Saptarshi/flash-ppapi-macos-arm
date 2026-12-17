bash tests/electron_shim.sh > $OUT/build.log 2>&1
c=$(find "$PWD/work" -name core.bundle -type f | head -1); echo core=$c
mkdir -p ~/gcore; cp "$c" ~/gcore/core.bundle
xxd -s 0x9553c0 -l 0x500 ~/gcore/core.bundle
which lldb; lldb --version; DevToolsSecurity -status
