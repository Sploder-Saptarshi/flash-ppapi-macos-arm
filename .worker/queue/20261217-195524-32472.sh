c=$(find . -name core.bundle -type f | head -1)
otool -tvV "$c" > /tmp/all.s 2>&1
n=$(grep -n "^00000001003fb2f0" /tmp/all.s | cut -d: -f1); sed -n "${n},$((n+60))p" /tmp/all.s
echo ====
grep -n "Objc message: -\[x[0-9]* insertText\|doCommandBySelector\|Objc selector ref: sendFlashKey" /tmp/all.s | head
