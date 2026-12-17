H="work/plug/Flash.plugin/Contents/Resources/host/Flash Player.app/Contents/MacOS"
rm -f /tmp/eishm; ( FLASH_TRACE=1 FLASH_CORE="$PWD/$H/core.bundle" FLASH_SHM=/tmp/eishm perl -e 'alarm 8; exec @ARGV' "$H/Flash Player" "$PWD/work/ei.swf" > $OUT/host.log 2>&1 )
cat $OUT/host.log | head -20
xxd -l 32 /tmp/eishm
f=$(ls -t ~/Library/Logs/DiagnosticReports/Flash*.ips | head -1); echo $f; python3 - "$f" <<'PY'
import sys,json
t=open(sys.argv[1]).read().split('\n',1)
h=json.loads(t[0]); b=json.loads(t[1])
print(h.get('timestamp'), b.get('exception'), b.get('termination'))
th=b['threads'][b['faultingThread']]
for fr in th['frames'][:12]: print(fr.get('imageIndex'), fr.get('imageOffset'), fr.get('symbol'))
PY
