tail -3 ~/gproj/import.log | cut -c1-200; LINES_OUT=60 bash tools/ghidra_run.sh FindEI.java | grep -E "STR|xref|ERROR|Abort"
