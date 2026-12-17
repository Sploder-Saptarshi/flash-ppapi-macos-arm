#!/usr/bin/env python3
"""Animated SWF: 60fps, a 100px square moving across a 400x300 stage, looping, 240 frames."""
import struct, sys
class Bits:
    def __init__(s): s.b=[]
    def u(s,v,n): s.b+= [(v>>(n-1-i))&1 for i in range(n)]
    def sg(s,v,n): s.u(v & ((1<<n)-1), n)
    def bytes(s):
        b=s.b+[0]*(-len(s.b)%8); return bytes(int(''.join(map(str,b[i:i+8])),2) for i in range(0,len(b),8))
def rect(x0,x1,y0,y1,n):
    b=Bits(); b.u(n,5)
    for v in (x0,x1,y0,y1): b.sg(v,n)
    return b.bytes()
def tag(code,body):
    if len(body)<63: return struct.pack('<H',code<<6|len(body))+body
    return struct.pack('<HI',code<<6|63,len(body))+body
# shape: 100px square (2000 twips)
sh=struct.pack('<H',1)+rect(0,2000,0,2000,13)+b'\x01\x00\x20\x80\x40'+b'\x00'
b=Bits(); b.u(1,4); b.u(0,4)       # fill bits=1, line bits=0
b.u(0,1); b.u(0b00100,5); b.u(1,1) # style change: fillstyle1 = 1
for dx,dy in ((2000,0),(0,2000),(-2000,0),(0,-2000)):
    b.u(1,1); b.u(1,1); b.u(11,4); b.u(1,1); b.sg(dx,13); b.sg(dy,13)
b.u(0,6)
sh=struct.pack('<H',1)+rect(0,2000,0,2000,13)+b'\x01\x00\x20\x80\xff'+b'\x00'+b.bytes()
# fillstyle: count=1, type 0 (solid), RGB 0x20,0x80,0xff ; linestyle count 0
body=b''
body+=tag(9,b'\xff\xff\xff')
body+=tag(2,sh)
N=240
for i in range(N):
    x=int((i/N)*300*20*2) % (600*20)
    x= x if x<300*20 else 600*20-x
    m=Bits(); m.u(0,1); m.u(0,1); m.u(15,5); m.sg(x,15); m.sg(100*20,15)
    if i==0: p=struct.pack('<BH',0x06,1)[:1]+struct.pack('<H',1)+struct.pack('<H',1)  # flags, depth, char
    else: p=struct.pack('<BH',0x05,1)
    body+=tag(26,p+m.bytes())
    body+=tag(1,b'')
body+=tag(0,b'')
hdr=rect(0,8000,0,6000,14)+struct.pack('<HH',0x3c00,N)
data=hdr+body
open(sys.argv[1],'wb').write(b'FWS'+bytes([9])+struct.pack('<I',8+len(data))+data)
