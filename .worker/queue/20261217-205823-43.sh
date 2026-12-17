f=~/gcore/core.bundle
dd if=$f bs=4096 skip=$((0x94c000/4096)) count=$((0x20000/4096)) 2>/dev/null | base64 > $OUT/as2.b64
wc -c $OUT/as2.b64
