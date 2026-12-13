"""Rotte commerciali della mappa del mondo (13/12/2026, richiesta di Federico): 7 rotte di terra e 2 rotte oceaniche.
Ogni rotta parte dal castello della regione di partenza e arriva al castello della regione d'arrivo; in mezzo segue i
punti di passaggio storici (città, oasi, passi, stretti). I tratti di mare seguono l'acqua della bitmap (percorso di
costo minimo a 1/4 della risoluzione, lontano dalla costa); un'oceanica va dal castello al porto, attraversa il mare e
risale dal porto al castello.

Uso: python3 rotte.py <data/mappa_mondo> <rotte_storiche.json> <uscita/rotte.json>
rotte_storiche.json: punti di passaggio (lat, lon, tipo terra|mare) raccolti per la proposta del 13/12/2026.
Scrive per ogni rotta: id, nomi it/en, tipo, anni di attività e apogeo, merci, contatto (rotte oceaniche), regioni di
terra attraversate in ordine (le tappe del transito) e i punti della linea in pixel della bitmap.
"""
import json
import os
import re
import sys

import numpy as np
from PIL import Image
from scipy import ndimage
from skimage.graph import MCP_Geometric

import proiezione as P

Image.MAX_IMAGE_PIXELS = None
S = 4   # riduzione per i percorsi di mare

TERRA = ['via_seta_nord', 'variaghi_greci', 'fiere_champagne', 'sahara_occidentale', 'hajj_siria_mecca_yemen',
         'grand_trunk', 'qhapaq_nan']
# rotta oceanica -> (id nuovo, nome it, nome en, continenti da una parte, continenti dall'altra)
OCEANICHE = {
    'carrera_indias_nueva_espana': ('atlantico', "Rotta dell'Atlantico", 'Atlantic route', ['europa', 'africa'], ['americhe']),
    'galeone_manila': ('pacifico', 'Rotta del Pacifico', 'Pacific route', ['asia', 'oceania', 'siberia'], ['americhe']),
}
NOMI = {   # nome breve it, en
    'via_seta_nord': ('Via della Seta', 'Silk Road'),
    'variaghi_greci': ('Via dei Variaghi ai Greci', 'Route from the Varangians to the Greeks'),
    'fiere_champagne': ('Strada delle fiere di Champagne', 'Champagne Fairs road'),
    'sahara_occidentale': ('Rotta transahariana', 'Trans-Saharan route'),
    'hajj_siria_mecca_yemen': ("Via dell'Incenso", 'Incense Road'),
    'grand_trunk': ('Grand Trunk Road', 'Grand Trunk Road'),
    'qhapaq_nan': ('Qhapaq Ñan', 'Qhapaq Ñan'),
}


RINOMINA = {'via_seta_nord': 'via_seta', 'variaghi_greci': 'via_variaghi', 'sahara_occidentale': 'transahariana',
            'hajj_siria_mecca_yemen': 'via_incenso'}


def load_labels(path):
    rgb = np.asarray(Image.open(path).convert('RGB')).astype(np.int32)
    return rgb[..., 0] + 256 * rgb[..., 1]


def startpos_points(path):
    out = {}
    for line in open(path, encoding='latin-1'):
        m = re.match(r'\s*Set(Castle|Port)::\s+(ID_\w+)\s+(-?\d+)\s+(-?\d+)', line)
        if m:
            out.setdefault((m.group(1), m.group(2)), (int(m.group(3)) / 16.0, int(m.group(4)) / 16.0))
    return out


def chaikin(p, it):
    for _ in range(it):
        if len(p) < 3:
            break
        q = 0.75 * p[:-1] + 0.25 * p[1:]
        s = 0.25 * p[:-1] + 0.75 * p[1:]
        b = np.empty((2 * len(q), 2))
        b[0::2] = q
        b[1::2] = s
        p = np.vstack([p[:1], b, p[-1:]])
    return p


def simplify(pts, tol):
    n = len(pts)
    if n < 3:
        return pts
    keep = np.zeros(n, bool)
    keep[0] = keep[-1] = True
    stack = [(0, n - 1)]
    while stack:
        lo, hi = stack.pop()
        if hi <= lo + 1:
            continue
        a, b = pts[lo], pts[hi]
        seg = pts[lo + 1:hi]
        ab = b - a
        ll = float((ab ** 2).sum())
        t = np.clip(((seg - a) @ ab) / ll, 0, 1) if ll else np.zeros(len(seg))
        d = ((seg - (a + t[:, None] * ab)) ** 2).sum(1)
        i = int(d.argmax())
        if d[i] > tol * tol:
            keep[lo + 1 + i] = True
            stack += [(lo, lo + 1 + i), (lo + 1 + i, hi)]
    return pts[keep]


