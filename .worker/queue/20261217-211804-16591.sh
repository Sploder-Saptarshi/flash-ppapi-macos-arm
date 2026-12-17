c=$(find "$PWD/work" -name core.bundle -type f | head -1)
clang -O1 -o /tmp/scan_ids tools/scan_ids.c && for cl in 14 100; do echo "== class $cl"; /tmp/scan_ids "$c" $cl 2>&1 | head -12 | cut -c1-400; done
