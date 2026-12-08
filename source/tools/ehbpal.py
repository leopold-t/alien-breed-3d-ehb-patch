"""EHB palette for AB3D: 32 base colours (12 bit) + half-brite, and a 4096-entry
table: 12-bit colour -> pair of EHB pens (shown as a 2x2 checkerboard)."""
import numpy as np, struct, glob
def c12(v): return np.array([(v>>8&15)*17,(v>>4&15)*17,(v&15)*17],float)
def chunky_hist(files):
    h=np.zeros(4096)
    for f in files:
        b=open(f,'rb').read()
        for r in range(80):
            for c in range(96):
                o=r*0x1a0+8+(c//32)*132+(c%32)*4+2
                h[struct.unpack('>H',b[o:o+2])[0]&0xfff]+=1
    return h
def ehb_rgb(base):  # base: 32x3 floats (12-bit quantised)
    return np.concatenate([base, np.floor(base/17/2)*17])   # EHB halves the 4-bit values
def quant12(x): return np.clip(np.round(x/17),0,15)*17
def kmeans_ehb(pts,w,n=32,iters=25,seed=1,fixed=()):
    rng=np.random.default_rng(seed)
    p=w/w.sum()
    base=list(fixed)
    while len(base)<n: base.append(pts[rng.choice(len(pts),p=p)])
    base=np.array(base,float)
    for it in range(iters):
        pal=ehb_rgb(quant12(base))
        d=((pts[:,None,:]-pal[None,:,:])**2).sum(2)
        idx=d.argmin(1)
        nb=base.copy()
        for j in range(len(fixed),n):
            sel=(idx==j); sel2=(idx==j+32)
            ww=np.concatenate([w[sel],w[sel2]])
            pp=np.concatenate([pts[sel],pts[sel2]*2])
            if ww.sum()>0: nb[j]=(pp*ww[:,None]).sum(0)/ww.sum()
            else: nb[j]=pts[rng.choice(len(pts),p=p)]
        base=np.clip(nb,0,255)
    return quant12(base)
def pair_table(pal, noise=0.25):
    """for every 12-bit colour: (a,b) minimising |c-(pa+pb)/2|^2 + noise*|pa-pb|^2"""
    cols=np.array([c12(v) for v in range(4096)])
    n=len(pal)
    mids=(pal[:,None,:]+pal[None,:,:])/2
    spread=((pal[:,None,:]-pal[None,:,:])**2).sum(2)
    best=np.zeros((4096,2),int)
    M=mids.reshape(-1,3); SP=spread.reshape(-1)
    for i in range(0,4096,256):
        d=((cols[i:i+256,None,:]-M[None,:,:])**2).sum(2)+noise*SP[None,:]
        k=d.argmin(1); best[i:i+256,0]=k//n; best[i:i+256,1]=k%n
    return best
