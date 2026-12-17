import sys, lief
M = lief.MachO
b = M.parse(sys.argv[1]).at(0) if hasattr(M.parse(sys.argv[1]),'at') else M.parse(sys.argv[1])
for s in b.segments:
    print("SEG", s.name, hex(s.virtual_address), hex(s.virtual_size), "file", hex(s.file_offset), hex(s.file_size), "init", s.init_protection)
    for sec in s.sections:
        print("   SEC", sec.name, hex(sec.virtual_address), hex(sec.size), "off", hex(sec.offset))
import re
for s in b.segments:
    if s.name in ("__TEXT","__DATA","__DATA_CONST"):
        d = bytes(s.content); 
        runs = sorted(((m.end()-m.start(), s.virtual_address+m.start()) for m in re.finditer(b'\x00{32,}', d)), reverse=True)[:6]
        print("ZERORUNS", s.name, [(n, hex(a)) for n,a in runs])
print("free LC space:", len(list(b.commands)), "cmds")
