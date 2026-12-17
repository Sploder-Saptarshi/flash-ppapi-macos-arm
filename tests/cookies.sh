# Cookie test: Chromium session cookie (HttpOnly sid) must reach the SWF's own requests; Set-Cookie from the server must reach Chromium.
python3 tools/mkswf_cookie.py work/ck.swf
bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -2 $OUT/build.log
cp tests/electron/main.js work/el/main.js; cp electron/flash-cookies.js work/el/flash-cookies.js
pkill -f "Flash Player.app"; pkill -f Electron; pkill -f cookie_server.py
python3 tests/cookie_server.py work/ck.swf > $OUT/srv.log 2>&1 &
sleep 2; osascript -e 'tell application "System Events" to tell process "UserNotificationCenter" to click button "Allow" of window 1' >/dev/null 2>&1; sleep 1
rm -rf /tmp/ckdir
(cd work/el && FLASH_COOKIES=1 FLASH_COOKIE_DIR=/tmp/ckdir SET_COOKIE=1 PAGE="http://127.0.0.1:8099/page.html" PLUGIN="$OLDPWD/work/plug/Flash.plugin" SHIM_LOG=/tmp/shim.log WAIT_MS=14000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 9; screencapture -x $OUT/ck.png; sleep 6
echo "--- server"; cat $OUT/srv.log; echo "--- electron"; grep -a "cookies\]\|flash-cookies\|host\] cookies" $OUT/el.log; cat /tmp/ckdir/*.json; pkill -f cookie_server.py
