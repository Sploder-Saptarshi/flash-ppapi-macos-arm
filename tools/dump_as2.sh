f=~/gcore/core.bundle
dd if=$f bs=1 skip=$((0x955000)) count=$((0x4000)) 2>/dev/null | base64 > $OUT/as2.b64
wc -c $OUT/as2.b64
