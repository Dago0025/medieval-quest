"""Toglie le macchie nere di sfondo rimaste in un'immagine scontornata (09/12/2026: triangoli neri tra le vele della
caravella e sotto la coffa della cocca, decorazioni della mappa). Prende le zone scure spesse (contorni esclusi: si erode
di 3 px e si tengono i pezzi di almeno `minimo` px), le riporta alla loro forma e le rende trasparenti con un bordo morbido.
Le zone in cui le macchie scure fanno parte del disegno (ponte della nave, onde) si escludono con --salva x0,y0,x1,y1.
Uso: python3 tools/pulisci_macchie_nere.py <ingresso.webp> <uscita.webp> [--minimo 40] [--salva x0,y0,x1,y1 ...]"""
import argparse
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ap = argparse.ArgumentParser()
ap.add_argument("ingresso")
ap.add_argument("uscita")
ap.add_argument("--minimo", type=int, default=40)
ap.add_argument("--soglia", type=int, default=55, help="luminosita' massima del nero")
ap.add_argument("--salva", action="append", default=[], help="rettangolo x0,y0,x1,y1 da non toccare (centro della macchia)")
a = ap.parse_args()
im = Image.open(a.ingresso).convert("RGBA")
px = np.asarray(im).astype(np.float32)
dark = (px[..., :3].max(-1) < a.soglia) & (px[..., 3] > 30)
core = nd.binary_erosion(dark, iterations=3)
lab, n = nd.label(core)
sizes = nd.sum(core, lab, range(1, n + 1)) if n else []
centers = nd.center_of_mass(core, lab, range(1, n + 1)) if n else []
keep_out = [tuple(int(v) for v in r.split(",")) for r in a.salva]
sel = []
for i, (s, (y, x)) in enumerate(zip(sizes, centers)):
    if s < a.minimo:
        continue
    if any(x0 <= x <= x1 and y0 <= y <= y1 for x0, y0, x1, y1 in keep_out):
        continue
    sel.append(i + 1)
blob = nd.binary_dilation(np.isin(lab, sel), iterations=4) & dark
soft = nd.gaussian_filter(blob.astype(np.float32), 0.8)
px[..., 3] *= 1 - np.clip(soft * 1.4, 0, 1)
Image.fromarray(np.clip(px, 0, 255).astype(np.uint8), "RGBA").save(a.uscita, quality=92)
print("macchie tolte:", len(sel), "pixel:", int(blob.sum()))
