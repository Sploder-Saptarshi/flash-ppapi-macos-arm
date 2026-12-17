bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -4 $OUT/build.log
URL='https://www.sploder.net/games/play.php?&s=113_1645' WAIT_MS=30000 bash tests/url.sh
