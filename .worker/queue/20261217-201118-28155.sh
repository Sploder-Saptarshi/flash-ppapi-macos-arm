tail -c 300 ~/gproj/import.log | tr "\n" " "; pgrep -f analyzeHeadless >/dev/null && echo RUNNING || echo FINISHED
