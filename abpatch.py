#!/usr/bin/env python3
# Alien Breed 3D (AGA) - EHB patch for OCS/ECS Amigas with a 68020+
# Copyright (c) 2026 Leopold "Leon" Tupalski (TULAB) - MIT licence (see LICENSE)
#
# usage:  python3 abpatch.py [--skip-code] <game directory> <output directory>
#         (on Windows: py abpatch.py ...)
#
#   --skip-code       skip the manual code check (as the WHDLoad version does);
#                     for owners of the original game without the manual at hand
#
#   <game directory>  the game's data directory (the one containing ABD.PK,
#                     includes/, levels/, sounds/ ...), e.g. the "data" folder
#                     of the WHDLoad install. RNC (ProPack) packed files are
#                     unpacked automatically.
#   <output directory> created; receives a complete, unpacked copy of the game
#                     plus the patched executable "AB3D_EHB" and the start
#                     script "Start_EHB".
#
# The patch contains only its own code and colour tables; no game code or
# data is included. Without --skip-code the manual code check is unchanged.
import sys, os, struct, hashlib, base64, zlib, json, shutil

VERSION = '1.0'
EXE_SHA1 = '86ab7185132d35840e10ee2665627ec05ef33fec'   # unpacked ABD.PK (floppy release)
DATA = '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\
i58plaXyS4plGX+LZXyVTOcV87zA30r/7aHo/8+4mrffY1kpbiQ4x54U4lOyOJNCzIqb+klL8mN+/rL8ME6kLD8WPxIw+SUl/yfG\
nSR5uaT282LZ2f6uleSX2u+r5fdaKb88J/P7V5X/+nAb/4MyKPlPmKzydsCqskx+Jds2kx/GPZT8J4PUb1yUX+ZLLskPYxwufrhM\
fsyPR0vy869+uJz8Lv7hvP+iXHaWn1Yoy/G3Sn534gfyNotLjEpJfmlZXlZn2Zf8U5n8FlXyK8v/HA+S5HybaZyIf/V55uUHvqVb\
+RXlcvFdVsivKKuc/Mv+R/QjVfkPK/2PRRtShY374v+7kd+5bFHmb1lWOd9d0f+c+p61nPzSMp/JKi+/zJeSVMhPq5JfXi4X+R+K\
8st8biX53djWKv2umY/rUCm/av9Z3rYm5fyfftF/WpZfzuf6WH6p/ynzaV7jN6Hs4osnmf8p56c85OR39XPm5de/kVXOf1TwP/kV\
9qvMb5grO9ufCzaxq/26UGaXOVmyX+d91Xm/X9F/4pR90ZeyvG/knvyivB8l89/l/XA375+TS1UZ2H+rbC1Ktf3v1n6I71+uM5Nf\
qcwu+wIK8iv6+gvzv8L+v7ixnzpC3g91xhXs/fN8GZP12f5UYUMq2Fcq/Y+HSv9hlf+x0n95ld/1+Zysrs8fivLL15mXX6HsKr9+\
Xn75+V9t/5tV+E8uPrt5yY53kV/Btne42P9uZFWyReX8D1Xys6vkf8NLJW8LO+TlZ/fLsso9n5Pf1e6Vk9XVFnvI8S+zTwV5+V19\
Affs/2cbvnFjCy36n8ryy9s4K/2fVf7DSv/j2eZIb2WV2R/z7dz4D4v2z5JtMv/8gbcr5HdjPyzYIa/y61faD4O7/j/0jZTsx5d3\
uLET5+3HRflV8rdsY83JrySrko01L7+yrGiVrIrPl+y3RZtt3kb7vyW/Kvsq/Ode0r875rvn8wrIZEbw76Hhb+zg75uEYRqPyc8h\
/wZ/I0dGjtWVA/hvGvjCG9wTLeqj7iieufeG12Fw8aFd7N3nd4R9HvUKfqA4ttt3ePY+sCYvQA9O/25mpRwGK49UxN++gA2mibUi\
Dt6jBzrBGuYR2MnAXvkgdvL/h/Tn77/+7Hj4P4/8q/H3X+Lff9WFv/9q8JDaf//VhKImlAlQ1oKyNqQ6DzfqDbhTbwoIx2wLH+zg\
XRFuNOrwq4kVdRpwo9MESEeAG50W/BJ5Hr/wlwB3RXxC7AK4W4eyrgB3u20o63ZZb/BOvYXPwDeWtDrYdruN7bbT3yLe7QisE6yP\
HXa308HvLs/eCGtoNLDORpOVNLGXjSa+SaPZZOUC+8ZONprsRVpMEi18i0aL3W2xu602+y2y7y6WtOv4u91kkmPINkO229hWm2E6\
TC6iCL8FHt9TqLPfDeyD0EApCwIKQRDYXUFgsm+zcnxT+GYl7CkB30VgvRJYT4Q21t9qYN9ajQ77xvJWk4dnWwIOUivFdAT2zZAd\
kf1mSBEHrSWyuyLDix1WwjCs5y0mz1aXIbsCK0Fku15v/xu5VEcudUS4LdZxdATGEOgoGykmYRzThsDkLzDZdpmcuy3GuRayroFs\
anZ4JjH2jvUuk1VXxFb24edijw39qyHydeTqn0ajOePTTwNIDQ/+wQugGQZrLWO2X+s1lHaAHcKiU8eUPVJv8ti/P+kD8+WSFwW4\
187VWm91kTaPIM02e/uHtcCbCgyyZF0T56+zM5T/gzMN7t10jm+0+dwzMFWE/DNixTMNsc63xNxDwnKef6ghVD/U6vD/8CHEN5tz\
kUn5tY4v3CyMRrvebbDXqi+7CGoLTQZqF4ZMYFPtDy82EVRPW+Vnf5AE51Yv4IaQQhsLrA7QIsLEtL7mv5ExAePlv5rdZoetKNkI\
wRgih9u4up0LujxbMHAha/z73//zfwFPwcHj'

