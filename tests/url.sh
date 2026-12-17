# usage: URL=... tests/url.sh  (needs work/plug built by electron_shim.sh)
P=work/plug/Flash.plugin; rm -f /tmp/shim.log /tmp/dom.html; pkill -f "Flash Player.app"
cp tests/electron/main.js work/el/main.js; cp electron/flash-cookies.js work/el/; export FLASH_COOKIES=1 FLASH_COOKIE_DIR=/tmp/ckdir-url; rm -rf $FLASH_COOKIE_DIR
(cd work/el && PAGE="$URL" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=${WAIT_MS:-25000} DOM_OUT=/tmp/dom.html ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep $(( ${WAIT_MS:-25000} / 1000 - 4 )); screencapture -x $OUT/el.png; sleep 6
cp /tmp/shim.log /tmp/dom.html $OUT/ 2>/dev/null; echo "--- shim.log"; cat /tmp/shim.log | head -40
echo "--- embed-ish DOM"; grep -o -i -E "<(embed|object)[^>]{0,400}" /tmp/dom.html | head -5
grep -E "page\]|ERROR" $OUT/el.log | head -10
