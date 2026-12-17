c=$(find . -name core.bundle -type f | head -1)
otool -tvV "$c" > /tmp/all.s 2>&1
for a in 4fd9d8; do n=$(grep -n "^0000000100$a" /tmp/all.s | cut -d: -f1); sed -n "${n},$((n+70))p" /tmp/all.s; echo ======; done
n=$(grep -n "^00000001004fefcc" /tmp/all.s | cut -d: -f1); sed -n "${n},$((n+130))p" /tmp/all.s