# ---------------------------------------------------------------- RNC unpacker
def _lword(d, p):
    b = d[p:p+4] + b'\0' * 4
    return b[0] | b[1] << 8 | b[2] << 16 | b[3] << 24
class _Bits:
    def __init__(s, d, p): s.d = d; s.p = p; s.buf = _lword(d, p); s.cnt = 16
    def advance(s, n):
        s.buf >>= n; s.cnt -= n
        if s.cnt < 16:
            s.p += 2; s.buf |= _lword(s.d, s.p) << s.cnt; s.cnt += 16
    def read(s, mask, n):
        r = s.buf & mask; s.advance(n); return r
    def fix(s):
        s.cnt -= 16; s.buf &= (1 << s.cnt) - 1; s.buf |= _lword(s.d, s.p) << s.cnt; s.cnt += 16
def _mirror(x, n):
    r = 0
    for _ in range(n): r = (r << 1) | (x & 1); x >>= 1
    return r
def _table(bs):
    num = bs.read(0x1f, 5)
    if not num: return []
    lens = [bs.read(0x0f, 4) for _ in range(num)]
    t = []; code = 0
    for k in range(1, 17):
        for i in range(num):
            if lens[i] == k: t.append((_mirror(code, k), (1 << k) - 1, k, i)); code += 1
        code <<= 1
    return t
def _huf(bs, t):
    for code, mask, ln, val in t:
        if bs.buf & mask == code: break
    else: raise ValueError('bad RNC data')
    bs.advance(ln)
    if val >= 2:
        v = 1 << (val - 1); return v | bs.read(v - 1, val - 1)
    return val
def rnc_unpack(d):
    if d[3] != 1: raise ValueError('RNC method %d not supported' % d[3])
    usize = struct.unpack('>I', d[4:8])[0]
    out = bytearray(); bs = _Bits(d, 18); bs.advance(2)
    while len(out) < usize:
        raw = _table(bs); dist = _table(bs); ln = _table(bs)
        cnt = bs.read(0xffff, 16)
        while True:
            n = _huf(bs, raw)
            if n: out += d[bs.p:bs.p+n]; bs.p += n; bs.fix()
            cnt -= 1
            if cnt <= 0: break
            pos = _huf(bs, dist) + 1; n = _huf(bs, ln) + 2
            for _ in range(n): out.append(out[-pos])
    if len(out) != usize: raise ValueError('RNC size mismatch')
    return bytes(out)
def maybe_unpack(d):
    return rnc_unpack(d) if d[:3] == b'RNC' and len(d) > 18 else d

