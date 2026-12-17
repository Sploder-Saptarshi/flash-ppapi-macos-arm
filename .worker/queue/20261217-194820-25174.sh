c=$(find . -name core.bundle -type f | head -1)
otool -tvV "$c" > /tmp/all.s 2>&1
awk '/^0000000100(4ff7d0|4ff7d)/{f=1} f{print} /^00000001004ffcd8/{exit}' /tmp/all.s | head -5
grep -n "^0000000100(4ff7d0)" /tmp/all.s | head
a=$(grep -n "^00000001004ff7d0" /tmp/all.s | cut -d: -f1); echo start=$a; sed -n "${a},$((a+150))p" /tmp/all.s
