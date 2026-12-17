export TGT=1000aba40,1000ac080,1000ac17c,1000ac1c0,1000ac1dc,1000ac41c,1000ad588,1000ad4e4,1000ad580,1000ad768,1000ad7f4; bash tools/ghidra_run.sh FindPtr.java | grep -a "PTR\|rror" | cut -c1-160