# ---------------------------------------------------------------- hunk files
def parse(d):
    p = 0; u = lambda: struct.unpack('>I', d[p:p+4])[0]
    if u() != 0x3f3: raise ValueError('not an Amiga executable')
    p += 4
    while u() != 0: n = u(); p += 4 + 4*n
    p += 4; nh = u(); p += 4; first = u(); p += 4; last = u(); p += 4
    sizes = []
    for i in range(last - first + 1): sizes.append(u()); p += 4
    hunks = []; cur = None
    while p < len(d):
        raw = u(); t = raw & 0x3fffffff; p += 4
        if t in (0x3e9, 0x3ea):
            n = u(); p += 4; cur = {'raw': raw, 'data': bytearray(d[p:p+4*n]), 'relocs': {}}; hunks.append(cur); p += 4*n
        elif t == 0x3eb:
            n = u(); p += 4; cur = {'raw': raw, 'data': None, 'bss': n, 'relocs': {}}; hunks.append(cur)
        elif t == 0x3ec:
            while True:
                n = u(); p += 4
                if n == 0: break
                h = u(); p += 4
                cur['relocs'].setdefault(h, []).extend(struct.unpack('>%dI' % n, d[p:p+4*n])); p += 4*n
        elif t == 0x3f2: pass
        elif t == 0x3f0:
            while True:
                n = u(); p += 4
                if n == 0: break
                p += 4*n + 4
        else: raise ValueError('unknown hunk %x' % t)
    return sizes, hunks
