"""Confini di terra piu' realistici sulla mappa del mondo (13/12/2026, richiesta di Federico: «i confini attuali piu'
realistici, non serve l'accuratezza storica»). Riparte dalla bitmap delle regioni di data/mappa_mondo e cambia solo
pixel di terra tra regioni di terra: mari e coste restano identici pixel per pixel.

1. Mosaico: le suddivisioni di Natural Earth (admin-1, pubblico dominio) che stanno per almeno QUOTA dentro una sola
   regione passano tutte a quella regione: il confine diventa quello reale, frastagliato. Le suddivisioni tagliate da un
   fiume su cui corre oggi il confine restano miste, cosi' il confine resta sul fiume.
2. Ritocchi (RITOCCHI): suddivisioni date a mano a una regione (Stato della Chiesa unito: Romagna, Marche, Umbria).
3. Frastagliatura: nelle suddivisioni miste i pixel entro FASCIA dal confine si riassegnano con uno spartiacque su rumore
   frattale con i fiumi e i confini delle suddivisioni come creste (il confine si posa su fiumi e confini reali vicini).
4. Pulizia: i pezzi staccati che toccano un'altra regione passano al vicino piu' frequente; le isole restano.
5. Vincoli: costa (pixel di terra accanto al mare) e intorni di castelli e porti fermi; i contatti terra-terra devono
   restare quelli di prima: dove si perde o nasce un contatto si rimettono i pixel di prima attorno (fino a GIRI volte).

Uso: python3 confini_realistici.py <data/mappa_mondo> <geo> <uscita>
geo: ne_10m_admin_1_states_provinces.geojson, ne_10m_rivers_lake_centerlines.geojson, ne_10m_rivers_europe.geojson
(natural-earth-vector, pubblico dominio). Scrive regioni.webp, regioni_auror.webp, mondo.json e un riepilogo; poi vanno
rifatti confini_mondo.py e regioni_vista.py per le due varianti (LEGGIMI.md).
"""
import json
import os
import re
import sys
from collections import Counter, defaultdict

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage
from skimage.segmentation import watershed

import proiezione as P

Image.MAX_IMAGE_PIXELS = None

QUOTA = 0.62          # parte minima di una suddivisione dentro una regione perche' passi tutta a lei
FASCIA = 5            # pixel attorno ai confini delle suddivisioni miste rifatti dallo spartiacque
FIUME_CONFINE = 12    # pixel di confine attuale lungo un fiume dentro una suddivisione: la suddivisione resta mista
GIRI = 6
RAGGIO_RIPRISTINO = 10
SEME = 20261213
MAX_MINORANZA = 450   # pixel al massimo spostati da una suddivisione intera...
MAX_QUOTA_AREA = 0.08 # ...e al massimo questa parte della regione che li cede o li riceve
# Stato della Chiesa (Federico, 13/12/2026: «sembra spezzato in due, togli un pezzetto alla Toscana e fai per bene le
# regioni dello Stato Pontificio»): Romagna, Marche e Umbria allo Stato della Chiesa, il Lazio a Roma.
RITOCCHI = {('Italy', n): 'ID_PAPAL_STATES' for n in (
    'Bologna', 'Ferrara', 'Ravenna', 'Forlì-Cesena', 'Rimini', 'Pesaro e Urbino', 'Ancona', 'Macerata', 'Fermo',
    'Ascoli Piceno', 'Perugia', 'Terni')}
RITOCCHI.update({('Italy', n): 'ID_ROME' for n in ('Roma', 'Latina', 'Frosinone', 'Viterbo', 'Rieti')})


def load_labels(path):
    rgb = np.asarray(Image.open(path).convert('RGB'))
    return rgb, rgb[..., 0].astype(np.int32) + 256 * rgb[..., 1].astype(np.int32)


