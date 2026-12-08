#!/usr/bin/env python3
"""AB3D EHB patch builder/applier (development version).
usage: abpatch.py <unpacked ABD exe> <out exe>"""
import sys, os, struct, subprocess, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
EXTRA = [a for a in os.environ.get('ABDEFS','').split() if a]
VASM = os.environ.get('VASM', 'vasmm68k_mot')   # vasm 68k, Motorola syntax

def parse(d):
    p = 0; u = lambda: struct.unpack('>I', d[p:p+4])[0]
    assert u() == 0x3f3; p += 4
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
        else: raise Exception(hex(t))
    return sizes, hunks

def write(sizes, hunks):
    o = [struct.pack('>IIIII', 0x3f3, 0, len(hunks), 0, len(hunks) - 1)]
    o += [struct.pack('>I', s) for s in sizes]
    for h in hunks:
        if h['data'] is None: o.append(struct.pack('>II', h['raw'], h['bss']))
        else:
            assert len(h['data']) % 4 == 0
            o.append(struct.pack('>II', h['raw'], len(h['data']) // 4)); o.append(bytes(h['data']))
        if h['relocs']:
            o.append(struct.pack('>I', 0x3ec))
            for t, offs in sorted(h['relocs'].items()):
                offs = sorted(set(offs)); o.append(struct.pack('>II', len(offs), t)); o.append(struct.pack('>%dI' % len(offs), *offs))
            o.append(struct.pack('>I', 0))
        o.append(struct.pack('>I', 0x3f2))
    return b''.join(o)

def assemble(org, h0len, h1):
    with tempfile.TemporaryDirectory() as td:
        out = os.path.join(td, 'o.bin')
        r = subprocess.run([VASM, '-quiet', '-Fbin', '-m68020', '-no-opt', '-DORG=%d' % org, '-DH0LEN=%d' % h0len,
                            '-DH1=%d' % h1] + EXTRA + ['-o', out, 'ehb.s'], cwd=HERE, capture_output=True, text=True)
        if r.returncode: sys.exit(r.stdout + r.stderr)
        return open(out, 'rb').read()

def build(h0len):
    A0, B0 = 0x00200000 + h0len, 0x00800000
    a = assemble(A0, h0len, B0); b = assemble(A0 + 0x10000, h0len, B0); c = assemble(A0, h0len, B0 + 0x10000)
    assert len(a) == len(b) == len(c)
    r0, r1 = [], []
    i = 0
    while i < len(a):
        if a[i] != b[i] or a[i] != c[i]:
            j = i - (i % 2)  # longword start: find offset where 32-bit differs by 0x10000
            for k in (j - 2, j, j - 1, i - 1, i - 2, i - 3, i):
                if k < 0 or k + 4 > len(a): continue
                va, vb, vc = (struct.unpack('>I', x[k:k+4])[0] for x in (a, b, c))
                if vb - va == 0x10000 and vc == va: r0.append(k); i = k + 4; break
                if vc - va == 0x10000 and vb == va: r1.append(k); i = k + 4; break
            else: raise Exception('odd diff at %x' % i)
            continue
        i += 1
    # convert to hunk-relative: value - base
    code = bytearray(a)
    for k in r0: v = struct.unpack('>I', code[k:k+4])[0]; code[k:k+4] = struct.pack('>I', v - (A0 - h0len))
    for k in r1: v = struct.unpack('>I', code[k:k+4])[0]; code[k:k+4] = struct.pack('>I', v - B0)
    while len(code) % 4: code.append(0)
    return code, r0, r1

ENTRY = {'init': 0, 'show': 6, 'game': 12, 'menu': 18, 'title': 24, 'entry': 30, 'kbd': 36, 'menuin': 42, 'serwait': 48}
JSR = lambda: b'\x4e\xb9\0\0\0\0'
SITES = [  # (offset, expected original bytes, entry, extra bytes after jsr)
    (0x4463e, '223c00000002', 'init', ''),
    (0x44658, '223c00000002', None, '72004e714e71'),
    (0x32d2, '23c000dff084', 'show', ''),
    (0x3e42, '23c000dff084', 'show', ''),
    (0x8e5e, '23c000dff084', 'show', ''),
    (0x31a0, '23fc00008dac00dff080', 'game', '4e714e71'),
    (0x2814, '23fc0000998400dff080', 'menu', '4e714e71'),
    (0x449e2, '23fc00004fd400dff080', 'title', '4e714e71'),
    (0x44be2, '23fc00004fd400dff080', 'title', '4e714e71'),
    (0x0, '33d800002a14', 'entry', ''),
    (0x3ff22, '41f900006434', 'kbd', ''),
    (0x4578c, '0839000100dff00c', 'menuin', '4e71'),
    (0x8c6, '082e00060018', 'serwait', '', 3),     # hunk 3: 2-player link, wait for a serial byte
]

def patch(src, dst):
    sizes, hunks = parse(open(src, 'rb').read())
    h0 = hunks[0]; h0len = len(h0['data'])
    assert h0len == 594644, 'unexpected executable (hunk 0 size %d)' % h0len
    code, r0, r1 = build(h0len)
    rel0 = h0['relocs'].setdefault(0, []); rel1 = h0['relocs'].setdefault(1, [])
    relset = set(o for offs in h0['relocs'].values() for o in offs)
    for site in SITES:
        off, orig, ent, extra = site[:4]; hk = hunks[site[4] if len(site) > 4 else 0]
        ob = bytes.fromhex(orig)
        assert bytes(hk['data'][off:off+len(ob)]) == ob, 'site %x mismatch' % off
        # drop relocations inside the replaced bytes
        for t in hk['relocs']:
            hk['relocs'][t] = [o for o in hk['relocs'][t] if not (off <= o < off + len(ob))]
        if ent is None: new = bytes.fromhex(extra)
        else:
            new = b'\x4e\xb9' + struct.pack('>I', h0len + ENTRY[ent]) + bytes.fromhex(extra)
            hk['relocs'].setdefault(0, []).append(off + 2)
        assert len(new) == len(ob)
        hk['data'][off:off+len(ob)] = new
    h0['relocs'][0] += [h0len + k for k in r0]
    h0['relocs'][1] += [h0len + k for k in r1]
    h0['data'] += code
    # briefing/text screen list (H1:$9984): FMODE off, ECS hires data fetch
    h1 = hunks[1]['data']
    for off, old, new in ((0x99ce, 0x000f, 0x0000), (0x99da, 0x0038, 0x003c), (0x99de, 0x00c8, 0x00d4)):
        assert struct.unpack('>H', h1[off:off+2])[0] == old, 'H1 %x' % off
        h1[off:off+2] = struct.pack('>H', new)
    sizes[0] = (sizes[0] & 0xc0000000) | (len(h0['data']) // 4)
    open(dst, 'wb').write(write(sizes, hunks))
    print('patched: code %d bytes, %d+%d relocs' % (len(code), len(r0), len(r1)))

if __name__ == '__main__':
    patch(sys.argv[1], sys.argv[2])