def write(sizes, hunks):
    o = [struct.pack('>IIIII', 0x3f3, 0, len(hunks), 0, len(hunks) - 1)]
    o += [struct.pack('>I', s) for s in sizes]
    for h in hunks:
        if h['data'] is None: o.append(struct.pack('>II', h['raw'], h['bss']))
        else: o.append(struct.pack('>II', h['raw'], len(h['data']) // 4)); o.append(bytes(h['data']))
        if h['relocs']:
            o.append(struct.pack('>I', 0x3ec))
            for t, offs in sorted(h['relocs'].items()):
                offs = sorted(set(offs))
                if offs: o.append(struct.pack('>II', len(offs), t)); o.append(struct.pack('>%dI' % len(offs), *offs))
            o.append(struct.pack('>I', 0))
        o.append(struct.pack('>I', 0x3f2))
    return b''.join(o)

# ---------------------------------------------------------------- the patch
# skip the manual code check: instead of asking, take the expected answer
# (move.w (a1),d0 for jsr (a2)) and accept it (nop the bne)
NOCODE = [(0x492ac, '4e92', '3011'), (0x492bc, '665a', '4e71')]

def apply_patch(exe, P, skip_code=False):
    sizes, hunks = parse(exe)
    h0 = hunks[0]; h0len = len(h0['data'])
    code = bytearray(base64.b64decode(P['code']))
    for off, orig, ent, extra, hn in P['sites']:
        hk = hunks[hn]
        ob = bytes.fromhex(orig)
        if bytes(hk['data'][off:off+len(ob)]) != ob: raise ValueError('unexpected code at %x/%d' % (off, hn))
        for t in hk['relocs']:
            hk['relocs'][t] = [o for o in hk['relocs'][t] if not (off <= o < off + len(ob))]
        if ent is None: new = bytes.fromhex(extra)
        else:
            new = b'\x4e\xb9' + struct.pack('>I', h0len + ent) + bytes.fromhex(extra)
            hk['relocs'].setdefault(0, []).append(off + 2)
        hk['data'][off:off+len(ob)] = new
    if skip_code:
        for off, old, new in NOCODE:
            if bytes(h0['data'][off:off+2]) != bytes.fromhex(old): raise ValueError('unexpected code at %x' % off)
            h0['data'][off:off+2] = bytes.fromhex(new)
    h0['relocs'].setdefault(0, []).extend(h0len + k for k in P['r0'])
    h0['relocs'].setdefault(1, []).extend(h0len + k for k in P['r1'])
    h0['data'] += code
    sizes[0] = (sizes[0] & 0xc0000000) | (len(h0['data']) // 4)
    h1 = hunks[1]['data']
    for off, old, new in P['h1']:
        if struct.unpack('>H', h1[off:off+2])[0] != old: raise ValueError('unexpected data in hunk 1 at %x' % off)
        h1[off:off+2] = struct.pack('>H', new)
    return write(sizes, hunks)

START = """; Alien Breed 3D - EHB (OCS/ECS) patch %s
; double-click the icon (runs via IconX), or in a Shell: CD to this drawer, Execute Start_EHB
FailAt 21
Assign AB3D1: ""
Assign AB3D2: ""
Assign ab3: ""
Stack 16384
; title/menu music: Team 17's HackAB3D (if present) stays resident and plays
; it whenever the game loads the title screen; start it only once per boot
If EXISTS HackAB3D
  If NOT EXISTS ENV:AB3D_EHB_music
    HackAB3D
    SetEnv AB3D_EHB_music 1
  EndIf
EndIf
AB3D_EHB
"""

def make_icon(tool='C:IconX'):
    """Workbench project icon (2 planes, 48x22) that starts the script with IconX"""
    W, H = 48, 22
    rows = [[0] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            if x in (0, W - 1) or y in (0, H - 1): rows[y][x] = 2          # black frame
            elif 2 <= x < W - 2 and 2 <= y < H - 2: rows[y][x] = 3         # blue body
            else: rows[y][x] = 1                                           # white margin
    glyphs = {'E': ['111', '100', '110', '100', '111'], 'H': ['101', '101', '111', '101', '101'],
              'B': ['110', '101', '110', '101', '110']}
    for i, ch in enumerate('EHB'):
        for gy, line in enumerate(glyphs[ch]):
            for gx, c in enumerate(line):
                if c == '1':
                    for dy in range(2):
                        for dx in range(2):
                            rows[6 + gy * 2 + dy][9 + i * 11 + gx * 2 + dx] = 1
    wpr = (W + 15) // 16
    planes = b''
    for p in range(2):
        for y in range(H):
            for w in range(wpr):
                v = 0
                for b in range(16):
                    x = w * 16 + b
                    v = (v << 1) | ((rows[y][x] >> p) & 1 if x < W else 0)
                planes += struct.pack('>H', v)
    gadget = struct.pack('>IhhhhHHHIIIIIHI', 0, 0, 0, W, H + 1, 4, 3, 1, 1, 0, 0, 0, 0, 0, 0)
    do = struct.pack('>HH', 0xE310, 1) + gadget + struct.pack('>BBIIiiIII', 4, 0, 1, 1, -0x80000000, -0x80000000, 0, 0, 16384)
    image = struct.pack('>hhhhhIBBI', 0, 0, W, H, 2, 1, 3, 0, 0)
    s = lambda t: struct.pack('>I', len(t) + 1) + t.encode() + b'\0'
    tts = ['WINDOW=NIL:']
    tooltypes = struct.pack('>I', (len(tts) + 1) * 4) + b''.join(s(t) for t in tts)
    return do + image + planes + s(tool) + tooltypes

def find_exe(src):
    names = {n.lower(): n for n in os.listdir(src)}
    for cand in ('abd.pk', 'abd8ch', 'ab3d'):
        if cand in names:
            d = maybe_unpack(open(os.path.join(src, names[cand]), 'rb').read())
            if hashlib.sha1(d).hexdigest() == EXE_SHA1: return names[cand], d
    return None, None

def main(argv):
    args = [a for a in argv[1:] if not a.startswith('--')]
    skip_code = '--skip-code' in argv
    if len(args) != 2:
        print('usage: python3 abpatch.py [--skip-code] <game data directory> <output directory>'); return 1
    src, dst = args
    if not os.path.isdir(src): print('not a directory:', src); return 1
    if os.path.isdir(os.path.join(src, 'data')) and not os.path.isdir(os.path.join(src, 'levels')):
        src = os.path.join(src, 'data')
    name, exe = find_exe(src)
    if exe is None:
        print('Could not find a supported Alien Breed 3D executable (ABD.PK) in', src)
        print('If ABD.PK is packed with something other than RNC ProPack, unpack it first (e.g. xfdDecrunch).')
        return 1
    P = json.loads(zlib.decompress(base64.b64decode(DATA)))
    if os.path.exists(dst) and os.listdir(dst): print('output directory is not empty:', dst); return 1
    os.makedirs(dst, exist_ok=True)
    nfiles = nrnc = 0
    for root, dirs, files in os.walk(src):
        rel = os.path.relpath(root, src)
        od = os.path.join(dst, rel) if rel != '.' else dst
        os.makedirs(od, exist_ok=True)
        for f in files:
            if f.lower().endswith('.info') and rel == '.': continue
            d = open(os.path.join(root, f), 'rb').read()
            if d[:3] == b'RNC':
                d = rnc_unpack(d); nrnc += 1
            open(os.path.join(od, f), 'wb').write(d); nfiles += 1
    out = apply_patch(exe, P, skip_code)
    open(os.path.join(dst, 'AB3D_EHB'), 'wb').write(out)
    open(os.path.join(dst, 'Start_EHB'), 'w', newline='\n').write(START % VERSION)
    open(os.path.join(dst, 'Start_EHB.info'), 'wb').write(make_icon())
    print('AB3D EHB patch %s' % VERSION)
    print('  %d files copied (%d RNC-unpacked), executable: %s' % (nfiles, nrnc, name))
    print('  written: AB3D_EHB, Start_EHB, Start_EHB.info in %s' % dst)
    if skip_code: print('  manual code check: skipped')
    return 0

if __name__ == '__main__':
    sys.exit(main(sys.argv))
