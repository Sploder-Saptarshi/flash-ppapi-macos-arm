date; ls -lt ~/Library/Logs/DiagnosticReports/ | head -8
for f in $(ls -t ~/Library/Logs/DiagnosticReports/Flash*.ips | head -3); do echo "== $f"; python3 - "$f" <<'PY'
import sys,json
t=open(sys.argv[1]).read().split('\n',1); b=json.loads(t[1])
print(json.loads(t[0]).get('timestamp'), b.get('exception'))
th=b['threads'][b['faultingThread']]
for fr in th['frames'][:10]: print(' ',fr.get('imageIndex'), fr.get('imageOffset'), fr.get('symbol'))
print(' images:', [(i,x.get('name')) for i,x in enumerate(b['usedImages'][:8])])
PY
done