def main(data_dir, src, dst):
    lab = load_labels(os.path.join(data_dir, 'regioni.webp'))
    mondo = json.load(open(os.path.join(data_dir, 'mondo.json'), encoding='utf-8'))
    sea_first = int(mondo['sea_first'])
    id_of = {r['index']: r['id'] for r in mondo['regions']}
    h, w = lab.shape
    pts_sp = startpos_points(os.path.join(data_dir, 'startpos_mondo.txt'))
    water = lab >= sea_first
    w4 = np.asarray(Image.fromarray(water.astype(np.uint8) * 255).resize((w // S, h // S), Image.BOX)) > 127
    dist = ndimage.distance_transform_edt(w4)
    cost = np.where(w4, 1.0 + 3.0 / np.maximum(dist, 1), np.inf)
    cost2 = np.hstack([cost, cost])
    H4, W4 = w4.shape
    _, near = ndimage.distance_transform_edt(~w4, return_indices=True)

    def region_at(x, y):
        return int(lab[int(np.clip(round(y), 0, h - 1)), int(round(x)) % w])

    def sea_path(a, b):
        """Percorso sull'acqua da a a b (pixel della bitmap, b continuo rispetto ad a)."""
        ay, ax = near[0][int(np.clip(a[1] / S, 0, H4 - 1)), int(a[0] / S) % W4], near[1][int(np.clip(a[1] / S, 0, H4 - 1)), int(a[0] / S) % W4]
        by, bx = near[0][int(np.clip(b[1] / S, 0, H4 - 1)), int(b[0] / S) % W4], near[1][int(np.clip(b[1] / S, 0, H4 - 1)), int(b[0] / S) % W4]
        if abs(bx + W4 - ax) < abs(bx - ax):
            bx += W4
        m = MCP_Geometric(cost2, fully_connected=True)
        m.find_costs([(ay, ax)], [(by, bx)])
        try:
            path = np.array(m.traceback((by, bx)), float)
        except ValueError:   # acque non collegate a questa risoluzione (stretti sottili): tratto diritto
            return [a, b]
        off = round((a[0] / S - ax) / W4) * W4
        return [((px + off) * S + S / 2, py * S + S / 2) for py, px in path]

    def regions_along(line):
        seq = []
        for (x0, y0), (x1, y1) in zip(line[:-1], line[1:]):
            n = int(max(abs(x1 - x0), abs(y1 - y0)) / 1.5) + 2
            for t in np.linspace(0, 1, n):
                g = region_at(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t)
                if 0 < g < sea_first:
                    rid = id_of[g]
                    if not seq or seq[-1] != rid:
                        seq.append(rid)
        out = []
        for r in seq:
            if r not in out:
                out.append(r)
        return out

    data = {r['id']: r for r in json.load(open(src, encoding='utf-8'))['rotte']}
    result = []
    for rid in TERRA + list(OCEANICHE):
        r = data[rid]
        wp = r['waypoint']
        lat = np.array([q['lat'] for q in wp])
        lon = np.array([q['lon'] for q in wp])
        x, y = P.to_px(lat, lon)
        x = np.asarray(x, float)
        y = np.asarray(y, float)
        for i in range(1, len(x)):
            while x[i] - x[i - 1] > w / 2:
                x[i] -= w
            while x[i] - x[i - 1] < -w / 2:
                x[i] += w
        def land_region(px, py):
            for rad in range(0, 60, 2):
                ys, xs = np.mgrid[-rad:rad + 1, -rad:rad + 1]
                order = np.argsort((ys ** 2 + xs ** 2).ravel())
                for k in order:
                    g = region_at(px + xs.ravel()[k], py + ys.ravel()[k])
                    if 0 < g < sea_first:
                        return id_of[g]
            return None
        first = land_region(x[0], y[0])
        last = land_region(x[-1], y[-1])
        ocean = rid in OCEANICHE
        c0 = pts_sp[('Castle', first)]
        c1 = pts_sp[('Castle', last)]

        def cont(p, ref):
            px, py = p
            while px - ref > w / 2:
                px -= w
            while px - ref < -w / 2:
                px += w
            return (px, py)
        c0 = cont(c0, x[0])
        c1 = cont(c1, x[-1])
        line = [c0]
        if ocean:
            p0 = cont(pts_sp.get(('Port', first), c0), x[0])
            p1 = cont(pts_sp.get(('Port', last), c1), x[-1])
            line.append(p0)
            mid = [p0] + [(x[i], y[i]) for i in range(1, len(x) - 1) if wp[i]['tipo'] == 'mare'] + [p1]
            for a, b in zip(mid[:-1], mid[1:]):
                line += sea_path(a, cont(b, a[0]))[1:]
            line += [p1, c1]
        else:
            inner = [(x[i], y[i]) for i in range(1, len(x) - 1)]
            stops = [c0] + inner + [c1]
            for i in range(len(stops) - 1):
                sea_leg = 0 < i < len(stops) - 2 and (wp[i]['tipo'] == 'mare' or wp[i + 1]['tipo'] == 'mare') \
                    and r['tipo'] != 'terra'
                if sea_leg:
                    line += sea_path(stops[i], stops[i + 1])[1:]
                line.append(stops[i + 1])
        arr = np.array(line, float)
        arr = simplify(arr, 2.0 if ocean else 0.8)
        arr = chaikin(arr, 2)
        arr = simplify(arr, 0.4)
        regions = regions_along([tuple(p) for p in arr])
        if ocean:
            nid, n_it, n_en, side_a, side_b = OCEANICHE[rid]
            regions = [first, last]
        else:
            nid = RINOMINA.get(rid, rid)
            n_it, n_en = NOMI[rid]
            if regions[0] != first:
                regions.insert(0, first)
            if last in regions:
                regions = regions[:regions.index(last) + 1]
            else:
                regions.append(last)
        # tappa di ogni punto (indice in `regions`): serve a spegnere la linea dopo una tappa interrotta
        stage = []
        cur = 0
        for px, py in arr:
            g = region_at(px, py)
            if 0 < g < sea_first and id_of[g] in regions:
                k = regions.index(id_of[g])
                if k >= cur:
                    cur = k
            stage.append(cur)
        if ocean:
            stage = [0] * (len(arr) // 2) + [1] * (len(arr) - len(arr) // 2)
        # pezzi dentro la mappa (la mappa non si ripete: il Pacifico si spezza sul bordo)
        tratti = []
        cur_pts, cur_st = [], []
        for i, (px, py) in enumerate(arr):
            shift = -w * np.floor(px / w)
            if cur_pts and i > 0:
                prev = arr[i - 1]
                pshift = -w * np.floor(prev[0] / w)
                if pshift != shift:
                    # punto di taglio sul bordo
                    edge = w if shift < pshift else 0.0
                    t = ((edge - pshift) - prev[0]) / (px - prev[0]) if px != prev[0] else 0.0
                    yb = prev[1] + (py - prev[1]) * t
                    cur_pts.append([edge, yb])
                    cur_st.append(stage[i - 1])
                    tratti.append({'punti': cur_pts, 'tappe': cur_st})
                    cur_pts, cur_st = [[w - edge, yb]], [stage[i]]
            cur_pts.append([px + shift, py])
            cur_st.append(stage[i])
        tratti.append({'punti': cur_pts, 'tappe': cur_st})
        for t in tratti:
            t['punti'] = [[round(float(a), 1), round(float(b), 1)] for a, b in t['punti']]
        apo = re.findall(r'(\d{4})\s*-\s*(\d{4})', r['apogeo'])
        entry = {
            'id': nid, 'nome': n_it, 'nome_en': n_en,
            'tipo': 'mare' if ocean else ('mista' if r['tipo'] == 'mista' else 'terra'),
            'da': 1000 if ocean else int(r['attiva_da']), 'a': 1700 if ocean else int(r['attiva_a']),
            'apogeo': [int(apo[0][0]), int(apo[0][1])] if apo and not ocean else [0, 0],
            'merci': r['merci'],
            'regioni': regions,
            'tratti': tratti,
        }
        if ocean:
            entry['contatto'] = [side_a, side_b]
        result.append(entry)
        print('%-24s %-5s %3d punti, %d tratti, %2d regioni: %s -> %s' % (nid, entry['tipo'], len(arr), len(tratti), len(regions), regions[0], regions[-1]))
    json.dump({'versione': 1, 'rotte': result}, open(dst, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3])
