import struct, numpy as np
def parse_pal(c, start, n=600):
    """execute copper moves from start; return 256 x RGB24 palette (hi/lo nibble AGA)"""
    hi=[0]*256; lo=[0]*256; bank=0; loct=0; p=start
    for i in range(n):
        a,b=struct.unpack('>HH',c[p:p+4]); p+=4
        if a==0xffff: break
        if a&1: continue
        if a==0x106: bank=b>>13; loct=(b>>9)&1
        elif 0x180<=a<0x1c0:
            r=bank*32+(a-0x180)//2
            if loct: lo[r]=b
            else: hi[r]=b; lo[r]=b
    pal=np.zeros((256,3),int)
    for r in range(256):
        for k,sh in enumerate((8,4,0)):
            pal[r,k]=(((hi[r]>>sh)&15)<<4)|((lo[r]>>sh)&15)
    return pal
