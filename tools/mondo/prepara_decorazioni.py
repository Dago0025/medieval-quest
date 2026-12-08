"""Decorazioni tardo medievali della mappa del mondo (richiesta di Federico del 04/12/2026: «abbellisci la mappa di gioco
con rose dei venti e decorazioni tipiche delle mappe tardo medievali»).

Legge le immagini scelte, generate con AI Playground (Pro 3 Image, oggetto isolato su fondo nero; prompt in
`AI-Playground/media/decorazioni_mappa/PROMPT_DECORAZIONI.md`), toglie il fondo nero e le scrive ritagliate in
`assets/rifatti/mappa/decorazioni/<nome>.webp` (senza perdita) (lato lungo al massimo MAX_SIDE).

Le rose dei venti hanno raggi meta' oro e meta' neri: il nero non si distingue dal fondo, quindi la sagoma si completa per
simmetria (riflessioni sui due assi e sulle due diagonali, solo entro la punta dei raggi: giglio a nord e croce a est
restano soli).

Rose: giglio a nord, croce a est o a ovest; la punta sud deve essere libera da ornamenti.

uso: python tools/mondo/prepara_decorazioni.py <cartella decorazioni_mappa> [--progetto <radice>]
"""
import argparse
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

# nome nel gioco -> (file sorgente, rosa dei venti)
# rosa dei venti: disegno al tratto nero su bianco scelto da Federico (04/12/2026, «cambia approccio e usa questa come rosa
# dei venti da sovrapporre con degli effetti per renderla idonea alla mappa»), reso come inchiostro seppia su una pezza chiara
ROSA_TRATTO = ("rosa_grande", "rosa_tratto.webp")
INCHIOSTRO = (62, 41, 24)
PERGAMENA = (236, 224, 192)
SCELTE = {
    "cocca": ("N1_v3.png", False),
    "caravella": ("N2_v1.png", False),
    "serpente": ("M1_v2.png", False),
    "balena": ("M2_v1.png", False),
    "cartiglio": ("C1_v1.png", False),
}
BLACK = 34          # soglia del fondo nero
MAX_SIDE = 1024


def background_mask(rgb):
    """255 = figura, 0 = fondo nero raggiungibile dai bordi."""
    a = np.asarray(rgb, dtype=np.uint8)
    solid = Image.fromarray(np.where(a.max(axis=2) > BLACK, 255, 0).astype(np.uint8), "L").copy()
    w, h = solid.size
    seeds = [(x, y) for x in range(0, w, 8) for y in (0, h - 1)] + [(x, y) for y in range(0, h, 8) for x in (0, w - 1)]
    for seed in seeds:
        if solid.getpixel(seed) == 0:
            ImageDraw.floodfill(solid, seed, 128)
    return np.where(np.asarray(solid) == 128, 0, 255).astype(np.uint8)


def rose_mask(mask):
    """Completa le meta' nere dei raggi riflettendo la sagoma sugli assi e sulle diagonali, attorno al centro della rosa."""
    h, w = mask.shape
    ys, xs = np.nonzero(mask[h // 2 - 120:h // 2 + 120, w // 2 - 120:w // 2 + 120] > 0)
    cy = h // 2 - 120 + ys.mean()
    cx = w // 2 - 120 + xs.mean()
    # punta dei raggi: il piu' lontano pixel pieno verso sud, l'unico lato senza ornamenti (giglio a nord, croce a est o
    # a ovest): oltre questo raggio non si riflette nulla, cosi' gli ornamenti non si copiano sugli altri lati
    col = mask[int(cy):, int(round(cx))]
    tip = (np.nonzero(col > 0)[0].max() if (col > 0).any() else 0) + 2
    yy, xx = np.mgrid[0:h, 0:w]
    dx, dy = xx - cx, yy - cy
    # sorgente senza gli ornamenti: oltre il 75% della punta, fuori dai coni di nord, est e ovest (giglio e croce); le
    # punte dei raggi nord si completano dal raggio sud con la rotazione di 180 gradi
    r = np.sqrt(dx * dx + dy * dy)
    ang = np.degrees(np.arctan2(dy, dx))
    near = lambda deg: np.abs((ang - deg + 180.0) % 360.0 - 180.0) < 16.0
    ornament = (r > 0.75 * tip) & (near(-90.0) | near(0.0) | near(180.0))
    source = (mask > 0) & ~ornament
    filled = mask > 0
    for fx, fy in ((-dx, dy), (dx, -dy), (dy, dx), (-dy, -dx), (-dx, -dy)):   # specchi verticale, orizzontale, diagonali; 180 gradi
        sx = np.clip(np.round(cx + fx).astype(int), 0, w - 1)
        sy = np.clip(np.round(cy + fy).astype(int), 0, h - 1)
        filled |= source[sy, sx]
    inside = dx * dx + dy * dy <= tip * tip
    return np.where(filled & inside | (mask > 0), 255, 0).astype(np.uint8), (cx, cy, tip)


def cut(path, rose):
    rgb = Image.open(path).convert("RGB")
    mask = background_mask(rgb)
    info = None
    if rose:
        mask, info = rose_mask(mask)
    m = Image.fromarray(mask, "L").filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2))
    out = rgb.convert("RGBA")
    out.putalpha(m)
    box = m.point(lambda v: 255 if v > 24 else 0).getbbox()
    if rose:
        # ritaglio centrato sulla rosa: il centro dell'immagine e' il centro dei raggi
        cx, cy, _tip = info
        half = max(cx - box[0], box[2] - cx, cy - box[1], box[3] - cy)
        box = (int(cx - half), int(cy - half), int(cx + half + 1), int(cy + half + 1))
    out = out.crop(box)
    k = MAX_SIDE / max(out.size)
    if k < 1.0:
        out = out.resize((round(out.width * k), round(out.height * k)), Image.LANCZOS)
    return out


