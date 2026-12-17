f=$(ls -t ~/Library/Logs/DiagnosticReports/Flash*.ips | sed -n 2p); python3 - "$f" <<"E"
import sys,json
t=open(sys.argv[1]).read().split("\n",1)
d=json.loads(t[1])
print(d.get("exception"),d.get("termination"))
th=[x for x in d["threads"] if x.get("triggered")][0]
im=d["usedImages"]
for fr in th["frames"][:12]:
    print(im[fr["imageIndex"]].get("name"),hex(fr["imageOffset"]),fr.get("symbol"))
E
