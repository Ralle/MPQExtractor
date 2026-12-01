#!/usr/bin/env python3
# Writes ours/tests/collisions.w3x: a minimal MPQ v0 archive whose entries are written to the
# same output path, or share one block. verify.sh checks that none is overwritten: a plain name
# (else the first) is reported 'written', the others 'renamed' to 'name (2).ext', ... with their
# own content; and that a block reached by several names is written once, under the plain name,
# the others reported 'duplicate' with that file's path.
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
# (with --fullpath: a leading "\\" or ".." is dropped). Each has its own content. A decoy
# "\\war3map.w3i" comes before the real "war3map.w3i" in the hash table: the plain name must get
# the plain path whatever the order.
names=["a\\same.txt","b\\same.txt","upper\\Case.txt","lower\\case.txt",
       "c\\same (2).txt","dup.txt","\\dup.txt","..\\dup.txt","tab\tname.txt",
       "\\war3map.w3i","war3map.w3i"]
files=[(n,("content of "+n+"\n").encode('latin1')) for n in names]
# Hash-table entries that share one block. "\\dup\\x.txt", "dup\\\\x.txt" and "dup\\x.txt" point at
# the block holding "content of dup\\x.txt"; the plain name comes last in the hash table and the
# (listfile) names "\\dup\\x.txt" first, so Storm calls the block by that name. And 21 entries for
# "alias\\big.blp" point at one block, as map protectors do.
aliases=["\\dup\\x.txt","dup\\\\x.txt","dup\\x.txt"]
BIG="alias\\big.blp"; BIG_COPIES=21
files.append(("dup\\x.txt",b"content of dup\\x.txt\n"))
files.append((BIG,("content of "+BIG+"\n").encode('latin1')))
listed=names+aliases+[BIG]
files.append(("(listfile)","\r\n".join(listed).encode('latin1')))
data=b''; blocks=[]; off=32
for n,c in files:
    blocks.append((off+len(data),len(c),len(c),0x81000000)); data+=c
block_of={n:i for i,(n,c) in enumerate(files)}
entries=[(n,block_of[n]) for n in names]+[(a,block_of["dup\\x.txt"]) for a in aliases] \
    +[(BIG,block_of[BIG])]*BIG_COPIES+[("(listfile)",block_of["(listfile)"])]
# The hash table holds the entries in exactly this order (the order Storm's search returns them),
# in slots 0, 1, ..., and every other slot is a deleted entry: a lookup walks on past deleted
# entries and wraps around a table with no free slot, so each entry is found wherever it sits.
HN=64
ht=[0xFFFFFFFF,0xFFFFFFFF,0xFFFFFFFF,0xFFFFFFFE]*HN
for i,(n,bi) in enumerate(entries):
    ht[i*4:i*4+4]=[H(n,1),H(n,2),0,bi]
bt=[v for b in blocks for v in b]
hpos=32+len(data); bpos=hpos+HN*16
hbytes=struct.pack('<%dI'%len(ht),*enc(ht,H('(hash table)',3)))
bbytes=struct.pack('<%dI'%len(bt),*enc(bt,H('(block table)',3)))
size=bpos+len(bbytes)
hdr=struct.pack('<4sIIHHIIII',b'MPQ\x1a',32,size,0,3,hpos,bpos,HN,len(blocks))
open(sys.argv[1],'wb').write(hdr+data+hbytes+bbytes)
