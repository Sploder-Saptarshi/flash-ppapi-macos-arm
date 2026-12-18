# Import + analyze the original x86_64 Pepper Flash plugin (32.0.0.330 from the last x86_baseline run) in a separate Ghidra project (gx86/pp), in the background.
G=/opt/homebrew/Cellar/ghidra/12.2/libexec
mkdir -p ~/gx86 ~/gx86proj; cp work/x86/PepperFlashPlayer.plugin/Contents/MacOS/PepperFlashPlayer ~/gx86/pp.macho; ls -la ~/gx86
rm -rf ~/gx86proj/pp*
nohup perl -MPOSIX -e "POSIX::setsid(); exec @ARGV" "$G/support/analyzeHeadless" ~/gx86proj pp -import ~/gx86/pp.macho -overwrite > ~/gx86proj/import.log 2>&1 &
sleep 20; tail -5 ~/gx86proj/import.log
