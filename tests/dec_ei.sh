export LO=1000ab000 HI=1000ac080; L=$(bash tools/ghidra_run.sh ListFns.java | grep -a "FN " | sed 's/.*FN \([0-9a-f]*\) size=\([0-9]*\).*/\1:\2/'); echo "$L" | tr '\n' ' '
DEC=$(echo "$L" | awk -F: '$2<400{printf "%s,", $1}')1001a5274,1001a5708,1001a57bc N=700 bash tools/ghidra_dec.sh | grep -av "^    /opt\|^openjdk\|^OpenJDK"
