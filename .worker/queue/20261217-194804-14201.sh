c=$(find . -name core.bundle -type f | head -1)
otool -l "$c" | grep -A3 "segname __TEXT" | head -5
otool -tvV -p -arch arm64 "$c" 2>/dev/null | head -0
lldb -b -o "target create $c" -o "disassemble -s 0x4ff7d0 -c 90" 2>&1 | head -120
