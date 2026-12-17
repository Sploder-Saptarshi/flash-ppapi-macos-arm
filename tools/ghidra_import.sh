c=$(cd "$(dirname "$(find . -name core.bundle -type f | head -1)")" && pwd)/core.bundle
G=$(ls -d /opt/homebrew/Caskroom/ghidra/*/ghidra_* /opt/homebrew/Cellar/ghidra/*/libexec 2>/dev/null | head -1)
echo G=$G core=$c
mkdir -p ~/gproj
nohup "$G/support/analyzeHeadless" ~/gproj fp -import "$c" -overwrite > ~/gproj/import.log 2>&1 &
echo started
