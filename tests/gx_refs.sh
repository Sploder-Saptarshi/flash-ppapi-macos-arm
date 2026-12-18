G=$(ls -d /opt/homebrew/Cellar/ghidra/*/libexec | head -1)
"$G/support/analyzeHeadless" ~/gx86proj pp -process pp.macho -noanalysis -scriptPath "$PWD/tools/ghidra" -postScript Info.java 2>&1 | grep -a "Info.java>"
