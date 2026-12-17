f=~/gcore/core.bundle
for r in 448bc0:576 43ab80:416 36b7e0:512 3c6740:512; do o=${r%%:*}; l=${r##*:}; echo "R $o $l"; dd if=$f bs=1 skip=$((0x$o)) count=$l 2>/dev/null | base64; done > $OUT/ranges.txt
wc -l $OUT/ranges.txt
