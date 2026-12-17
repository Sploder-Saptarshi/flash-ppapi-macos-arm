python3 tools/mkswf_ei.py work/ei.swf
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1; tail -3 $OUT/build.log
bash tests/ei_host.sh
