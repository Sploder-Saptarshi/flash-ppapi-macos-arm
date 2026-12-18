G=$(ls -d /opt/homebrew/Cellar/ghidra/*/libexec | head -1)
RNG="101328ec0-101328ec8,101332900-101332908,1018977e0-1018977e8,1018992f0-1018992f8,10189b900-10189b908,1018a1b90-1018a1b98" "$G/support/analyzeHeadless" ~/gx86proj pp -process pp.macho -noanalysis -scriptPath "$PWD/tools/ghidra" -postScript RefRng.java 2>&1 | grep -a "RefRng.java>"
