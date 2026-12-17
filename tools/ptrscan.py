import sys,struct
d=open(sys.argv[1],'rb').read()
targets=[int(x,16) for x in sys.argv[2:]]
for t in targets:
    print("target",hex(t))
    for i in range(0,len(d)-8,8):
        v=struct.unpack_from('<Q',d,i)[0]
        if v==t+0x100000000 or (v&0xfffffffff)==t and v>>36!=0 or v==t:
            print(" at fileoff",hex(i),"val",hex(v),"ctx",[hex(x) for x in struct.unpack_from('<6Q',d,max(0,i-16))])
