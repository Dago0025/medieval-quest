"""Ritocchi storici della bitmap delle regioni dopo la crescita (29/11/2026, ADR-170).

RITOCCHI: (regione che cede, regione che riceve, longitudine minima, finestra lat/lon): i pezzi della regione che cede
delimitati dai confini delle suddivisioni di Natural Earth (province, per l'Italia) con il centro a est della longitudine
passano alla regione che riceve. Primo ritocco (Federico: «i 2 territori dello Stato Pontificio devono toccarsi, quindi
togli un pezzo alla Toscana»): Marche e Umbria passano dalla Toscana allo Stato della Chiesa, che cosi' tocca Roma.

Uso: ritocchi.apply(lab, index_of, geo) sulla bitmap piena (indici uint16), restituisce le regioni cambiate.
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

import proiezione as P

RITOCCHI = [
    ('ID_TUSCANY', 'ID_PAPAL_STATES', 12.25, (45.0, 9.0, 41.5, 15.0)),
]


def apply(lab, index_of, geo):
    data = json.load(open(os.path.join(geo, 'ne_10m_admin_1_states_provinces_lines.geojson'), encoding='utf-8'))
    changed = set()
    for give, take, lon_min, (la0, lo0, la1, lo1) in RITOCCHI:
        x0, y0 = [int(v) for v in P.to_px(la0, lo0)]
        x1, y1 = [int(v) for v in P.to_px(la1, lo1)]
        win = lab[y0:y1, x0:x1]
        ig, it = index_of[give], index_of[take]
        img = Image.new('L', (x1 - x0, y1 - y0), 0)
        d = ImageDraw.Draw(img)
        for f in data['features']:
            g = f['geometry']
            if g is None:
                continue
            lines = g['coordinates'] if g['type'] == 'MultiLineString' else [g['coordinates']]
            for line in lines:
                pts = np.asarray(line, dtype=np.float64)
                if pts[:, 0].max() < lo0 or pts[:, 0].min() > lo1 or pts[:, 1].max() < la1 or pts[:, 1].min() > la0:
                    continue
                x, y = P.to_px(pts[:, 1], pts[:, 0])
                d.line(list(zip((x - x0).tolist(), (y - y0).tolist())), fill=255, width=1)
        walls = np.asarray(img) > 0
        m = win == ig
        comp, n = ndimage.label(m & ~walls)
        moved = np.zeros(m.shape, bool)
        for k in range(1, n + 1):
            ys, xs = np.nonzero(comp == k)
            _, lon = P.to_latlon(xs.mean() + x0, ys.mean() + y0)
            if lon > lon_min:
                moved |= comp == k
        # i pixel dei confini (le linee) vanno alla parte che li circonda di piu'
        rest = m & ~moved & walls
        if rest.any():
            near = ndimage.binary_dilation(moved, iterations=2)
            moved |= rest & near & ~ndimage.binary_dilation(m & ~moved & ~walls, iterations=1)
        # resta un solo pezzo della regione che cede: i frammenti staccati dal pezzo principale passano anch'essi
        # (solo sulla stessa terraferma: le isole, come l'arcipelago toscano, restano dove sono)
        land, _ = ndimage.label((win > 0) & (win < 1024))
        keep, nk = ndimage.label(m & ~moved)
        if nk > 1:
            sizes = np.bincount(keep.ravel())
            sizes[0] = 0
            main = int(sizes.argmax())
            main_land = int(np.bincount(land[keep == main]).argmax())
            for k in range(1, nk + 1):
                if k != main and int(np.bincount(land[keep == k]).argmax()) == main_land:
                    moved |= keep == k
        win[moved] = it
        lab[y0:y1, x0:x1] = win
        changed |= {give, take}
        print('ritocco %s -> %s: %d pixel' % (give, take, int(moved.sum())))
    return changed
