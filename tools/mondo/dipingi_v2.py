"""Plancia del mondo v2 (ADR-204, proposta approvata da Federico l'11/12/2026): piu' dettagliata e piu' definita.

Uso:
  python3 dipingi_v2.py <geo> <mappa_mondo> <uscita> mondo            -> plancia.webp (12960x5396, come la bitmap)
  python3 dipingi_v2.py <geo> <mappa_mondo> <uscita> auror            -> plancia_auror.webp (con l'isola di Atlantide)
  python3 dipingi_v2.py <geo> <mappa_mondo> <uscita> atlantide [F]    -> ridipinge Atlantide in plancia_auror.webp e scrive
                                                                         plancia_dettaglio_auror.webp (F=4)
  python3 dipingi_v2.py <geo> <mappa_mondo> <uscita> dettaglio [F]    -> plancia_dettaglio.webp: Europa e Mediterraneo a F
                                                                          volte (3 se non detto) e dettaglio.cfg (finestra)
<geo>: SR_HR_r<riga>_w21600_c1.raw e NE1_HR_LC_r<riga>_w21600_c3.raw (righe della Natural Earth 10m raster SR_HR e
NE1_HR_LC, TIFF non compressi letti a strisce da raw.githubusercontent.com/nvkelso/natural-earth-raster con
tools/mondo/scarica_raster.py), ne_10m_rivers_lake_centerlines, ne_10m_rivers_europe, ne_10m_lakes, ne_10m_lakes_europe
(geojson di nvkelso/natural-earth-vector). Tutto pubblico dominio.
<mappa_mondo>: data/mappa_mondo (regioni.webp, regioni_auror.webp, mondo.json): le coste vengono dalla bitmap delle
regioni, cosi' coincidono con i confini del gioco.

Disegno (tavole «Medieval Quest · Segnalini e castelli moderni», tavola «Come e' fatta»):
- rilievo: l'ombreggiatura cartografica SR_HR (60 px per grado), piu' marcata sulle montagne, cime brune;
- colori: la copertura del suolo NE1_HR_LC riportata alla tavolozza pergamena (pianure, boschi, steppe, deserti, neve);
- coste: linea d'inchiostro sottile e quattro linee d'acqua parallele; laghi con la riva;
- fiumi: Natural Earth 10m (e il set europeo piu' fitto), spessore secondo l'importanza;
- boschi: alberelli dove il suolo e' bosco; carta con macchie larghe e grana fine.
"""
import glob
import json
import math
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import proiezione as P   # noqa: E402

Image.MAX_IMAGE_PIXELS = None

LUSH = np.array([172, 170, 124], np.float32)
FOREST = np.array([132, 140, 92], np.float32)
ARID = np.array([190, 168, 120], np.float32)
DESERT = np.array([214, 192, 142], np.float32)
SNOW = np.array([236, 234, 222], np.float32)
SEA_OPEN = np.array([134, 158, 160], np.float32)
SEA_COAST = np.array([114, 142, 146], np.float32)
SEA_LINE = np.array([90, 116, 120], np.float32)
INK = np.array([62, 52, 36], np.float32)
RIVER = np.array([84, 112, 118], np.float32)
FLAT = 206.0                   # valore della pianura in SR_HR
## Finestra del dettaglio: Europa, Mediterraneo e Vicino Oriente (gradi)
DETAIL_LON = (-15.0, 50.0)
DETAIL_LAT = (64.0, 28.0)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Sources:
    def __init__(self, geo, mappa, auror):
        def raw(prefix, ch):
            f = sorted(glob.glob(os.path.join(geo, prefix + '_r*_w21600_c%d.raw' % ch)), key=os.path.getsize)[-1]
            row0 = int(os.path.basename(f).split('_r')[1].split('_')[0])
            a = np.fromfile(f, np.uint8)
            return (a.reshape(-1, 21600, ch) if ch > 1 else a.reshape(-1, 21600)), row0
        self.sr, self.sr_row0 = raw('SR_HR', 1)
        self.lc, self.lc_row0 = raw('NE1_HR_LC', 3)
        rg = np.asarray(Image.open(os.path.join(mappa, 'regioni_auror.webp' if auror else 'regioni.webp')).convert('RGB')).astype(np.int32)
        sea_first = json.load(open(os.path.join(mappa, 'mondo.json'))).get('sea_first', 1024)
        idx = rg[..., 0] + 256 * rg[..., 1]
        self.land = ((idx > 0) & (idx < sea_first)).astype(np.float32)
        self.H, self.W = self.land.shape
        self.auror = auror
        self.lakes = []
        for path in ('ne_10m_lakes.geojson', 'ne_10m_lakes_europe.geojson'):
            for f in json.load(open(os.path.join(geo, path)))['features']:
                g = f['geometry']
                if g is None:
                    continue
                for poly in (g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]):
                    self.lakes.append([np.asarray(r, float) for r in poly])
        self.rivers = []
        for path in ('ne_10m_rivers_lake_centerlines.geojson', 'ne_10m_rivers_europe.geojson'):
            for f in json.load(open(os.path.join(geo, path)))['features']:
                g = f['geometry']
                if g is None:
                    continue
                rank = f['properties'].get('scalerank', f['properties'].get('ScaleRank', 8)) or 8
                w = 1.7 if rank <= 3 else 1.25 if rank <= 6 else 0.85 if rank <= 9 else 0.6
                for line in (g['coordinates'] if g['type'] == 'MultiLineString' else [g['coordinates']]):
                    self.rivers.append((w, np.asarray(line, float)))
        if auror:
            import atlantide as A
            self.A = A
            for pts in A.rivers():
                self.rivers.append(('atl', np.asarray(pts, float)))