def save_labels(rgb, lab, path):
    out = rgb.copy()
    out[..., 0] = (lab % 256).astype(np.uint8)
    out[..., 1] = (lab // 256).astype(np.uint8)
    Image.fromarray(out).save(path, lossless=True, exact=True, quality=100, method=4)


def ring_px(ring):
    a = np.asarray(ring, dtype=np.float64)
    x, y = P.to_px(a[:, 1], a[:, 0], wrap=True)
    x = np.asarray(x, dtype=np.float64)
    # continuita' sull'antimeridiano della proiezione
    d = np.diff(x)
    jump = np.concatenate([[0.0], np.cumsum(np.where(d > P.WIDTH / 2, -P.WIDTH, np.where(d < -P.WIDTH / 2, P.WIDTH, 0)))])
    return np.column_stack([x + jump, y])


def raster_units(geo, h, w):
    data = json.load(open(os.path.join(geo, 'ne_10m_admin_1_states_provinces.geojson'), encoding='utf-8'))
    img = np.zeros((h, w), np.int32)
    names = [None]
    for f in data['features']:
        g = f['geometry']
        if g is None:
            continue
        pr = f['properties']
        uid = len(names)
        names.append((pr.get('admin'), pr.get('name')))
        polys = [g['coordinates']] if g['type'] == 'Polygon' else g['coordinates']
        for poly in polys:
            rings = [ring_px(r) for r in poly]
            for shift in (0.0, -P.WIDTH, P.WIDTH):
                outer = rings[0] + [shift, 0]
                if outer[:, 0].max() < 0 or outer[:, 0].min() >= w:
                    continue
                cv2.fillPoly(img, [np.round(outer * 8).astype(np.int32)], uid, lineType=cv2.LINE_8, shift=3)
                for hole in rings[1:]:
                    cv2.fillPoly(img, [np.round((hole + [shift, 0]) * 8).astype(np.int32)], 0, shift=3)
    return img, names


def raster_rivers(geo, h, w):
    m = np.zeros((h, w), np.uint8)
    for name, maxrank in (('ne_10m_rivers_lake_centerlines.geojson', 7), ('ne_10m_rivers_europe.geojson', 12)):
        path = os.path.join(geo, name)
        if not os.path.exists(path):
            continue
        for f in json.load(open(path, encoding='utf-8'))['features']:
            g = f['geometry']
            if g is None:
                continue
            rank = f['properties'].get('scalerank') or 0
            if rank > maxrank:
                continue
            lines = [g['coordinates']] if g['type'] == 'LineString' else g['coordinates']
            for ln in lines:
                if len(ln) < 2:
                    continue
                p = ring_px(ln)
                for shift in (0.0, -P.WIDTH, P.WIDTH):
                    cv2.polylines(m, [np.round((p + [shift, 0]) * 8).astype(np.int32)], False, 1, 1, cv2.LINE_8, shift=3)
    return m.astype(bool)


def land_borders(lab, land):
    """Pixel di terra con un vicino (4) di terra di un'altra regione."""
    b = np.zeros(lab.shape, bool)
    dh = (lab[:, 1:] != lab[:, :-1]) & land[:, 1:] & land[:, :-1]
    dv = (lab[1:, :] != lab[:-1, :]) & land[1:, :] & land[:-1, :]
    b[:, 1:] |= dh
    b[:, :-1] |= dh
    b[1:, :] |= dv
    b[:-1, :] |= dv
    return b


def contacts(lab, land):
    """Coppie di regioni che si toccano (4-vicinato, `land` = pixel da considerare) -> chiavi a*65536+b con a<b e posizioni."""
    out_k, out_y, out_x = [], [], []
    for a, b, ys, xs in ((lab[:, :-1], lab[:, 1:], *np.nonzero((lab[:, 1:] != lab[:, :-1]) & land[:, 1:] & land[:, :-1])),
                         (lab[:-1, :], lab[1:, :], *np.nonzero((lab[1:, :] != lab[:-1, :]) & land[1:, :] & land[:-1, :]))):
        ga, gb = a[ys, xs], b[ys, xs]
        out_k.append(np.minimum(ga, gb).astype(np.int64) * 65536 + np.maximum(ga, gb))
        out_y.append(ys)
        out_x.append(xs)
    return np.concatenate(out_k), np.concatenate(out_y), np.concatenate(out_x)


def fbm(h, w, rng):
    """Rumore frattale (somma di griglie casuali ingrandite), circa in [0, 1]."""
    tot = np.zeros((h, w), np.float32)
    amp, norm = 1.0, 0.0
    for cell in (48, 24, 12, 6, 3):
        gh, gw = h // cell + 2, w // cell + 2
        g = rng.random((gh, gw), dtype=np.float32)
        up = cv2.resize(g, (gw * cell, gh * cell), interpolation=cv2.INTER_CUBIC)[:h, :w]
        tot += amp * up
        norm += amp
        amp *= 0.62
    return tot / norm


def castles(path):
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path, encoding='latin-1'):
        m = re.match(r'\s*Set(Castle|Port)::\s+(ID_\w+)\s+(-?\d+)\s+(-?\d+)', line)
        if m:
            out.setdefault(m.group(2), []).append((m.group(1), int(m.group(3)) / 16.0, int(m.group(4)) / 16.0))
    return out


