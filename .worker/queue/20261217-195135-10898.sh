c=$(find . -name core.bundle -type f | head -1)
otool -tvV "$c" > /tmp/all.s 2>&1
n=$(grep -n "^00000001004fdaec" /tmp/all.s | cut -d: -f1); sed -n "${n},$((n+40))p" /tmp/all.s
echo =====
n=$(grep -n "^00000001004fdbac" /tmp/all.s | cut -d: -f1); sed -n "${n},$((n+200))p" /tmp/all.s | grep -n "Objc\|bl\b\|ret" | head -80
