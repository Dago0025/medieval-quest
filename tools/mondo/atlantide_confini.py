"""Confini dei territori di Atlantide rifatti sui fiumi inventati (29/11/2026, ADR-170), senza toccare il resto della mappa.

Rispetto ad atlantide_dati.py (che rifa' tutta l'isola da zero) cambia solo cio' che dipende dalla forma dei territori:
pixel della bitmap regioni_auror, origine/etichetta/pixel delle voci dell'isola in mondo.json, castelli e porti dei
quattro territori esterni in startpos_atlantide.txt (confinanti controllati). In piu' dipinge i fiumi sulla plancia con
l'isola, con il colore e la trasparenza dei fiumi di dipingi.py.

Uso: python3 atlantide_confini.py <regioni_auror.png> <mondo.json> <startpos_atlantide.txt> <plancia_auror.jpg> <uscita>
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

import atlantide as A
import crescita
import proiezione as P
from fase3_finale import pole, port_position
from genera_startpos import port_direction

Image.MAX_IMAGE_PIXELS = None
S = P.STARTPOS_SCALE
RIVER = np.array([104, 128, 124], np.float32)   # come dipingi.py


def read_index(path):
    img = np.asarray(Image.open(path).convert('RGB'))
    return img[..., 0].astype(np.uint16) + 256 * img[..., 1].astype(np.uint16)


def write_index(path, lab):
    rgb = np.zeros(lab.shape + (3,), np.uint8)
    rgb[..., 0] = lab & 255
    rgb[..., 1] = lab >> 8
    Image.fromarray(rgb).save(path, optimize=True)


def label_point(m, ox, oy, cx, cy):
    dist = ndimage.distance_transform_edt(np.pad(m, 1))[1:-1, 1:-1]
    ys, xs = np.mgrid[0:m.shape[0], 0:m.shape[1]]
    dc = np.hypot(xs + ox - cx, ys + oy - cy)
    score = np.minimum(dist, 25.0) * np.clip(dc / 60.0, 0.15, 1.0) + 0.02 * dist
    score[~m] = -1
    ly, lx = np.unravel_index(int(np.argmax(score)), score.shape)
    return [int(lx + ox), int(ly + oy)]


def main(auror_png, mondo_path, startpos_path, plancia_path, out):
    os.makedirs(out, exist_ok=True)
    lab = read_index(auror_png)
    H, W = lab.shape
    mondo = json.load(open(mondo_path))
    regions = mondo['regions']
    ids = [t[0] for t in A.TERRITORIES]
    index = {r['id']: r['index'] for r in regions if r['id'] in ids}
    cx, cy = A.center_px()
    hx, hy = A.HALF_BOX
    ya, yb, xa, xb = int(cy - hy), int(cy + hy), int(cx - hx), int(cx + hx)
    yy, xx = np.mgrid[ya:yb, xa:xb]
    X, Y = xx + 0.5, yy + 0.5
    terr = A.territory(X, Y)
    canal = (np.abs(X - cx) <= 3.0 * A.SCALE) & (Y > cy) & (terr >= 0)
    terr = np.where(canal, 0, terr)
    sub = lab[ya:yb, xa:xb].copy()
    island_old = np.isin(sub, np.array(list(index.values()), np.uint16))
    if not np.array_equal(island_old, terr >= 0):
        raise SystemExit("la terra dell'isola non coincide con quella della bitmap")
    for k, rid in enumerate(ids):
        sub[terr == k] = index[rid]
    lab[ya:yb, xa:xb] = sub
    write_index(os.path.join(out, 'regioni_auror.png'), lab)
    np.save(os.path.join(out, 'regioni_auror.npy'), lab)

    id_of = {r['index']: r['id'] for r in regions}
    pairs = crescita.adjacency(sub.astype(np.int32), wrap=False)
    nb = sorted({tuple(sorted((id_of[a], id_of[b]))) for a, b in pairs if a in index.values() or b in index.values()})
    info = {}
    for rid in ids:
        m = sub == index[rid]
        px, py, _ = pole(m)
        gx, gy = px + xa, py + ya
        if rid == 'ID_ATLANTIS':
            gx, gy = int(cx), int(cy)
        seas = [b if a == rid else a for a, b in nb if rid in (a, b)]
        seas = [s_ for s_ in seas if s_ not in index]
        port = None
        if seas:
            sea_idx = [next(r['index'] for r in regions if r['id'] == s_) for s_ in seas]
            port = port_position(lab, index[rid], sea_idx, gx, gy, W, H)
        info[rid] = {'castle': (gx, gy), 'port': port, 'pixels': int(m.sum()),
                     'label': label_point(m, xa, ya, gx, gy)}
    for r in regions:
        if r['id'] in info:
            r['origin'] = list(info[r['id']]['castle'])
            r['pixels'] = info[r['id']]['pixels']
            if r['id'] != 'ID_ATLANTIS':
                r['label'] = info[r['id']]['label']
    json.dump(mondo, open(os.path.join(out, 'mondo.json'), 'w'), separators=(',', ':'))

    lines = open(startpos_path, encoding='latin-1').read().replace('\r\n', '\n').rstrip('\n').split('\n')
    old_nb = set()
    for line in lines:
        if line.startswith('SetNeighbours::'):
            f = line.split('\t')
            for b in f[2:]:
                old_nb.add(tuple(sorted((f[1], b))))
    if set(nb) != old_nb:
        print('CONFINANTI CAMBIATI', sorted(set(nb) ^ old_nb))
    nb = sorted(set(nb) | old_nb)   # i confinanti di prima restano (come per il resto della mappa)
    out_lines = []
    for line in lines:
        f = line.split('\t')
        if line.startswith('SetCastle::') and f[1] in info and f[1] != 'ID_ATLANTIS':
            gx, gy = info[f[1]]['castle']
            line = 'SetCastle::\t%s\t%d\t%d' % (f[1], gx * S + S // 2, gy * S + S // 2)
        elif line.startswith('SetPort::') and f[1] in info and f[1] != 'ID_ATLANTIS' and info[f[1]]['port']:
            ppx, ppy = info[f[1]]['port']
            line = 'SetPort::\t%s\t%d\t%d\t%d' % (f[1], ppx * S + S // 2, ppy * S + S // 2, port_direction(lab, ppx, ppy))
        elif line.startswith('SetNeighbours::'):
            continue
        out_lines.append(line)
    by = {}
    for a, b in nb:
        by.setdefault(a, []).append(b)
        by.setdefault(b, []).append(a)
    for rid in ids:
        out_lines.append('SetNeighbours::\t%s\t%s' % (rid, '\t'.join(sorted(by[rid]))))
    for rid, lst in sorted(by.items()):
        if rid not in index:
            out_lines.append('SetNeighbours::\t%s\t%s' % (rid, '\t'.join(sorted(x for x in lst if x in index))))
    open(os.path.join(out, 'startpos_atlantide.txt'), 'w', encoding='latin-1', newline='\r\n').write('\n'.join(out_lines) + '\n')

    # fiumi dipinti sulla plancia con l'isola (solo la finestra dell'isola cambia)
    src = Image.open(plancia_path)
    q = getattr(src, 'quantization', None)
    pl = np.asarray(src.convert('RGB')).copy()
    win = pl[ya:yb, xa:xb].astype(np.float32)
    img = Image.new('L', (xb - xa, yb - ya), 0)
    d = ImageDraw.Draw(img)
    for line in A.rivers():
        pts = [(px - xa, py - ya) for px, py in line]
        n = len(pts)
        for i in range(n - 1):
            w = 1 if i < n * 0.35 else 2        # piu' largo verso la foce
            d.line([pts[i], pts[i + 1]], fill=150, width=w)
    rv = np.asarray(img.filter(__import__('PIL.ImageFilter', fromlist=['GaussianBlur']).GaussianBlur(0.6)), np.float32) / 255.0
    land = A.land(X, Y) & ~A.rings(X, Y) & ~canal
    rv = rv * land
    win = win + (RIVER - win) * (np.clip(rv * 1.2, 0, 1) * 0.6)[..., None]
    pl[ya:yb, xa:xb] = np.clip(win, 0, 255).astype(np.uint8)
    kw = {'qtables': q, 'subsampling': 'keep'} if q else {'quality': 92}
    try:
        Image.fromarray(pl).save(os.path.join(out, 'plancia_auror.jpg'), **kw)
    except Exception:
        Image.fromarray(pl).save(os.path.join(out, 'plancia_auror.jpg'), quality=92)
    print('isola: confinanti', nb)
    print({k: (v['castle'], v['port'], v['pixels']) for k, v in info.items()})


if __name__ == '__main__':
    main(*sys.argv[1:6])
