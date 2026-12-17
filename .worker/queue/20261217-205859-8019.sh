c=$(find "$PWD/work" -name core.bundle -type f | head -1)
clang -O1 -o /tmp/scan_tables tools/scan_tables.c && /tmp/scan_tables "$c" 5 > $OUT/runs.txt 2>&1; wc -l $OUT/runs.txt; head -60 $OUT/runs.txt | cut -c1-200
