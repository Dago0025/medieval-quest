"""Isola di Atlantide al centro dell'Atlantico (ADR-078): esiste solo nella modalita' Auror.

Forma procedurale nelle coordinate della bitmap: un'isola irregolare con cinque territori, Atlantide al centro (con
gli anelli d'acqua del mito di Platone attorno alla citta') e quattro territori attorno, dai re gemelli del Crizia.
"""
import math

import numpy as np

import proiezione as P

CENTER_LATLON = (35.0, -40.0)
SCALE = 1.3                       # ingrandimento lineare chiesto da Federico (2026-11-16: «almeno il 30%»)
RX, RY = 150.0 * SCALE, 112.0 * SCALE   # semiassi in pixel
CORE_R = 46.0 * SCALE             # raggio del territorio centrale
RINGS = tuple(r * SCALE for r in (13.0, 23.0, 33.0))   # anelli d'acqua attorno alla citta' (raggi in pixel)
RING_W = 2.2 * SCALE
HALF_BOX = (int(300 * SCALE), int(230 * SCALE))         # mezza finestra di lavoro attorno al centro (x, y)

# territori: id, nome it, nome en, angolo centrale del settore (gradi, 0 = est, senso orario sullo schermo)
TERRITORIES = [
    ('ID_ATLANTIS', 'Atlantide', 'Atlantis', None),
    ('ID_GADEIRA', 'Gadira', 'Gadeira', 315.0),      # nord-est: Gadiro, gemello di Atlante
    ('ID_AMPHERIA', 'Amferia', 'Ampheria', 45.0),    # sud-est
    ('ID_MNESEIA', 'Mnesea', 'Mneseia', 135.0),      # sud-ovest
    ('ID_DIAPREPIA', 'Diaprepia', 'Diaprepia', 225.0),  # nord-ovest
]


def center_px():
    x, y = P.to_px(*CENTER_LATLON)
    return float(x), float(y)


def _radius(theta):
    return (1.0 + 0.16 * np.sin(3 * theta + 1.1) + 0.09 * np.sin(5 * theta + 2.3)
            + 0.05 * np.sin(9 * theta + 0.4) + 0.025 * np.sin(17 * theta + 1.7))


def polar(X, Y):
    cx, cy = center_px()
    dx = (X - cx) / RX
    dy = (Y - cy) / RY
    return np.hypot(dx, dy), np.arctan2(dy, dx), np.hypot(X - cx, Y - cy)


COAST_AMP = (0.20, 0.07)   # costa frastagliata (11/12/2026): rumore frattale a due scale sul bordo dell'isola


def coast(X, Y):
    """Distanza (in raggi) dalla costa, positiva dentro l'isola. Dall'11/12/2026 (Federico: «costa meno regolare») il
    contorno armonico riceve un rumore frattale a due scale: golfi, promontori e insenature."""
    rho, theta, d = polar(X, Y)
    big = fbm(X, Y, 42.0 * SCALE, 4, 601) - 0.5
    small = fbm(X, Y, 11.0 * SCALE, 3, 613) - 0.5
    keep = np.clip((d - CORE_R * 1.4) / (CORE_R * 0.6), 0, 1)   # il disco della citta' resta intero
    return _radius(theta) - rho + keep * (COAST_AMP[0] * 2 * big + COAST_AMP[1] * 2 * small)


def land(X, Y):
    return coast(X, Y) >= 0


def land_grid(X, Y):
    """Terra dell'isola su una griglia di pixel, senza isolotti sotto i 30 pixel e senza laghetti chiusi."""
    from scipy import ndimage
    m = land(X, Y)
    comp, n = ndimage.label(m)
    if n > 1:
        sizes = np.bincount(comp.ravel())
        sizes[0] = 0
        main = int(np.argmax(sizes))
        m = (comp == main) | np.isin(comp, np.nonzero(sizes >= 30)[0])
    return ndimage.binary_fill_holes(m)


def rings(X, Y):
    """Anelli d'acqua (canali) del territorio centrale: acqua dipinta, regione Atlantide."""
    _, _, d = polar(X, Y)
    m = np.zeros(np.shape(X), bool)
    for r in RINGS:
        m |= np.abs(d - r) <= RING_W / 2
    return m


# Fiumi inventati che fanno da confine tra i territori esterni (29/11/2026, richiesta di Federico: «confini migliori anche
# su Atlantide, ma li' ovviamente inventa»): partono dall'anello del territorio centrale verso est, ovest e nord e scendono
# al mare con anse irregolari; a sud il confine resta il canale della citta'. Prima i confini erano settori di 90 gradi
# appena ondulati.
RIVER_ANGLES = (0.0, 180.0, 270.0)     # est, ovest, nord (gradi, 0 = est, senso orario sullo schermo)
RIVER_SEED = 12           # scelto tra i semi che dividono la terra in quattro parti quasi uguali


