import zlib,struct,sys
# 4,612 dots, one per installed file: 106 columns, 16 px pitch
C,N,P=106,4612,16; rows=-(-N//C); W,H=C*P,rows*P
px=bytearray(W*H*4)
for n in range(N):
    cx,cy=(n%C)*P,(n//C)*P
    for y in range(3,13):
        for x in range(3,13):
            i=((cy+y)*W+cx+x)*4; px[i:i+4]=bytes((188,150,148,255))
raw=b''.join(b'\0'+bytes(px[y*W*4:(y+1)*W*4]) for y in range(H))
c=lambda t,d: struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
open(sys.argv[1],'wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',W,H,8,6,0,0,0))+c(b'IDAT',zlib.compress(raw,9))+c(b'IEND',b''))
print(W,H)
