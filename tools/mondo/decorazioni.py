"""Rose dei venti, navi, mostri marini, cartiglio e teste di vento sulla mappa del mondo (richiesta di Federico del
04/12/2026: «abbellisci la mappa di gioco con rose dei venti e decorazioni tipiche delle mappe tardo medievali»).

Legge `data/mappa_mondo/decorazioni.cfg` (posizioni volute, a mano) e scrive `data/mappa_mondo/decorazioni.json`, letto da
DecorLayer (src/map/decor_layer.gd):
- ogni decorazione va nel punto libero piu' vicino a quello voluto: tutta sull'acqua (con e senza Atlantide, a `MARGINE_TERRA`
  pixel dalla costa), lontana dai nomi dei mari, dai luoghi leggendari e dalle altre decorazioni; se non ci sta si
  rimpicciolisce fino al 60%;
- le rose con `rotte = true` hanno le 32 linee dei venti dei portolani (8 venti in nero, 8 mezzi venti in verde, 16 quarte in
  rosso), tagliate dove incontrano la terra e sfumate verso la fine, in due serie: mappa normale e mappa con Atlantide.
Rilanciare dopo ogni cambio di bitmap, di nomi dei mari (etichette_mari.py) o di luoghi (posiziona_luoghi.py).

uso: python tools/mondo/decorazioni.py [--progetto <radice>] [--anteprima file.jpg]
"""
import argparse
import configparser
import json
import math
import os
import re

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

Image.MAX_IMAGE_PIXELS = None
MARGINE_TERRA = 36        ## pixel d'acqua tra una decorazione e la costa
MARGINE_DECORO = 70       ## spazio tra due decorazioni
RAGGIO_LUOGO = 90         ## spazio attorno ai luoghi leggendari
RICERCA = 1100            ## distanza massima dal punto voluto
PASSO = 30
PASSO_LINEA = 4
SPEZZONE = 160            ## lunghezza dei pezzi delle linee (per la sfumatura)
DISTANZA_COSTA_LINEA = 5
TIPI_LINEA = ("vento", "mezzo", "quarta")   # 8 + 8 + 16
ALFA = 0.372              ## opacita' predefinita (Federico, 04/12/2026: -40%, era 0.62)


def water_mask(path, sea_first):
    a = np.asarray(Image.open(path).convert("RGB"), dtype=np.int32)
    idx = a[:, :, 0] + 256 * a[:, :, 1]
    return idx >= sea_first


def label_rects(info):
    """Riquadri dei nomi dei mari (stima della larghezza dal nome, come NameLayer: corpo da sqrt(pixel) / 9)."""
    rects = []
    for r in info["regions"]:
        if not r.get("sea"):
            continue
        x, y = r.get("label", r["origin"])
        size = min(max(math.sqrt(r.get("pixels", 4000)) / 9.0, 15.0), 72.0)
        n = len(r["id"]) - 3
        hw = 0.36 * size * n + 20
        hh = 0.75 * size + 20
        rects.append((x - hw, y - hh, x + hw, y + hh))
    return rects


def site_points(root):
    pts = []
    path = os.path.join(root, "data", "luoghi", "posizioni.cfg")
    if os.path.exists(path):
        for m in re.finditer(r"Vector2\(([-\d.]+),\s*([-\d.]+)\)", open(path, encoding="utf-8").read()):
            pts.append((float(m.group(1)), float(m.group(2))))
    return pts


def overlaps(a, b, margin=0.0):
    return not (a[2] + margin <= b[0] or b[2] + margin <= a[0] or a[3] + margin <= b[1] or b[3] + margin <= a[1])


