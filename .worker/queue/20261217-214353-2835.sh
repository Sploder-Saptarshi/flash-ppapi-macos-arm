H="work/plug/Flash.plugin/Contents/Resources/host/Flash Player.app/Contents/MacOS"
for o in 0xacc8c 0xaccf0 0xad618 0x43aff4 0x2000 0x2020 0x2040; do echo -n "$o: "; xxd -s $((o)) -l 16 -p "$H/core.bundle"; done
python3 tools/caves.py "$H/core.bundle" 2>&1 | head -20
