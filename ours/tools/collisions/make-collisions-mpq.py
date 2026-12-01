#!/usr/bin/env python3
# Writes ours/tests/collisions.w3x: a minimal MPQ v0 archive whose entries are written to the
# same output path. verify.sh checks that none is overwritten: the first is reported 'written',
# later ones 'renamed' to 'name (2).ext', ... with their own content.
# usage: python3 -I make-collisions-mpq.py <out.w3x>
import struct, sys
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
# Entries whose output paths coincide: the same plain name in two folders (without --fullpath),
# plain names that differ only in case (with --lowercase), and names that are equal once sanitised
# (with --fullpath: a leading "\\" or ".." is dropped). Each has its own content.
names=["a\\same.txt","b\\same.txt","upper\\Case.txt","lower\\case.txt",
       "c\\same (2).txt","dup.txt","\\dup.txt","..\\dup.txt","tab\tname.txt"]
files=[(n,("content of "+n+"\n").encode('latin1')) for n in names]
files.append(("(listfile)","\r\n".join(names).encode('latin1')))
HN=16; data=b''; blocks=[]; off=32
for n,c in files:
    blocks.append((off+len(data),len(c),len(c),0x81000000)); data+=c
ht=[0xFFFFFFFF]*(HN*4)
for bi,(n,c) in enumerate(files):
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
