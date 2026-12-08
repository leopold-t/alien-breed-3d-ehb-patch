#!/usr/bin/env python3
"""Developer build: assemble the patch and produce the user patcher kit/abpatch.py"""
import sys, os, json, zlib, base64
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import abpatch_dev as dev
VERSION = sys.argv[1] if len(sys.argv) > 1 else 'dev'
h0len = 594644
code, r0, r1 = dev.build(h0len)
P = {'code': base64.b64encode(bytes(code)).decode(), 'r0': r0, 'r1': r1,
     'sites': [(t[0], t[1], (dev.ENTRY[t[2]] if t[2] else None), t[3], t[4] if len(t) > 4 else 0) for t in dev.SITES],
     'h1': [(0x99ce, 0x000f, 0x0000), (0x99da, 0x0038, 0x003c), (0x99de, 0x00c8, 0x00d4)]}
blob = base64.b64encode(zlib.compress(json.dumps(P).encode(), 9)).decode()
t = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'abpatch_tmpl.py')).read()
lines = '\\\n'.join(blob[i:i+100] for i in range(0, len(blob), 100))
t = t.replace("'@DATA@'", "'" + lines + "'").replace('@VERSION@', VERSION)
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'abpatch.py'), 'w').write(t)
print('abpatch.py written, code %d bytes, %d relocs' % (len(code), len(r0) + len(r1)))
