import base64,struct,sys
d=base64.b64decode(open(sys.argv[1]).read()); base=0x94c000
# find pool header: scan back from ExternalInterface for 0x88 with len/count consistent
i=d.find(b'ExternalInterface\x008_initJS')
print("EI at",hex(base+i))
for s in range(i-1,max(0,i-0x6000),-1):
    if d[s]==0x88:
        ln,cnt=struct.unpack_from('<HH',d,s+1)
        body=d[s+5:s+3+ln]
        parts=body.split(b'\0')
        if len(parts)>=cnt and s+3+ln>i and ln>100: 
            print("pool at",hex(base+s),"len",ln,"count",cnt); pool=parts[:cnt]; pstart=s; pend=s+3+ln; break
else: sys.exit("no pool")
print(len(pool),"strings")
OPS={0x04:'NextFrame',0x0a:'Add',0x0b:'Sub',0x0c:'Mul',0x0d:'Div',0x0e:'Eq',0x0f:'Lt',0x10:'And',0x11:'Or',0x12:'Not',0x13:'StrEq',0x14:'StrLen',0x15:'Substr',0x17:'Pop',0x1c:'GetVar',0x1d:'SetVar',0x20:'SetTarget2',0x21:'StrAdd',0x22:'GetProp',0x23:'SetProp',0x26:'Trace',0x30:'RandomNum',0x34:'GetTime',0x3a:'Delete',0x3b:'Delete2',0x3c:'DefLocal',0x3d:'CallFunc',0x3e:'Return',0x3f:'Mod',0x40:'NewObj',0x41:'DefLocal2',0x42:'InitArray',0x43:'InitObject',0x44:'TypeOf',0x47:'Add2',0x48:'Lt2',0x49:'Eq2',0x4a:'ToNum',0x4b:'ToStr',0x4c:'PushDup',0x4d:'Swap',0x4e:'GetMember',0x4f:'SetMember',0x50:'Inc',0x51:'Dec',0x52:'CallMethod',0x53:'NewMethod',0x54:'InstanceOf',0x55:'Enumerate2',0x60:'BitAnd',0x67:'Gt',0x69:'Extends',0x2b:'CastOp',0x2c:'Implements',0x00:'End'}
def push(b):
    o=[];j=0
    while j<len(b):
        t=b[j];j+=1
        if t==0:
            e=b.index(0,j);o.append(repr(b[j:e].decode('latin1')));j=e+1
        elif t==1:o.append('f%g'%struct.unpack_from('<f',b,j)[0]);j+=4
        elif t==2:o.append('null')
        elif t==3:o.append('undef')
        elif t==4:o.append('reg%d'%b[j]);j+=1
        elif t==5:o.append('bool%d'%b[j]);j+=1
        elif t==6:o.append('d%g'%struct.unpack_from('<d',b,j)[0]);j+=8
        elif t==7:o.append('i%d'%struct.unpack_from('<i',b,j)[0]);j+=4
        elif t==8:o.append('P[%d]=%r'%(b[j],pool[b[j]].decode('latin1')) if b[j]<len(pool) else 'P%d'%b[j]);j+=1
        elif t==9:v=struct.unpack_from('<H',b,j)[0];o.append('P[%d]=%r'%(v,pool[v].decode('latin1')) if v<len(pool) else 'P%d'%v);j+=2
        else:o.append('?%d'%t);break
    return ', '.join(o)
p=pend; lim=int(sys.argv[2]) if len(sys.argv)>2 else 300
n=0
while p<len(d) and n<lim:
    op=d[p]; n+=1
    if op>=0x80:
        ln=struct.unpack_from('<H',d,p+1)[0]; b=d[p+3:p+3+ln]
        if op==0x96: print(hex(base+p),'Push',push(b))
        elif op==0x9b:
            e=b.index(0); name=b[:e].decode(); k=struct.unpack_from('<H',b,e+1)[0]
            args=[];q=e+3
            for _ in range(k): z=b.index(0,q);args.append(b[q:z].decode());q=z+1
            sz=struct.unpack_from('<H',b,q)[0]; print(hex(base+p),'DefineFunction',repr(name),args,'codesize',sz)
        elif op==0x8e: print(hex(base+p),'DefineFunction2',b[:40])
        elif op==0x99: print(hex(base+p),'Jump',struct.unpack_from('<h',b,0)[0])
        elif op==0x9d: print(hex(base+p),'If',struct.unpack_from('<h',b,0)[0])
        elif op==0x88: print(hex(base+p),'ConstPool end-of-code?');break
        else: print(hex(base+p),'op%02x'%op,b.hex())
        p+=3+ln
    else:
        print(hex(base+p),OPS.get(op,'op%02x'%op)); p+=1