def rivers():
    """Le tre polilinee dei fiumi (coordinate della bitmap, dal centro verso il mare), sempre uguali."""
    cx, cy = center_px()
    rng = np.random.default_rng(RIVER_SEED)
    out = []
    for base in RIVER_ANGLES:
        a0 = math.radians(base + rng.uniform(-8.0, 8.0))
        ph = rng.uniform(0.0, 2 * math.pi, 4)
        r0 = CORE_R * 0.85     # parte dentro il disco centrale: nessuno spiraglio tra fiume e anello
        x, y = cx + r0 * math.cos(a0), cy + r0 * math.sin(a0)
        pts = [(x, y)]
        s = 0.0
        while True:
            dx, dy = x - cx, y - cy
            radial = math.atan2(dy, dx)
            # anse a piu' scale, e un richiamo che tiene il fiume entro una trentina di gradi dalla sua direzione
            dev = (math.radians(32.0) * math.sin(s / (24.0 * SCALE) + ph[0])
                   + math.radians(20.0) * math.sin(s / (9.0 * SCALE) + ph[1])
                   + math.radians(9.0) * math.sin(s / (3.7 * SCALE) + ph[2]))
            drift = math.atan2(math.sin(radial - a0), math.cos(radial - a0))
            heading = radial + dev - 2.4 * drift
            x += math.cos(heading)
            y += math.sin(heading)
            s += 1.0
            pts.append((x, y))
            if not bool(land(np.array([x]), np.array([y]))[0]):
                for _ in range(6):          # un poco oltre la costa, cosi' la foce taglia tutta la terra
                    x += math.cos(heading)
                    y += math.sin(heading)
                    pts.append((x, y))
                break
            if s > 900:
                break
        out.append(np.array(pts))
    return out


def _canal(X, Y):
    cx, cy = center_px()
    return (np.abs(X - cx) <= 3.0 * SCALE) & (Y > cy)


