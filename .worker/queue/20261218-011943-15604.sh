G=$(ls -d /opt/homebrew/Cellar/ghidra/*/libexec | head -1)
RNG="10179f3f0-10179f470,101890dd0-101890dd7" "$G/support/analyzeHeadless" ~/gx86proj pp -process pp.macho -noanalysis -scriptPath "$PWD/tools/ghidra" -postScript RefRng.java 2>&1 | grep -a "^## \|REF \|ERROR" | head -80