def remap_ll(src, row0, lat, lon):
    fx = ((lon + 180.0) % 360.0) * 60.0 - 0.5
    fy = (90.0 - lat) * 60.0 - 0.5 - row0
    return cv2.remap(src, fx.astype(np.float32), fy.astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)


def render(S, F, x0, y0, x1, y1, seed=0):
    """Finestra [x0,x1) x [y0,y1) in pixel della bitmap, F pixel per pixel della bitmap. Restituisce un array RGB uint8."""
    W, H = int(round((x1 - x0) * F)), int(round((y1 - y0) * F))
    xs = x0 + (np.arange(W) + 0.5) / F
    ys = y0 + (np.arange(H) + 0.5) / F
    X, Y = np.meshgrid(xs, ys)
    lat, lon = P.to_latlon(X, Y)
    # terra della bitmap con il bordo levigato
    pad = 24
    ya, yb = max(0, int(y0) - pad), min(S.H, int(math.ceil(y1)) + pad)
    xa, xb = int(x0) - pad, int(math.ceil(x1)) + pad
    cols = np.arange(xa, xb) % S.W
    sub = S.land[ya:yb][:, cols]
    lf = cv2.GaussianBlur(sub, (0, 0), 0.75)
    lv = cv2.remap(lf, (X - xa - 0.5).astype(np.float32), (Y - ya - 0.5).astype(np.float32), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    sdf = (lv - 0.5) * 2.2
    landF = (lv > 0.5).astype(np.uint8)
    dsea = cv2.distanceTransform(1 - landF, cv2.DIST_L2, 5) / F
    dland = cv2.distanceTransform(landF, cv2.DIST_L2, 5) / F
    # laghi e fiumi a 2F, poi ridotti
    S2 = 2
    lon0, lon1 = lon.min() - 0.5, lon.max() + 0.5
    lat0, lat1 = lat.min() - 0.5, lat.max() + 0.5

    def to_img(ll):
        px, py = P.to_px(ll[:, 1], ll[:, 0])
        px = np.where(px - x0 < -P.WIDTH / 2, px + P.WIDTH, px)
        return list(zip(((px - x0) * F * S2).tolist(), ((py - y0) * F * S2).tolist()))

    def inside(ll):
        return ll[:, 0].max() > lon0 and ll[:, 0].min() < lon1 and ll[:, 1].max() > lat0 and ll[:, 1].min() < lat1

    lake = Image.new('L', (W * S2, H * S2), 0)
    ld = ImageDraw.Draw(lake)
    for poly in S.lakes:
        if not inside(poly[0]):
            continue
        ld.polygon(to_img(poly[0]), fill=255)
        for hole in poly[1:]:
            ld.polygon(to_img(hole), fill=0)
    riv = Image.new('L', (W * S2, H * S2), 0)
    rd = ImageDraw.Draw(riv)
    for w, line in S.rivers:
        if isinstance(w, str):   # fiumi di Atlantide: gia' in pixel della bitmap
            pts = list(zip(((line[:, 0] - x0) * F * S2).tolist(), ((line[:, 1] - y0) * F * S2).tolist()))
            rd.line(pts, fill=255, width=max(1, int(round(1.25 * F * S2))), joint='curve')
            continue
        if not inside(line):
            continue
        rd.line(to_img(line), fill=255, width=max(1, int(round(w * F * S2))), joint='curve')
    lake = np.asarray(lake.resize((W, H), Image.BOX), np.float32) / 255.0
    riv = np.asarray(riv.resize((W, H), Image.BOX), np.float32) / 255.0
    sr = remap_ll(S.sr, S.sr_row0, lat, lon).astype(np.float32)
    lc = remap_ll(S.lc, S.lc_row0, lat, lon).astype(np.float32)
    shade = sr / FLAT
    r, g, b = lc[..., 0], lc[..., 1], lc[..., 2]
    bright = (r + g + b) / 3
    nodata = (bright > 238) & (np.abs(r - b) < 10)
    isl = None
    if S.auror:
        A = S.A
        isl = A.land(X, Y)
        fo = None
        if isl.any():
            # Atlantide: rilievo procedurale ombreggiato come SR_HR, boschi della sua maschera, anelli e canale d'acqua
            # 11/12/2026: rilievo frattale (catena a nord, colline), ombreggiato come SR_HR con la stessa luce da nord-ovest
            rel = cv2.GaussianBlur(A.relief(X, Y).astype(np.float32), (0, 0), 0.7 * F)
            gy, gx = np.gradient(rel * 20.0 * F)   # pendenza per pixel della bitmap: stessa ombra a ogni risoluzione
            nx, ny, nz = -gx, -gy, np.ones_like(gx)
            hs = (nx * -0.6 + ny * -0.6 + nz * 0.53) / np.sqrt(nx * nx + ny * ny + nz * nz)
            shade = np.where(isl, np.clip(1.0 + (hs - 0.53) * 1.05, 0.62, 1.28), shade)
            sr = np.where(isl, FLAT * shade, sr)
            fo = A.forest(X, Y).astype(np.float32)
            dr = A.dry(X, Y).astype(np.float32)
            r = np.where(isl, 132 + 50 * dr, r); g = np.where(isl, 158 + 22 * dr, g); b = np.where(isl, 100 + 20 * dr, b)
            bright = (r + g + b) / 3
            nodata = nodata & ~isl
            lake = np.maximum(lake, A.water_soft(X, Y, F) * isl)
    green = g - (r + b) / 2
    forest = smooth(4, 16, green) * smooth(215, 170, bright) * (~nodata)
    forest = cv2.GaussianBlur(forest.astype(np.float32), (0, 0), 1.6 * F)
    if isl is not None and isl.any():
        forest = np.where(isl, fo, forest)
    arid = smooth(8, 26, r - b) * smooth(180, 215, bright) * (1 - forest) * (~nodata)
    if isl is not None and isl.any():
        arid = np.where(isl, dr * 0.7 * (1 - forest), arid)
    snow = smooth(225, 240, bright) * smooth(12, 4, np.abs(r - b)) * (~nodata) * smooth(0.0, 0.25, 1.15 - shade + (sr < 150))
    snow = np.maximum(snow, smooth(64, 72, np.abs(lat)) * 0.6 * (~nodata))
    col = LUSH[None, None] * np.ones((H, W, 1), np.float32)
    col += (FOREST - col) * (forest * 0.55)[..., None]
    col += (ARID - col) * (arid * 0.8)[..., None]
    col += (DESERT - col) * (arid * smooth(200, 225, bright) * 0.6)[..., None]
    col += (SNOW - col) * (snow * 0.8)[..., None]
    rough = cv2.GaussianBlur(np.abs(shade - 1.0).astype(np.float32), (0, 0), 3 * F)
    mount = smooth(0.06, 0.22, rough)
    k = 0.55 + 0.45 * mount
    col *= (1 + (shade - 1) * 1.25 * k)[..., None]
    col += (np.array([150, 126, 92], np.float32) - col) * (mount * 0.22)[..., None]
    # carta: rumore legato alle coordinate della bitmap (continuo tra i tasselli)
    stains = paper_noise(X, Y, (180.0, 50.0, 14.0), (0.5, 0.3, 0.2), 7)
    rng = np.random.default_rng(seed)
    grain = rng.normal(0, 1, (H, W)).astype(np.float32)
    col *= (0.93 + 0.12 * stains)[..., None]
    col += (grain * 2.0)[..., None]
    water = np.maximum(np.clip(0.5 - sdf * F, 0, 1), lake)
    sea = SEA_COAST + (SEA_OPEN - SEA_COAST) * smooth(1.0, 14.0, dsea)[..., None]
    sea *= (0.96 + 0.07 * stains)[..., None]
    sea += (grain * 1.5)[..., None]
    lines = np.zeros((H, W), np.float32)
    for dd, a in ((2.2, 0.55), (4.6, 0.38), (7.4, 0.24), (10.8, 0.13)):
        lines = np.maximum(lines, a * np.clip(1 - np.abs(dsea - dd) * F / 0.75, 0, 1))
    sea += (SEA_LINE - sea) * lines[..., None]
    lake_col = SEA_COAST * 0.97
    col = col * (1 - water[..., None]) + np.where(lake[..., None] > 0.5, lake_col, sea) * water[..., None]
    ink = np.clip(1 - np.abs(sdf) * F / 0.85, 0, 1)
    lk = cv2.GaussianBlur(lake, (0, 0), 0.6)
    ink = np.maximum(ink, np.clip(1 - np.abs(lk - 0.5) * 3.2, 0, 1) * 0.8)
    col += (INK - col) * (ink * 0.85)[..., None]
    rv = riv * (1 - water)
    col += (RIVER - col) * (rv * 0.85)[..., None]
    lum = col.mean(axis=2, keepdims=True)
    col = col * 0.7 + lum * np.array([1.04, 1.0, 0.86], np.float32) * 0.3
    img = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8))
    img = trees(img, smooth(0.32, 0.62, forest) * (1 - water) * (1 - rv) * smooth(1.0, 3.0, dland), F, mount, X, Y)
    return np.asarray(img)


