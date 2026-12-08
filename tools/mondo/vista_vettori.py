"""Ritagli dei confini vettoriali (confini.bin) sulla plancia: vista_vettori.py <confini.bin> <plancia.webp> <prefisso> nome:x0,y0,x1,y1 ..."""
import struct, sys
import numpy as np
from PIL import Image, ImageDraw
Image.MAX_IMAGE_PIXELS = None
data = open(sys.argv[1], 'rb').read()
magic, ver, W, H, n = struct.unpack_from('<5I', data, 0)
off = 20
lines = []
for _ in range(n):
    ga, gb, kind, closed, cnt = struct.unpack_from('<HHBBI', data, off); off += 10
    pts = np.frombuffer(data, '<f4', cnt * 2, off).reshape(-1, 2); off += cnt * 8
    lines.append((kind, pts))
pl = Image.open(sys.argv[2]).convert('RGB')
if pl.size != (W, H):
    pl = pl.resize((W, H))
for spec in sys.argv[4:]:
    name, box = spec.split(':')
    x0, y0, x1, y1 = map(int, box.split(','))
    crop = pl.crop((x0, y0, x1, y1))
    s = 2 if (x1 - x0) <= 1000 else 1
    crop = crop.resize(((x1 - x0) * s, (y1 - y0) * s), Image.LANCZOS)
    d = ImageDraw.Draw(crop)
    for kind, pts in lines:
        if kind != 0:
            continue
        if pts[:, 0].max() < x0 or pts[:, 0].min() > x1 or pts[:, 1].max() < y0 or pts[:, 1].min() > y1:
            continue
        q = [((x - x0) * s, (y - y0) * s) for x, y in pts]
        d.line(q, fill=(170, 25, 20), width=2 * s if s > 1 else 2)
    if max(crop.size) > 1800:
        f = max(crop.size) / 1800
        crop = crop.resize((int(crop.size[0] / f), int(crop.size[1] / f)), Image.LANCZOS)
    crop.save('%s_%s.jpg' % (sys.argv[3], name), quality=85)
