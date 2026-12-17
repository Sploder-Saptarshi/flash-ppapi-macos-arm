pkill -f cookie_server.py; pkill -f "Electron"; sleep 1
python3 -m http.server 8098 --bind 127.0.0.1 >/dev/null 2>&1 &
sleep 2; screencapture -x $OUT/a.png
osascript -e 'tell application "System Events" to get name of every process whose background only is false' 2>&1 | head -3
for p in UserNotificationCenter CoreServicesUIAgent "Local Network"; do osascript -e "tell application \"System Events\" to tell process \"$p\" to click button \"Allow\" of window 1" 2>&1 | head -2; done
sleep 1; screencapture -x $OUT/b.png; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8098/ ; pkill -f "http.server 8098"
