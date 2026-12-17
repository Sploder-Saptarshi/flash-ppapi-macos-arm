c=$(find . -name core.bundle -type f | head -1)
echo core=$c
otool -l "$c" | grep -A4 -E "sectname __(cstring|text)" | grep -E "sectname|addr|size" | head -12
otool -s __TEXT __cstring "$c" > /dev/null 2>&1
# find string vmaddrs
python3 - "$c" <<'PY'
import sys,re
d=open(sys.argv[1],'rb').read()
for s in [b"_callOut\0",b"_evalJS\0",b"_addCallback\0",b"_initJS\0"]:
    for m in re.finditer(re.escape(s),d):
        print(s,hex(m.start()))
PY
