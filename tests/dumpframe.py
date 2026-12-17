import sys,struct,zlib
d=open(sys.argv[1],'rb').read()
magic,w,h,stride,seq=struct.unpack_from('<5I',d,0)
print('magic',hex(magic),w,h,'seq',seq)
off=64+256*20+((seq)&1)*2048*1536*4
rows=[]
for y in range(h):  # GL origin bottom-left
    r=off+(h-1-y)*stride
    row=bytearray()
    px=d[r:r+w*4]
    for i in range(0,len(px),4): row+=bytes((px[i+2],px[i+1],px[i]))
    rows.append(b'\0'+bytes(row))
raw=b''.join(rows)
def ch(t,b):
    c=struct.pack('>I',len(b))+t+b
    return c+struct.pack('>I',zlib.crc32(t+b))
open(sys.argv[2],'wb').write(b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+ch(b'IDAT',zlib.compress(raw))+ch(b'IEND',b''))