def territory(X, Y):
    """Indice del territorio (0..4, -1 fuori dall'isola) su una griglia regolare X, Y (centri dei pixel, da np.mgrid):
    il territorio centrale e' il disco attorno alla citta'; gli altri quattro sono i tratti di terra tra i fiumi e il canale."""
    from PIL import Image, ImageDraw
    from scipy import ndimage
    rho, theta, d = polar(X, Y)
    inside = land_grid(X, Y)
    core = d <= CORE_R * (1 + 0.06 * np.sin(5 * theta))
    x0, y0 = float(X[0, 0]) - 0.5, float(Y[0, 0]) - 0.5
    h, w = X.shape
    img = Image.new('L', (w, h), 0)
    draw = ImageDraw.Draw(img)
    for line in rivers():
        draw.line([(px - x0, py - y0) for px, py in line], fill=255, width=2)
    wall = (np.asarray(img) > 0) | _canal(X, Y)
    outer = inside & ~core
    comp, n = ndimage.label(outer & ~wall)
    sizes = np.bincount(comp.ravel())
    sizes[0] = 0
    t = np.full((h, w), -1, np.int64)
    # settore della direzione media di ogni pezzo: 0-90 sud-est AMPHERIA (2), 90-180 sud-ovest MNESEIA (3),
    # 180-270 nord-ovest DIAPREPIA (4), 270-360 nord-est GADEIRA (1); i pezzi minuscoli vanno al vicino
    lut = np.array([2, 3, 4, 1])
    cx, cy = center_px()
    for k in range(1, n + 1):
        if sizes[k] < 40:
            continue
        ys, xs = np.nonzero(comp == k)
        ang = math.degrees(math.atan2(float((Y[ys, xs] - cy).mean()), float((X[ys, xs] - cx).mean()))) % 360.0
        t[comp == k] = lut[int(ang // 90.0)]
    rest = outer & (t < 0)
    if rest.any():
        idx = ndimage.distance_transform_edt(~(t >= 1), return_distances=False, return_indices=True)
        t[rest] = t[idx[0][rest], idx[1][rest]]
    t[core & inside] = 0
    return np.where(inside, t, -1)


def _hash(i, j, seed):
    h = (i.astype(np.int64) * 374761393 + j.astype(np.int64) * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def vnoise(X, Y, scale, seed):
    """Rumore a valori (0..1) legato alle coordinate della bitmap: uguale in ogni tassello e a ogni risoluzione."""
    u, v = np.asarray(X) / scale, np.asarray(Y) / scale
    i, j = np.floor(u), np.floor(v)
    fu, fv = u - i, v - j
    fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
    a, b = _hash(i, j, seed), _hash(i + 1, j, seed)
    c, d = _hash(i, j + 1, seed), _hash(i + 1, j + 1, seed)
    return (a + (b - a) * fu) + ((c + (d - c) * fu) - (a + (b - a) * fu)) * fv


def fbm(X, Y, scale, octaves, seed, gain=0.5, ridged=False):
    tot, amp, norm = 0.0, 1.0, 0.0
    X, Y = np.asarray(X, float), np.asarray(Y, float)
    for o in range(octaves):
        ca, sa = math.cos(0.9 * o + 0.3), math.sin(0.9 * o + 0.3)   # ottave ruotate: niente griglia visibile
        n = vnoise(X * ca - Y * sa + 97.0 * o, X * sa + Y * ca - 53.0 * o, scale / (2.0 ** o), seed + 17 * o)
        if ridged:
            n = 1.0 - np.abs(2.0 * n - 1.0)
            n = n * n
        tot = tot + amp * n
        norm += amp
        amp *= gain
    return tot / norm


def _inland(X, Y):
    rho, theta, d = polar(X, Y)
    return rho, theta, d, np.clip(coast(X, Y) / 0.32, 0, 1)


def relief(X, Y):
    """Rilievo (0..1), 11/12/2026 piu' realistico: catena montuosa a rumore «ridged» che cinge la pianura a nord e a
    ovest (Crizia: monti a riparo dai venti del nord), colline a frattale, la pianura della citta' quasi piatta e il colle
    sacro al centro."""
    rho, theta, d, inland = _inland(X, Y)
    inside = inland > 0
    k = SCALE
    ridge = fbm(X, Y, 60.0 * k, 6, 101, 0.52, ridged=True)
    warp = fbm(X + 31.0, Y - 17.0, 90.0 * k, 3, 211)
    # fascia montuosa: piu' alta a nord (theta ~ -90 gradi) e nord-ovest, piu' bassa a sud
    north = 0.5 + 0.5 * np.cos(theta + math.pi / 2 + 0.35)
    band = np.exp(-((rho - 0.62 - 0.12 * (warp - 0.5)) / 0.23) ** 2)
    mountains = band * (0.25 + 0.75 * north) * ridge ** 1.6 * 0.95
    hills = 0.16 * fbm(X, Y, 28.0 * k, 5, 307) * (0.4 + 0.6 * north)
    plain = np.clip((d - CORE_R * 1.05) / (CORE_R * 0.5), 0, 1)   # pianura attorno alla citta'
    peak = 0.22 * np.exp(-(d / (6.5 * k)) ** 2)
    rel = (mountains + hills * plain) * inland ** 0.7 * plain + peak
    return np.where(inside, rel, 0.0)


def forest(X, Y):
    """Densita' dei boschi (0..1), 11/12/2026: macchie a frattale nelle pianure e sui fianchi dei monti, non sulle creste
    piu' alte ne' nella pianura della citta'; piu' fitti a nord (piu' umido)."""
    rho, theta, d, inland = _inland(X, Y)
    k = SCALE
    n = fbm(X, Y, 34.0 * k, 5, 401)
    north = 0.5 + 0.5 * np.cos(theta + math.pi / 2 + 0.35)
    thr = 0.56 - 0.12 * north
    rel = relief(X, Y)
    f = np.clip((n - thr) / 0.08, 0, 1) * np.clip((0.62 - rel) / 0.2, 0, 1)
    f *= np.clip((d - CORE_R * 1.15) / (6.0 * k), 0, 1) * np.clip(inland / 0.25, 0, 1)
    return np.where(inland > 0, f, 0.0)


def dry(X, Y):
    """Prati secchi e campi d'ocra (0..1): piu' a sud e sulle colline basse."""
    rho, theta, d, inland = _inland(X, Y)
    south = 0.5 - 0.5 * np.cos(theta + math.pi / 2 + 0.35)
    n = fbm(X + 500.0, Y, 26.0 * SCALE, 4, 509)
    return np.clip((n - 0.62 + 0.25 * south) / 0.12, 0, 1) * (inland > 0)


def water_soft(X, Y, F):
    """Anelli e canale con il bordo sfumato su un pixel d'uscita (a F pixel per pixel della bitmap): niente scalini."""
    cx, cy = center_px()
    _, _, d = polar(X, Y)
    m = np.zeros(np.shape(X), np.float32)
    for r in RINGS:
        m = np.maximum(m, np.clip(0.5 - (np.abs(d - r) - RING_W / 2) * F, 0, 1))
    canal = np.clip(0.5 - (np.abs(X - cx) - 3.0 * SCALE) * F, 0, 1) * np.clip(0.5 + (Y - cy) * F, 0, 1)
    return np.maximum(m, canal)
