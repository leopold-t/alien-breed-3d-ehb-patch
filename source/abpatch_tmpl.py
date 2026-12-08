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

VERSION = '@VERSION@'
EXE_SHA1 = '86ab7185132d35840e10ee2665627ec05ef33fec'   # unpacked ABD.PK (floppy release)
DATA = '@DATA@'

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
