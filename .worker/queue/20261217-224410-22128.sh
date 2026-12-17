date; ls -lt ~/Library/Logs/DiagnosticReports/ | head -5
f="$HOME/Library/Logs/DiagnosticReports/$(ls -t ~/Library/Logs/DiagnosticReports/ | grep -a '^Flash' | head -1)"; echo "== $f"
python3 - "$f" <<'PY'
import sys,json
t=open(sys.argv[1]).read().split('\n',1); b=json.loads(t[1])
print(json.loads(t[0]).get('timestamp'), b.get('exception'), b.get('termination'))
im=b['usedImages']
th=b['threads'][b['faultingThread']]
for fr in th['frames'][:14]:
    i=fr.get('imageIndex'); print(' ', im[i].get('name') if i is not None else None, hex(fr.get('imageOffset',0)), fr.get('symbol'))
PY
