"""Build the EHB lookup tables (source/tab/*.bin) for the AB3D EHB patch.

usage: mktables.py <unpacked ABD.PK> <frames dir> <reference screenshot.png> [out dir]

<frames dir> holds chunky buffer dumps (*.bin, $8210 bytes each) captured from
the running game in an emulator; the screenshot is an AGA in-game frame (for
the frame/panel colours). Everything produced is *derived* (computed colour
mappings); no game data is copied into the tables."""
import sys, os, glob, struct, numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..'))
import ehbpal, livepal
from abpatch_dev import parse
EXE, FRAMES, REF = sys.argv[1:4]
OUT = sys.argv[4] if len(sys.argv) > 4 else os.path.join(HERE, '..', 'tab')
os.makedirs(OUT, exist_ok=True)
_, h = parse(open(EXE, 'rb').read()); h1 = h[1]['data']
gpal = livepal.parse_pal(h1, 0x8dc8, 80)[:16].astype(float)      # sprite (frame) colours 0..15
ppal = livepal.parse_pal(h1, 0x8f8e, 700).astype(float)          # panel colours 0..255

# weights: 3D view histogram + frame + panel pixel usage
hist = ehbpal.chunky_hist(sorted(glob.glob(os.path.join(FRAMES, '*.bin'))))
pts12 = np.array([ehbpal.c12(v) for v in range(4096)])
use = hist > 0
from PIL import Image
ref = np.asarray(Image.open(REF).convert('RGB')).astype(float)
fr = np.round(ref.reshape(-1, 3) / 17) * 17
fu, fc = np.unique(fr, axis=0, return_counts=True)
P = np.concatenate([pts12[use], fu]); W = np.concatenate([hist[use] / hist.sum(), fc / fc.sum() * 0.6])
fixed = [np.array(x) * 17.0 for x in [(0, 0, 0), (15, 0, 0), (15, 15, 0), (4, 15, 0), (15, 8, 0), (10, 15, 0)]]
base = ehbpal.kmeans_ehb(P, W, fixed=fixed)
assert (base[0] == 0).all()
pal = ehbpal.ehb_rgb(base)
pair = ehbpal.pair_table(pal)
near = np.array([((pal - pts12[v]) ** 2).sum(1).argmin() for v in range(4096)])
def nearest(c): return int(((pal - c) ** 2).sum(1).argmin())
sprmap = [0] + [nearest(gpal[i]) for i in range(1, 16)]
panmap = [0] + [nearest(ppal[i]) for i in range(1, 256)]
b12 = (base / 17).astype(int)
open(OUT + '/pal.bin', 'wb').write(b''.join(struct.pack('>H', (r << 8) | (g << 4) | b) for r, g, b in b12))
open(OUT + '/pair.bin', 'wb').write(b''.join(struct.pack('>BB', a, b) for a, b in pair))
open(OUT + '/near.bin', 'wb').write(bytes(int(x) for x in near))
open(OUT + '/sprmap.bin', 'wb').write(bytes(sprmap))
open(OUT + '/panmap.bin', 'wb').write(bytes(panmap))
np.save(OUT + '/palrgb.npy', pal)
print('ok', b12.tolist()[:8])