def paper_noise(X, Y, cells, weights, seed):
    out = np.zeros(X.shape, np.float32)
    for k, (c, w) in enumerate(zip(cells, weights)):
        gx, gy = X / c, Y / c
        ix, iy = np.floor(gx).astype(np.int64), np.floor(gy).astype(np.int64)
        fx, fy = (gx - ix).astype(np.float32), (gy - iy).astype(np.float32)
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        nw = max(1, int(round(P.WIDTH / c)))

        def h(a, b):
            v = ((a % nw) * 374761393 + b * 668265263 + (seed + k * 7) * 2147483647) & 0xFFFFFFFF
            v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
            return ((v ^ (v >> 16)) & 0xFFFF).astype(np.float32) / 65535.0
        a, b_, c_, d = h(ix, iy), h(ix + 1, iy), h(ix, iy + 1), h(ix + 1, iy + 1)
        out += w * ((a + (b_ - a) * fx) * (1 - fy) + (c_ + (d - c_) * fx) * fy)
    return out


def make_tree(px, canopy, dark, light):
    s = 4
    Wt, Ht = px * s, int(px * 1.25) * s
    im = Image.new('RGBA', (Wt, Ht), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = Wt / 2
    u = Wt / 9.0
    d.ellipse([cx - 1.5 * u, Ht - 4.2 * u, cx + 4.2 * u, Ht - 0.6 * u], fill=dark + (90,))
    d.rectangle([cx - 0.45 * u, Ht - 3.6 * u, cx + 0.45 * u, Ht - 0.8 * u], fill=(66, 50, 32, 255))
    d.ellipse([cx - 3.3 * u, 0.6 * u, cx + 3.3 * u, Ht - 2.8 * u], fill=canopy + (255,), outline=dark + (255,), width=int(0.7 * u))
    d.ellipse([cx - 2.3 * u, 1.4 * u, cx + 0.2 * u, Ht - 6.0 * u], fill=light + (200,))
    return im.resize((Wt // s, Ht // s), Image.LANCZOS)


def trees(img, fmask, F, mount, X, Y):
    """Alberelli su una griglia legata alle coordinate della bitmap (stessi alberi nei tasselli vicini)."""
    W, H = img.size
    px = max(5, int(round(4.6 * F)))
    sp = 3.7                                   # passo in pixel della bitmap
    T = [make_tree(px, (112, 124, 74), (62, 68, 40), (150, 158, 100)),
         make_tree(px, (104, 118, 70), (58, 64, 38), (142, 152, 96)),
         make_tree(max(4, int(px * 0.85)), (120, 128, 80), (64, 70, 42), (156, 162, 108))]
    xw0, yw0 = X[0, 0] - 0.5 / F, Y[0, 0] - 0.5 / F
    xw1, yw1 = xw0 + W / F, yw0 + H / F
    jy = np.arange(math.floor(yw0 / (sp * 0.8)) - 1, math.ceil(yw1 / (sp * 0.8)) + 2)
    jx = np.arange(math.floor(xw0 / sp) - 1, math.ceil(xw1 / sp) + 2)
    GX, GY = np.meshgrid(jx, jy)
    hsh = (GX.astype(np.int64) * 73856093 ^ GY.astype(np.int64) * 19349663) & 0xFFFFFF
    r1 = (hsh % 1000) / 1000.0
    r2 = ((hsh // 1000) % 1000) / 1000.0
    r3 = ((hsh // 7) % 997) / 997.0
    wx = (GX + 0.5 * (GY % 2) + (r1 - 0.5) * 0.7) * sp
    wy = (GY + (r2 - 0.5) * 0.6) * sp * 0.8
    ix = ((wx - xw0) * F).astype(int)
    iy = ((wy - yw0) * F).astype(int)
    ok = (ix >= 0) & (ix < W) & (iy >= 0) & (iy < H)
    sel = np.zeros_like(ok)
    sel[ok] = r3[ok] < fmask[iy[ok], ix[ok]] * 0.55 - mount[iy[ok], ix[ok]] * 0.5
    order = np.argsort(wy[sel], kind='stable')
    px_, py_ = (wx[sel] - xw0)[order] * F, (wy[sel] - yw0)[order] * F
    kinds = (hsh[sel][order] % 3)
    for x, y, kk in zip(px_, py_, kinds):
        t = T[kk]
        img.paste(t, (int(x - t.width / 2), int(y - t.height + 1)), t)
    return img


def world(S, out_path, tile=1350):
    W, H = S.W, S.H
    result = np.zeros((H, W, 3), np.uint8)
    n = 0
    for y0 in range(0, H, tile):
        for x0 in range(0, W, tile):
            x1, y1 = min(W, x0 + tile), min(H, y0 + tile)
            m = 12   # margine: alberi e linee d'acqua senza giunture
            a = render(S, 1, x0 - m, y0 - m, x1 + m, y1 + m, seed=n)
            result[y0:y1, x0:x1] = a[m:m + (y1 - y0), m:m + (x1 - x0)]
            n += 1
            print('tassello', n, flush=True)
    Image.fromarray(result).save(out_path, 'WEBP', quality=90, method=6)


def detail_window():
    x0, y0 = P.to_px(DETAIL_LAT[0], DETAIL_LON[0])
    x1, y1 = P.to_px(DETAIL_LAT[1], DETAIL_LON[1])
    return float(np.floor(x0)), float(np.floor(y0)), float(np.ceil(x1)), float(np.ceil(y1))


def detail(S, out_dir, F):
    x0, y0, x1, y1 = detail_window()
    W, H = int((x1 - x0) * F), int((y1 - y0) * F)
    result = np.zeros((H, W, 3), np.uint8)
    tile = 450
    n = 0
    for ty in np.arange(y0, y1, tile):
        for tx in np.arange(x0, x1, tile):
            bx1, by1 = min(x1, tx + tile), min(y1, ty + tile)
            m = 8
            a = render(S, F, tx - m, ty - m, bx1 + m, by1 + m, seed=1000 + n)
            ox, oy = int(round((tx - x0) * F)), int(round((ty - y0) * F))
            w, h = int(round((bx1 - tx) * F)), int(round((by1 - ty) * F))
            w, h = min(w, W - ox), min(h, H - oy)
            result[oy:oy + h, ox:ox + w] = a[int(m * F):int(m * F) + h, int(m * F):int(m * F) + w]
            n += 1
            print('tassello', n, flush=True)
    Image.fromarray(result).save(os.path.join(out_dir, 'plancia_dettaglio.webp'), 'WEBP', quality=88, method=6)
    open(os.path.join(out_dir, 'dettaglio.cfg'), 'w', encoding='utf-8').write(
        '; Plancia di dettaglio (ADR-204): finestra in pixel della bitmap delle regioni, scritta da tools/mondo/dipingi_v2.py\n'
        '[dettaglio]\nfile="plancia_dettaglio.webp"\nfinestra=Rect2(%d, %d, %d, %d)\nfattore=%s\n' % (x0, y0, x1 - x0, y1 - y0, F))


ATL_HALF = (280, 215)   # mezza finestra di Atlantide (pixel della bitmap) per la plancia di dettaglio degli Auror


def atlantis(S, out_dir, F=4.0):
    """Atlantide (11/12/2026): ridipinge l'isola nella plancia_auror.webp gia' fatta (bordo sfumato di 16 px) e scrive
    plancia_dettaglio_auror.webp a F pixel per pixel della bitmap, con la sezione [dettaglio_auror] di dettaglio.cfg."""
    A = S.A
    cx, cy = A.center_px()
    x0, y0 = float(np.floor(cx - ATL_HALF[0])), float(np.floor(cy - ATL_HALF[1]))
    x1, y1 = x0 + 2 * ATL_HALF[0], y0 + 2 * ATL_HALF[1]
    m = 12
    a = render(S, 1, x0 - m, y0 - m, x1 + m, y1 + m, seed=77)[m:-m, m:-m].astype(np.float32)
    Image.MAX_IMAGE_PIXELS = None
    path = os.path.join(out_dir, 'plancia_auror.webp')
    pl = np.asarray(Image.open(path).convert('RGB')).copy()
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)).astype(np.float32)
    al = np.clip(edge / 16.0, 0, 1)[..., None]
    X0, Y0 = int(x0), int(y0)
    sub = pl[Y0:Y0 + h, X0:X0 + w].astype(np.float32)
    pl[Y0:Y0 + h, X0:X0 + w] = np.clip(sub * (1 - al) + a * al, 0, 255).astype(np.uint8)
    Image.fromarray(pl).save(path, 'WEBP', quality=90, method=6)
    W, H = int((x1 - x0) * F), int((y1 - y0) * F)
    res = np.zeros((H, W, 3), np.uint8)
    tile, n = 140, 0
    for ty in np.arange(y0, y1, tile):
        for tx in np.arange(x0, x1, tile):
            bx1, by1 = min(x1, tx + tile), min(y1, ty + tile)
            mm = 8
            t = render(S, F, tx - mm, ty - mm, bx1 + mm, by1 + mm, seed=2000 + n)
            ox, oy = int(round((tx - x0) * F)), int(round((ty - y0) * F))
            ww, hh = int(round((bx1 - tx) * F)), int(round((by1 - ty) * F))
            ww, hh = min(ww, W - ox), min(hh, H - oy)
            res[oy:oy + hh, ox:ox + ww] = t[int(mm * F):int(mm * F) + hh, int(mm * F):int(mm * F) + ww]
            n += 1
    Image.fromarray(res).save(os.path.join(out_dir, 'plancia_dettaglio_auror.webp'), 'WEBP', quality=88, method=6)
    print('[dettaglio_auror]\nfile="plancia_dettaglio_auror.webp"\nfinestra=Rect2(%d, %d, %d, %d)\nfattore=%s' % (x0, y0, x1 - x0, y1 - y0, F))


if __name__ == '__main__':
    geo, mappa, out, mode = sys.argv[1:5]
    os.makedirs(out, exist_ok=True)
    if mode == 'atlantide':   # dopo «auror»: isola ridipinta e plancia di dettaglio di Atlantide
        atlantis(Sources(geo, mappa, True), out, float(sys.argv[5]) if len(sys.argv) > 5 else 4.0)
    elif mode == 'dettaglio':
        detail(Sources(geo, mappa, False), out, float(sys.argv[5]) if len(sys.argv) > 5 else 3.0)
    else:
        world(Sources(geo, mappa, mode == 'auror'), os.path.join(out, 'plancia_auror.webp' if mode == 'auror' else 'plancia.webp'))
