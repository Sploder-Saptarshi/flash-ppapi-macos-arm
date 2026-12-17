c=$(find . -name core.bundle -type f | head -1)
otool -tvV "$c" > /tmp/all.s 2>&1
n=$(grep -n "^00000001004fef4c" /tmp/all.s | cut -d: -f1); sed -n "${n},$((n+34))p" /tmp/all.s
