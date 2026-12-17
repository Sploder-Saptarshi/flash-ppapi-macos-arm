c=$(find . -name core.bundle -type f | head -1)
otool -tvV "$c" > /tmp/all.s 2>&1
n=$(grep -n "^00000001004fe9cc" /tmp/all.s | cut -d: -f1); sed -n "$((n-70)),$((n+60))p" /tmp/all.s | grep -v "^\s*$"
