bash tests/electron_shim.sh > $OUT/build.log 2>&1
for n in play ppg; do
  if [ $n = play ]; then export URL='https://www.sploder.net/games/play.php?&s=113_1645'; else export URL='https://www.sploder.net/make/ppg.php'; fi
  OUT2=$OUT/$n; mkdir -p $OUT2; OUT=$OUT2 WAIT_MS=30000 bash tests/url.sh 2>&1 | grep -a "FPS\|swf\|ERROR" | head -6
  echo "== $n cookies:"; cat /tmp/ckdir-url/*.json | head -c 600; echo
done