def fits(rect, clear, labels, sites, placed):
    x0, y0, x1, y1 = (int(round(v)) for v in rect)
    h, w = clear.shape
    if x0 < 0 or y0 < 0 or x1 >= w or y1 >= h:
        return False
    if not clear[y0:y1:12, x0:x1:12].all() or not clear[y1, x0:x1:12].all() or not clear[y0:y1:12, x1].all():
        return False
    if any(overlaps(rect, l) for l in labels):
        return False
    if any(rect[0] - RAGGIO_LUOGO < px < rect[2] + RAGGIO_LUOGO and rect[1] - RAGGIO_LUOGO < py < rect[3] + RAGGIO_LUOGO
           for px, py in sites):
        return False
    return not any(overlaps(rect, p, MARGINE_DECORO) for p in placed)


def place(item, clear, labels, sites, placed):
    cx, cy = item["voluto"]
    for scale in (1.0, 0.9, 0.8, 0.7, 0.6):
        w = item["larghezza"] * scale
        h = w * item["proporzione"]
        best = None
        for r in range(0, RICERCA + 1, PASSO):
            steps = max(1, int(2 * math.pi * r / PASSO))
            for k in range(steps):
                t = 2 * math.pi * k / steps
                x, y = cx + r * math.cos(t), cy + r * math.sin(t)
                rect = (x - w / 2, y - h / 2, x + w / 2, y + h / 2)
                if fits(rect, clear, labels, sites, placed):
                    best = (x, y, w, h, rect)
                    break
            if best:
                return best
    return None


