G=$(ls -d /opt/homebrew/Cellar/ghidra/*/libexec | head -1)
RNG="1328ec0-1328ec8,1332900-1332908,18977e0-18977e8,18992f0-18992f8,189b900-189b908,18a1b90-18a1b98,179f430-179f440,1890dd0-1890dd8,1890fe8-1890ff0" "$G/support/analyzeHeadless" ~/gx86proj pp -process pp.macho -noanalysis -scriptPath "$PWD/tools/ghidra" -postScript RefRng.java 2>&1 | grep -a "RefRng.java>"
