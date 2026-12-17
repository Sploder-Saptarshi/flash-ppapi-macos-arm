c=$(find "$PWD/work" -name core.bundle -type f | head -1)
mkdir -p ~/gproj ~/gcore; cp "$c" ~/gcore/core.bundle   # path without "Flash Player.app" (tests pkill that pattern)
G=/opt/homebrew/Cellar/ghidra/12.2/libexec
rm -rf ~/gproj/fp*
setsid nohup "$G/support/analyzeHeadless" ~/gproj fp -import ~/gcore/core.bundle -overwrite > ~/gproj/import.log 2>&1 &
echo started