def rhumb_lines(rose, water_far, blocked):
    """Pezzi delle 32 linee di una rosa: [x1, y1, x2, y2, tipo 0/1/2, alfa 0..1]."""
    out = []
    h, w = water_far.shape
    x0, y0 = rose["x"], rose["y"]
    start = rose["w"] * 0.42
    length = rose["lunghezza_rotte"]
    for k in range(32):
        kind = 0 if k % 4 == 0 else (1 if k % 4 == 2 else 2)
        if kind == 2 and length <= 0:
            continue
        t = math.radians(k * 11.25)
        dx, dy = math.sin(t), -math.cos(t)          # k = 0 verso nord
        run_from = None
        d = start
        while d <= length:
            x, y = x0 + dx * d, y0 + dy * d
            xi, yi = int(x), int(y)
            ok = 0 <= xi < w and 0 <= yi < h and water_far[yi, xi] and not blocked(x, y)
            if ok and run_from is None:
                run_from = d
            if (not ok or d + PASSO_LINEA > length) and run_from is not None:
                end = d if ok else d - PASSO_LINEA
                a = run_from
                while a < end:
                    b = min(end, a + SPEZZONE)
                    fade = 1.0 - ((a + b) / 2.0 - start) / max(1.0, length - start)
                    out.append([round(x0 + dx * a, 1), round(y0 + dy * a, 1), round(x0 + dx * b, 1), round(y0 + dy * b, 1),
                                kind, round(max(0.0, min(1.0, fade * 1.6)), 3)])
                    a = b
                run_from = None
            d += PASSO_LINEA
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--progetto", default=os.path.join(os.path.dirname(__file__), "..", ".."))
    ap.add_argument("--anteprima", default="")
    args = ap.parse_args()
    root = args.progetto
    base = os.path.join(root, "data", "mappa_mondo")
    info = json.load(open(os.path.join(base, "mondo.json"), encoding="utf-8"))
    sea_first = info["sea_first"]
    water = water_mask(os.path.join(base, "regioni.webp"), sea_first)
    water_au = water_mask(os.path.join(base, "regioni_auror.webp"), sea_first)
    both = water & water_au
    clear = ndimage.distance_transform_edt(both) > MARGINE_TERRA
    labels = label_rects(info)
    sites = site_points(root)

    cfg = configparser.ConfigParser(inline_comment_prefixes=(";",))
    cfg.read(os.path.join(base, "decorazioni.cfg"), encoding="utf-8")
    images_dir = os.path.join(root, "assets", "rifatti", "mappa", "decorazioni")
    placed_rects, items = [], []
    for sec in cfg.sections():
        c = cfg[sec]
        img = c.get("immagine")
        with Image.open(os.path.join(images_dir, img + ".webp")) as im:
            ratio = im.height / im.width
        x, y = (float(v) for v in c.get("posizione").split(","))
        item = {"voluto": (x, y), "larghezza": c.getfloat("larghezza"), "proporzione": ratio}
        got = place(item, clear, labels, sites, placed_rects)
        if got is None:
            print("NON COLLOCATA:", sec)
            continue
        px, py, pw, ph, rect = got
        placed_rects.append(rect)
        out = {"id": sec, "immagine": img, "x": round(px), "y": round(py), "w": round(pw), "h": round(ph),
               "specchia": c.getboolean("specchia", False), "alfa": c.getfloat("alfa", ALFA)}
        if c.getboolean("rotte", False):
            out["lunghezza_rotte"] = c.getfloat("lunghezza_rotte", 2600.0)
        if c.get("testo"):
            out["testo"] = c.get("testo")
        items.append(out)
        moved = math.hypot(px - x, py - y)
        print("%-18s %-16s (%5d,%5d) %4dx%-4d spostata %4d px%s" % (sec, img, px, py, pw, ph, moved,
              "" if pw >= item["larghezza"] - 1 else "  ridotta al %d%%" % round(100 * pw / item["larghezza"])))

    def blocked_by(item_rects):
        def f(x, y):
            return any(r[0] < x < r[2] and r[1] < y < r[3] for r in item_rects)
        return f

    # le linee non passano sotto le altre decorazioni (ne' sotto la propria immagine, gia' esclusa da `start`)
    others = [(i["x"] - i["w"] / 2, i["y"] - i["h"] / 2, i["x"] + i["w"] / 2, i["y"] + i["h"] / 2)
              for i in items if "lunghezza_rotte" not in i]
    lines, lines_au = [], []
    far = ndimage.distance_transform_edt(water) > DISTANZA_COSTA_LINEA
    far_au = ndimage.distance_transform_edt(water_au) > DISTANZA_COSTA_LINEA
    for i in items:
        if "lunghezza_rotte" in i:
            lines += rhumb_lines(i, far, blocked_by(others))
            lines_au += rhumb_lines(i, far_au, blocked_by(others))
    data = {"versione": 1, "decorazioni": items, "rotte": lines, "rotte_auror": lines_au}
    with open(os.path.join(base, "decorazioni.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(data, fh, ensure_ascii=False, separators=(",", ":"))
    print(len(items), "decorazioni,", len(lines), "pezzi di linee (", len(lines_au), "con Atlantide)")

    if args.anteprima:
        preview(root, data, args.anteprima)


COLORI = [(40, 30, 22), (40, 92, 52), (170, 40, 30)]


def preview(root, data, path):
    """Plancia ridotta con linee e decorazioni (solo per vedere il risultato)."""
    k = 0.25
    plancia = Image.open(os.path.join(root, "data", "mappa_mondo", "plancia.webp")).convert("RGBA")
    plancia = plancia.resize((round(plancia.width * k), round(plancia.height * k)), Image.LANCZOS)
    layer = Image.new("RGBA", plancia.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for x1, y1, x2, y2, kind, a in data["rotte"]:
        c = COLORI[kind] + (int(255 * 0.168 * a),)
        d.line([(x1 * k, y1 * k), (x2 * k, y2 * k)], fill=c, width=1)
    plancia = Image.alpha_composite(plancia, layer)
    for i in data["decorazioni"]:
        im = Image.open(os.path.join(root, "assets", "rifatti", "mappa", "decorazioni", i["immagine"] + ".webp")).convert("RGBA")
        if i["specchia"]:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        im = im.resize((max(1, round(i["w"] * k)), max(1, round(i["h"] * k))), Image.LANCZOS)
        a = np.asarray(im).copy()
        a[:, :, 3] = (a[:, :, 3] * i["alfa"]).astype(np.uint8)
        im = Image.fromarray(a, "RGBA")
        plancia.alpha_composite(im, (round(i["x"] * k - im.width / 2), round(i["y"] * k - im.height / 2)))
    plancia.convert("RGB").save(path, quality=88)


if __name__ == "__main__":
    main()
