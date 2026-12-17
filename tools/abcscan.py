import sys,struct
d=open(sys.argv[1],'rb').read()
tgt=d.find(b"_callOut\0"); print("callOut file off",hex(tgt))
# candidates: ABC header 10 00 2e 00 before tgt
pos=tgt; cands=[]
while True:
    pos=d.rfind(b"\x10\x00\x2e\x00",0,pos)
    if pos<0 or tgt-pos>6_000_000: break
    cands.append(pos)
    if len(cands)>30: break
print("header cands",[hex(c) for c in cands])
class R:
    def __init__(s,d,p): s.d=d; s.p=p
    def u30(s):
        v=0;sh=0
        while True:
            b=s.d[s.p]; s.p+=1; v|=(b&0x7f)<<sh; sh+=7
            if not b&0x80: return v
    def u8(s): b=s.d[s.p]; s.p+=1; return b
    def u16(s): v=s.d[s.p]|s.d[s.p+1]<<8; s.p+=2; return v
    def s24(s): v=s.d[s.p]|s.d[s.p+1]<<8|s.d[s.p+2]<<16; s.p+=3; return v-(1<<24) if v&0x800000 else v
def parse(start):
    r=R(d,start+4)
    n=r.u30(); [r.u30() for _ in range(max(n-1,0))]
    n=r.u30(); r.p+=8*max(n-1,0)
    n=r.u30(); [r.u30() for _ in range(max(n-1,0))]
    strs=[None]
    n=r.u30()
    for _ in range(max(n-1,0)):
        l=r.u30(); strs.append(d[r.p:r.p+l].decode('utf8','replace')); r.p+=l
    ns=[None]; n=r.u30()
    for _ in range(max(n-1,0)): k=r.u8(); nm=r.u30(); ns.append((k,nm))
    nss=[None]; n=r.u30()
    for _ in range(max(n-1,0)):
        c=r.u30(); [r.u30() for _ in range(c)]
    mn=[None]; n=r.u30()
    for _ in range(max(n-1,0)):
        k=r.u8()
        if k in(7,0xd): ns_=r.u30(); nm=r.u30(); mn.append(strs[nm])
        elif k in(0xf,0x10): nm=r.u30(); mn.append(strs[nm])
        elif k in(0x11,0x12): mn.append(None)
        elif k in(9,0xe): nm=r.u30(); r.u30(); mn.append(strs[nm])
        elif k in(0x1b,0x1c): r.u30(); mn.append(None)
        elif k==0x1d:
            r.u30(); c=r.u30(); [r.u30() for _ in range(c)]; mn.append(None)
        else: raise Exception("mn kind %x"%k)
    # methods
    nm_=r.u30(); methods=[]
    for i in range(nm_):
        pc=r.u30(); rt=r.u30(); [r.u30() for _ in range(pc)]
        name=r.u30(); flags=r.u8()
        if flags&8:
            oc=r.u30()
            for _ in range(oc): r.u30(); r.u8()
        if flags&0x80: [r.u30() for _ in range(pc)]
        methods.append((strs[name] if name else None,flags))
    return r,strs,mn,methods
for c in cands:
    try:
        r,strs,mn,methods=parse(c)
    except Exception as e:
        import traceback; traceback.print_exc(); print(hex(c),"parse fail",e); continue
    hits=[i for i,(n,f) in enumerate(methods) if n and any(x in n for x in("_callOut","_evalJS","_initJS","_addCallback","ExternalInterface"))]
    print(hex(c),"methods",len(methods),"strs",len(strs),"hits",hits[:20],[methods[i] for i in hits[:20]])
