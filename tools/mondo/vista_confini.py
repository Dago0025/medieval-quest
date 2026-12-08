"""Ritagli di controllo dei confini sulla plancia: vista_confini.py <regioni.webp> <plancia.webp> <uscita_prefisso> [nome:x0,y0,x1,y1 ...]"""
import sys
import numpy as np
from PIL import Image
Image.MAX_IMAGE_PIXELS = None

def idx(path):
    a = np.asarray(Image.open(path).convert('RGB'))
    return a[..., 0].astype(np.int32) + 256 * a[..., 1].astype(np.int32)

lab = idx(sys.argv[1])
pl = Image.open(sys.argv[2]).convert('RGB')
if pl.size != (lab.shape[1], lab.shape[0]):
    pl = pl.resize((lab.shape[1], lab.shape[0]))
P = np.asarray(pl)
for spec in sys.argv[4:]:
    name, box = spec.split(':')
    x0, y0, x1, y1 = map(int, box.split(','))
    i = lab[y0:y1, x0:x1]
    p = P[y0:y1, x0:x1].copy()
    e = np.zeros(i.shape, bool)
    e[:, 1:] |= i[:, 1:] != i[:, :-1]
    e[1:, :] |= i[1:, :] != i[:-1, :]
    land = (i > 0) & (i < 1024)
    p[e & land] = [200, 20, 20]
    im = Image.fromarray(p)
    s = max(1, max(im.size) // 1600)
    if s > 1:
        im = im.resize((im.size[0] // s, im.size[1] // s), Image.LANCZOS)
    im.save('%s_%s.jpg' % (sys.argv[3], name), quality=85)
