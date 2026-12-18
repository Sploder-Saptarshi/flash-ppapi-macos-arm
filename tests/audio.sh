# Audio: AS3 SWF synthesises a 440 Hz tone (SampleDataEvent). Check that the host process drives CoreAudio (sample stacks) and that the system sees an output stream.
cp tests/swf/snd3.swf work/ei.swf
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
cat > work/el/snd.html <<X
<html><body style='margin:0'><embed type='application/x-shockwave-flash' src='file://$PWD/work/ei.swf' width=200 height=100></body></html>
X
pkill -f "Flash Player.app"; pkill -f flash-broker
(cd work/el && SHIM_STDERR=1 PAGE="$PWD/snd.html" PLUGIN="$OLDPWD/work/plug/Flash.plugin" WAIT_MS=16000 ./node_modules/.bin/electron . > $OUT/el.log 2>&1 &)
sleep 9
HP=$(pgrep -f "Flash Player.app/Contents/MacOS/Flash Player" | head -1); echo "host pid=$HP"
sample $HP 2 -file $OUT/host.sample >/dev/null 2>&1
grep -a -i -c "AudioUnit\|HALC\|AURender\|AudioQueue\|CoreAudio\|AudioOutput" $OUT/host.sample
grep -a -i "AudioUnit\|HALC_\|AURender\|AudioQueue\|AudioOutput" $OUT/host.sample | sort | uniq -c | sort -rn | head -8
system_profiler SPAudioDataType 2>/dev/null | head -20
log show --last 20s --predicate 'process == "coreaudiod"' --style compact 2>/dev/null | tail -8 | cut -c1-200
