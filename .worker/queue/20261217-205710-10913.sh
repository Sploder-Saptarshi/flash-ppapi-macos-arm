c=$(find "$PWD/work" -name core.bundle -type f | head -1)
clang -O1 -o /tmp/scan_native tools/scan_native.c && /tmp/scan_native "$c" 2>&1 | head -150
