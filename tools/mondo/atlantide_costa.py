"""Costa di Atlantide piu' frastagliata (11/12/2026, richiesta di Federico: «fai anche la costa dell'isola meno regolare»).

Rifa' la terra dell'isola nella bitmap regioni_auror con atlantide.land_grid (contorno armonico + rumore frattale a due
scale, senza isolotti minuscoli ne' laghetti): i pixel che diventano mare prendono la zona di mare piu' vicina, quelli che
diventano terra un indice provvisorio dell'isola. Poi si lanciano, nell'ordine:
  atlantide_confini.py (territori, castelli, porti, mondo.json, startpos), confini_mondo.py e regioni_vista.py per la
  variante Auror, posiziona_luoghi.py, e dipingi_v2.py ... atlantide (plancia e dettaglio).

Uso: python3 atlantide_costa.py <regioni_auror.webp> <mondo.json> <uscita.webp>
"""
import json
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

import atlantide as A


def main(src, mondo_path, dst):
    img = np.asarray(Image.open(src).convert('RGB'))
    lab = img[..., 0].astype(np.uint16) + 256 * img[..., 1].astype(np.uint16)
    regions = json.load(open(mondo_path))['regions']
    ids = [t[0] for t in A.TERRITORIES]
    island_idx = np.array([r['index'] for r in regions if r['id'] in ids], np.uint16)
    atl = int(next(r['index'] for r in regions if r['id'] == 'ID_ATLANTIS'))
    cx, cy = A.center_px()
    hx, hy = A.HALF_BOX
    ya, yb, xa, xb = int(cy - hy), int(cy + hy), int(cx - hx), int(cx + hx)
    yy, xx = np.mgrid[ya:yb, xa:xb]
    new_land = A.land_grid(xx + 0.5, yy + 0.5)
    sub = lab[ya:yb, xa:xb].copy()
    old_land = np.isin(sub, island_idx)
    if old_land[0].any() or old_land[-1].any() or old_land[:, 0].any() or old_land[:, -1].any():
        raise SystemExit("l'isola tocca il bordo della finestra")
    # mare: la zona di mare del pixel di mare piu' vicino
    _, (iy, ix) = ndimage.distance_transform_edt(old_land, return_indices=True)
    sea_near = sub[iy, ix]
    out = np.where(new_land, np.uint16(atl), np.where(old_land, sea_near, sub))
    lab[ya:yb, xa:xb] = out
    rgb = np.zeros(lab.shape + (3,), np.uint8)
    rgb[..., 0] = lab & 255
    rgb[..., 1] = lab >> 8
    Image.fromarray(rgb).save(dst, 'WEBP', lossless=True, exact=True, method=6)
    print('terra prima', int(old_land.sum()), 'dopo', int(new_land.sum()))


if __name__ == '__main__':
    main(*sys.argv[1:4])
