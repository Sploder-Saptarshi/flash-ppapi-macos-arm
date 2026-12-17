FN=1000acbc0 PAT="#0x440" bash tools/ghidra_run.sh Scan.java | grep -a "MATCH\|   10"
FN=1000ad598 PAT="#0x470" bash tools/ghidra_run.sh Scan.java | grep -a "MATCH\|   10"
FN=1000acbc0 PAT="#0x1c8" bash tools/ghidra_run.sh Scan.java | grep -a "MATCH\|   10"
