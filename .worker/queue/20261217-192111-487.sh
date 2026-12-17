set -x
python3 tools/mkswf.py work/red.swf 255 0 0
clang -arch arm64 -o work/runcore tests/runcore.c
~/venv/bin/python tools/macho_to_bundle.py "work/sa/Flash Player.app/Contents/MacOS/Flash Player" work/core.bundle
codesign --force -s - work/core.bundle
work/runcore "$PWD/work/core.bundle" "$PWD/work/red.swf" > $OUT/core.log 2>&1 &
pid=$!
sleep 10
kill -0 $pid 2>/dev/null && echo "core still running (pid $pid)" || { echo "core exited early"; wait $pid; echo "rc=$?"; }
screencapture -x $OUT/shot.png; ls -la $OUT
osascript -e 'tell application "System Events" to get name of every process whose background only is false' 2>&1 | head -3
kill $pid 2>/dev/null; sleep 1
echo "--- core.log"; cat $OUT/core.log | head -30
ls ~/Library/Logs/DiagnosticReports 2>/dev/null | tail -3
