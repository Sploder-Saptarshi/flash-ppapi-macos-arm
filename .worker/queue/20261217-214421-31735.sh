# headless: run patched host on the EI probe, report the probe's square colour (green=available, blue=call returned non-null, yellow=callback ran)
H="work/plug/Flash.plugin/Contents/Resources/host/Flash Player.app/Contents/MacOS"
rm -f /tmp/eishm; ( FLASH_TRACE=1 FLASH_CORE="$PWD/$H/core.bundle" FLASH_SHM=/tmp/eishm perl -e 'alarm 6; exec @ARGV' "$H/Flash Player" "$PWD/work/ei.swf" > $OUT/host.log 2>&1 )
head -20 $OUT/host.log
python3 - <<'PY'
import struct
d=open('/tmp/eishm','rb').read(); m,w,h,st,seq=struct.unpack_from('<5I',d,0)
off=64+256*20+(seq&1)*2048*1536*4
for (x,y) in ((100,100),(60,60)):
    r=off+(h-1-y)*st+x*4; print('pixel',x,y,'BGRA',d[r:r+4].hex(),'seq',seq)
PY