def _noise(size, scale, seed):
    """Rumore morbido 0..1 (macchie larghe circa `scale` pixel)."""
    rng = np.random.default_rng(seed)
    small = (max(2, size[0] // scale), max(2, size[1] // scale))
    n = Image.fromarray((rng.random((small[1], small[0])) * 255).astype(np.uint8), "L")
    n = n.resize(size, Image.BICUBIC).filter(ImageFilter.GaussianBlur(scale / 3.0))
    a = np.asarray(n, dtype=np.float32)
    return (a - a.min()) / max(1.0, a.max() - a.min())


def ink_rose(path, side=MAX_SIDE):
    """Rosa al tratto (nero su bianco) -> inchiostro seppia consumato, con alone e disco di pergamena sbiadita."""
    grey = Image.open(path).convert("L")
    ink = np.clip((235.0 - np.asarray(grey, dtype=np.float32)) / 200.0, 0.0, 1.0)
    ys, xs = np.nonzero(ink > 0.3)
    cx, cy = (xs.min() + xs.max()) / 2.0, (ys.min() + ys.max()) / 2.0
    half = max(xs.max() - xs.min(), ys.max() - ys.min()) / 2.0 * 1.06
    box = (int(cx - half), int(cy - half), int(cx + half), int(cy + half))
    ink_img = Image.fromarray((ink * 255).astype(np.uint8), "L").crop(box).resize((side, side), Image.LANCZOS)
    a = np.asarray(ink_img, dtype=np.float32) / 255.0
    # inchiostro non uniforme: macchie larghe piu' chiare e grana fine
    wear = 0.80 + 0.20 * _noise((side, side), 60, 7)
    grain = 0.93 + 0.07 * _noise((side, side), 3, 11)
    a = np.clip(a * wear * grain, 0.0, 1.0)
    col = np.zeros((side, side, 3), dtype=np.float32)
    tone = 0.85 + 0.3 * _noise((side, side), 90, 3)
    for k in range(3):
        col[:, :, k] = INCHIOSTRO[k] * tone
    # alone chiaro attorno ai tratti e disco di pergamena dentro l'anello esterno, sbiaditi
    halo = Image.fromarray((a * 255).astype(np.uint8), "L").filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(10))
    h = np.asarray(halo, dtype=np.float32) / 255.0
    yy, xx = np.mgrid[0:side, 0:side]
    r = np.sqrt((xx - side / 2.0) ** 2 + (yy - side / 2.0) ** 2) / (side / 2.0)
    disc = np.clip((0.84 - r) / 0.06, 0.0, 1.0) * 0.20 * (0.75 + 0.25 * _noise((side, side), 120, 5))
    under = np.clip(np.maximum(h * 0.42, disc), 0.0, 1.0)
    # composizione: inchiostro sopra la pergamena
    out_a = a + under * (1.0 - a)
    rgb = np.zeros_like(col)
    for k in range(3):
        rgb[:, :, k] = (col[:, :, k] * a + PERGAMENA[k] * under * (1.0 - a)) / np.maximum(out_a, 1e-4)
    rgba = np.dstack([np.clip(rgb, 0, 255), out_a * 255.0]).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sorgenti")
    ap.add_argument("--progetto", default=os.path.join(os.path.dirname(__file__), "..", ".."))
    args = ap.parse_args()
    dest = os.path.join(args.progetto, "assets", "rifatti", "mappa", "decorazioni")
    os.makedirs(dest, exist_ok=True)
    name, src = ROSA_TRATTO
    path = os.path.join(args.sorgenti, src)
    if os.path.exists(path):
        img = ink_rose(path)
        img.save(os.path.join(dest, name + ".webp"), "WEBP", lossless=True, exact=True, method=6)
        print("%-16s %s -> %dx%d (inchiostro)" % (name, src, img.width, img.height))
    for name, (src, rose) in SCELTE.items():
        path = os.path.join(args.sorgenti, src)
        if not os.path.exists(path):
            path = os.path.join(args.sorgenti, "_prove", src)
        img = cut(path, rose)
        img.save(os.path.join(dest, name + ".webp"), "WEBP", lossless=True, exact=True, method=6)
        print("%-16s %s -> %dx%d" % (name, src, img.width, img.height))


if __name__ == "__main__":
    main()
