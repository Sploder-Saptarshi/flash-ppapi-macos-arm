BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
P=work/plug/Flash.plugin
run(){ pkill -f "Flash Player.app"; rm -f /tmp/shim.log
 (cd work/el && EL_FLAGS="$1" PAGE="$PWD/page.html" PLUGIN="$OLDPWD/$P" SHIM_LOG=/tmp/shim.log WAIT_MS=11000 ./node_modules/.bin/electron . > $OUT/el_$2.log 2>&1 &)
 sleep 13; echo "== $2 [$1]"; grep -a FPS /tmp/shim.log | tail -3; }
echo "<html><body style='margin:0'><embed type='application/x-shockwave-flash' src='file://$PWD/work/anim.swf' width=400 height=300></body></html>" > work/el/page.html
run "" base
run "--disable-frame-rate-limit --disable-gpu-vsync" novsync
run "--disable-gpu --disable-software-rasterizer" nogpu
run "--enable-gpu-rasterization --ignore-gpu-blocklist" gpuras