def main(data_dir, geo, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    rng = np.random.default_rng(SEME)
    rgb, old = load_labels(os.path.join(data_dir, 'regioni.webp'))
    rgb_a, old_a = load_labels(os.path.join(data_dir, 'regioni_auror.webp'))
    mondo = json.load(open(os.path.join(data_dir, 'mondo.json'), encoding='utf-8'))
    sea_first = int(mondo['sea_first'])
    index_of = {r['id']: r['index'] for r in mondo['regions']}
    id_of = {v: k for k, v in index_of.items()}
    h, w = old.shape
    land = (old > 0) & (old < sea_first)
    log = []

    # pixel fermi: costa, castelli e porti
    fixed = np.zeros((h, w), bool)
    pts = castles(os.path.join(data_dir, 'startpos_mondo.txt'))
    for rid, lst in pts.items():
        for kind, x, y in lst:
            r = 6 if kind == 'Port' else 5
            x0, y0 = int(x), int(y)
            fixed[max(0, y0 - r):y0 + r + 1, max(0, x0 - r):x0 + r + 1] = True
    luoghi = os.path.join(data_dir, '..', 'luoghi', 'posizioni.cfg')
    if os.path.exists(luoghi):
        for line in open(luoghi, encoding='utf-8'):
            m = re.match(r'\s*\w+=Vector2\((\d+), (\d+)\)', line)
            if m:
                x0, y0 = int(m.group(1)), int(m.group(2))
                fixed[max(0, y0 - 4):y0 + 5, max(0, x0 - 4):x0 + 5] = True
    fixed &= land

    print('suddivisioni...', flush=True)
    units, names = raster_units(geo, h, w)
    units[~land] = 0
    print('fiumi...', flush=True)
    rivers = raster_rivers(geo, h, w) & land

    # 1. quote delle suddivisioni
    sel = units > 0
    key = units[sel].astype(np.int64) * 4096 + old[sel]
    kk, cnt = np.unique(key, return_counts=True)
    per_unit = defaultdict(list)
    for k, c in zip(kk.tolist(), cnt.tolist()):
        per_unit[k // 4096].append((c, k % 4096))
    border_old = land_borders(old, land)
    river_border = ndimage.binary_dilation(rivers, iterations=2) & border_old
    rb_count = np.bincount(units[river_border], minlength=len(names))
    target = np.zeros(len(names), np.int32)
    area_old = np.bincount(old[land], minlength=4096)
    n_whole = n_river = n_mixed = n_big = 0
    for u, lst in per_unit.items():
        tot = sum(c for c, _ in lst)
        c, g = max(lst)
        if c / tot >= 0.999:
            target[u] = g
            continue
        if c / tot < QUOTA:
            n_mixed += 1
            continue
        if rb_count[u] >= FIUME_CONFINE:
            n_river += 1
            continue
        minority = [(c2, g2) for c2, g2 in lst if g2 != g]
        if tot - c > MAX_MINORANZA or tot - c > MAX_QUOTA_AREA * area_old[g] or any(
                c2 > MAX_QUOTA_AREA * area_old[g2] for c2, g2 in minority):
            n_big += 1
            continue
        target[u] = g
        n_whole += 1
    for u, nm in enumerate(names):
        if nm in RITOCCHI:
            target[u] = index_of[RITOCCHI[nm]]
            log.append('ritocco %s/%s -> %s' % (nm[0], nm[1], RITOCCHI[nm]))
    log.append('suddivisioni intere %d, miste %d, miste per un fiume %d, miste perche\' troppo grandi %d' % (n_whole, n_mixed, n_river, n_big))
    print(log[-1], flush=True)

    new = old.copy()
    assigned = target[units] > 0
    move = assigned & ~fixed
    # mai verso una regione che su quella terraferma o isola non c'era (isolotti di una suddivisione lontana)
    comp, _ = ndimage.label(land)
    present = np.unique(comp[land].astype(np.int64) * 4096 + old[land])
    ys, xs = np.nonzero(move)
    tg = target[units[ys, xs]]
    ok = np.isin(comp[ys, xs].astype(np.int64) * 4096 + tg, present)
    new[ys[ok], xs[ok]] = tg[ok]
    del comp, ys, xs, tg, ok

    # 3. frastagliatura nelle suddivisioni miste
    print('spartiacque...', flush=True)
    b_new = land_borders(new, land)
    dist = ndimage.distance_transform_edt(~b_new)
    band = (dist <= FASCIA) & land & ~fixed & ~assigned
    noise = fbm(h, w, rng)
    ub = np.zeros((h, w), bool)
    ub[:, 1:] |= units[:, 1:] != units[:, :-1]
    ub[1:, :] |= units[1:, :] != units[:-1, :]
    elev = noise + 2.5 * cv2.GaussianBlur(rivers.astype(np.float32), (5, 5), 1.0) * 4 + 0.8 * ub.astype(np.float32)
    mask = ndimage.binary_dilation(band, iterations=1) & land
    markers = np.where(mask & ~band, new, 0).astype(np.int32)
    # lavora a riquadri per contenere la memoria
    T = 1024
    for ty in range(0, h, T):
        for tx in range(0, w, T):
            sl = (slice(max(0, ty - 8), min(h, ty + T + 8)), slice(max(0, tx - 8), min(w, tx + T + 8)))
            mk = mask[sl]
            if not mk.any():
                continue
            res = watershed(elev[sl], markers=markers[sl], mask=mk)
            inner = (slice(ty - sl[0].start, ty - sl[0].start + T), slice(tx - sl[1].start, tx - sl[1].start + T))
            bb = band[sl][inner]
            r = res[inner]
            tgt = new[sl][inner]
            ok = bb & (r > 0)
            tgt[ok] = r[ok]
    del elev, noise, dist

    # 4. pulizia dei pezzi staccati
    changed_total = 0
    for it in range(3):
        moved = 0
        for g in np.unique(new[land]):
            m = new == g
            sl_all = ndimage.find_objects(m.astype(np.int8))[0] if m.any() else None
            if sl_all is None:
                continue
            ys0, ye = max(0, sl_all[0].start - 2), min(h, sl_all[0].stop + 2)
            xs0, xe = max(0, sl_all[1].start - 2), min(w, sl_all[1].stop + 2)
            sub = m[ys0:ye, xs0:xe]
            lab_c, n = ndimage.label(sub)
            if n <= 1:
                continue
            sizes = np.bincount(lab_c.ravel())[1:]
            keep = 1 + int(sizes.argmax())
            # il pezzo col castello, se c'e'
            for kind, x, y in pts.get(id_of.get(int(g), ''), []):
                if kind == 'Castle':
                    cy, cx = int(y) - ys0, int(x) - xs0
                    if 0 <= cy < sub.shape[0] and 0 <= cx < sub.shape[1] and lab_c[cy, cx] > 0:
                        keep = int(lab_c[cy, cx])
            local = new[ys0:ye, xs0:xe]
            land_l = land[ys0:ye, xs0:xe]
            for k in range(1, n + 1):
                if k == keep:
                    continue
                piece = lab_c == k
                ring = ndimage.binary_dilation(piece) & ~piece & land_l
                nb = local[ring]
                nb = nb[nb != g]
                if nb.size == 0:
                    continue   # isola
                # solo pezzi che prima non erano gia' staccati: un pezzo vecchio di questa regione resta
                if (old[ys0:ye, xs0:xe][piece] == g).mean() > 0.95:
                    continue
                local[piece & ~fixed[ys0:ye, xs0:xe]] = Counter(nb.tolist()).most_common(1)[0][0]
                moved += 1
        changed_total += moved
        if not moved:
            break
    log.append('pezzi staccati riassegnati %d' % changed_total)

    # 5. contatti: quelli dello startpos che c'erano nella bitmap restano, non ne nascono di nuovi fuori dallo startpos
    every = old > 0
    k_old, y_old, x_old = contacts(old, every)
    touch_old = set(np.unique(k_old).tolist())
    startpos_pairs = set()
    for line in open(os.path.join(data_dir, 'startpos_mondo.txt'), encoding='latin-1'):
        if line.startswith('SetNeighbours::'):
            ids = line.split()[1:]
            a = index_of.get(ids[0])
            for b in ids[1:]:
                b = index_of.get(b)
                if a and b:
                    startpos_pairs.add(min(a, b) * 65536 + max(a, b))
    a_old = touch_old
    yy, xx = np.mgrid[-RAGGIO_RIPRISTINO:RAGGIO_RIPRISTINO + 1, -RAGGIO_RIPRISTINO:RAGGIO_RIPRISTINO + 1]
    disc = (yy ** 2 + xx ** 2) <= RAGGIO_RIPRISTINO ** 2
    for it in range(GIRI):
        k_new, y_new, x_new = contacts(new, every)
        a_new = set(np.unique(k_new).tolist())
        extra = a_new - a_old - startpos_pairs
        lost = (a_old & startpos_pairs) - a_new
        if not extra and not lost:
            break
        restore = np.zeros((h, w), bool)
        if extra:
            sel = np.isin(k_new, list(extra))
            restore[y_new[sel], x_new[sel]] = True
        if lost:
            sel = np.isin(k_old, list(lost))
            restore[y_old[sel], x_old[sel]] = True
        restore = cv2.dilate(restore.astype(np.uint8), disc.astype(np.uint8)).astype(bool) & land
        new[restore] = old[restore]
        log.append('giro %d: contatti nuovi %d, persi %d, pixel ripristinati %d' % (it + 1, len(extra), len(lost), int(restore.sum())))
        print(log[-1], flush=True)
    k_new, _, _ = contacts(new, every)
    a_new = set(np.unique(k_new).tolist())
    log.append('contatti: prima %d, dopo %d; persi dello startpos %d, nuovi fuori dallo startpos %d' % (
        len(a_old), len(a_new), len((a_old & startpos_pairs) - a_new), len(a_new - a_old - startpos_pairs)))
    for k in sorted(a_old - a_new):
        log.append('  tolto (non era nello startpos): %s - %s' % (id_of.get(k // 65536), id_of.get(k % 65536)))
    for k in sorted(a_new - a_old):
        log.append('  nuovo (nello startpos): %s - %s' % (id_of.get(k // 65536), id_of.get(k % 65536)))

    # castelli dentro
    bad = []
    for rid, lst in pts.items():
        for kind, x, y in lst:
            if kind == 'Castle' and new[int(y), int(x)] != index_of.get(rid, -1):
                bad.append(rid)
    log.append('castelli fuori dalla loro regione: %s' % (bad or 'nessuno'))
    assert np.array_equal(new[~land], old[~land])

    # variante degli Auror: stessi cambi fuori da Atlantide
    same = old_a == old
    new_a = old_a.copy()
    new_a[same] = new[same]

    save_labels(rgb, new, os.path.join(out_dir, 'regioni.webp'))
    save_labels(rgb_a, new_a, os.path.join(out_dir, 'regioni_auror.webp'))
    np.save(os.path.join(out_dir, 'regioni_vecchie.npy'), old.astype(np.uint16))
    np.save(os.path.join(out_dir, 'regioni_nuove.npy'), new.astype(np.uint16))

    # mondo.json: pixel e punto del nome se finito fuori
    counts = np.bincount(new_a.ravel(), minlength=4096)
    moved_labels = []
    for r in mondo['regions']:
        if r['sea']:
            continue
        old_px = r.get('pixels', 0)
        r['pixels'] = int(counts[r['index']])
        lx, ly = r.get('label', [0, 0])
        if new_a[int(ly), int(lx)] != r['index']:
            m = new_a == r['index']
            sl = ndimage.find_objects(m.astype(np.int8))[0]
            d = ndimage.distance_transform_edt(np.pad(m[sl], 1))[1:-1, 1:-1]
            py, px = np.unravel_index(int(np.argmax(d)), d.shape)
            r['label'] = [int(px + sl[1].start), int(py + sl[0].start)]
            moved_labels.append(r['id'])
        if old_px:
            ch = (r['pixels'] - old_px) / old_px
            if abs(ch) > 0.12:
                log.append('superficie %s %+.0f%%' % (r['id'], ch * 100))
    log.append('nomi spostati: %s' % (moved_labels or 'nessuno'))
    json.dump(mondo, open(os.path.join(out_dir, 'mondo.json'), 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    diff = int((new != old).sum())
    log.append('pixel cambiati %d su %d di terra (%.1f%%)' % (diff, int(land.sum()), 100.0 * diff / land.sum()))
    open(os.path.join(out_dir, 'riepilogo.txt'), 'w', encoding='utf-8').write('\n'.join(log) + '\n')
    print('\n'.join(log))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3])
