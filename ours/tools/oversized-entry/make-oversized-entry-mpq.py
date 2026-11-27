#!/usr/bin/env python3
# Writes ours/tests/oversized-entry.w3x: a minimal MPQ v0 archive with one entry that declares
# 24 MB of zeros but compresses (zlib, 4 KB sectors) to ~150 KB, plus a small ordinary entry.
# verify.sh checks that --max-size / --max-total refuse the big entry as an exact name.
# usage: python3 -I make-oversized-entry-mpq.py <out.w3x>
import struct, sys, zlib
T=[0]*0x500; s=0x00100001
for i in range(256):
    x=i
    for j in range(5):
        s=(s*125+3)%0x2AAAAB; a=(s&0xFFFF)<<16; s=(s*125+3)%0x2AAAAB; T[x]=a|(s&0xFFFF); x+=0x100
M=0xFFFFFFFF
def H(n,t):
    a,b=0x7FED7FED,0xEEEEEEEE
    for ch in n.upper().replace('/','\\').encode('latin1'):
        a=(T[t*0x100+ch]^((a+b)&M))&M; b=(ch+a+b+(b<<5)+3)&M
    return a
def enc(words,k):
    out=[];s=0xEEEEEEEE
    for w in words:
        s=(s+T[0x400+(k&0xFF)])&M; c=(w^((k+s)&M))&M; out.append(c)
        k=(((~k&M)<<21)+0x11111111|(k>>11))&M; s=(w+s+(s<<5)+3)&M
    return out
BIG=24*1024*1024; SECTOR=4096   # sector size shift 3, as in the header below
small=b"content of war3map.w3i\n"
sector=b"\x02"+zlib.compress(b"\0"*SECTOR,9)   # 0x02 = zlib
n=BIG//SECTOR; first=(n+1)*4                  # sector offset table, then the sectors
big=struct.pack('<%dI'%(n+1),*[first+i*len(sector) for i in range(n+1)])+sector*n
names=["war3map.w3i","big.bin"]
# (name, stored bytes, declared size, flags): EXISTS|SINGLE_UNIT, or EXISTS|COMPRESS for the big one
files=[("war3map.w3i",small,len(small),0x81000000),("big.bin",big,BIG,0x80000200),
       ("(listfile)","\r\n".join(names).encode('latin1'),None,0x81000000)]
HN=16; data=b''; blocks=[]; off=32
for n,c,size,flags in files:
    blocks.append((off+len(data),len(c),len(c) if size is None else size,flags)); data+=c
ht=[0xFFFFFFFF]*(HN*4)
for bi,(n,c,size,flags) in enumerate(files):
    i=H(n,0)%HN
    while ht[i*4+3]!=0xFFFFFFFF: i=(i+1)%HN
    ht[i*4:i*4+4]=[H(n,1),H(n,2),0,bi]
bt=[v for b in blocks for v in b]
hpos=32+len(data); bpos=hpos+HN*16
hbytes=struct.pack('<%dI'%len(ht),*enc(ht,H('(hash table)',3)))
bbytes=struct.pack('<%dI'%len(bt),*enc(bt,H('(block table)',3)))
size=bpos+len(bbytes)
hdr=struct.pack('<4sIIHHIIII',b'MPQ\x1a',32,size,0,3,hpos,bpos,HN,len(blocks))
open(sys.argv[1],'wb').write(hdr+data+hbytes+bbytes)
