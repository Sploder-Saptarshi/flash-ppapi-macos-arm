# usage: ghidra_run.sh Script.java   (project ~/gproj/fp already analyzed)
G=/opt/homebrew/Cellar/ghidra/12.2/libexec
"$G/support/analyzeHeadless" ~/gproj fp -process core.bundle -noanalysis -scriptPath "$PWD/tools/ghidra" -postScript "$1" 2>&1 | grep -v -E "^(INFO|WARN)  *\(" | tail -${LINES_OUT:-80}
