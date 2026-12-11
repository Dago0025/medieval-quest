"""Toglie la cornice di pergamena dipinta (carta con il filo d'inchiostro attorno al disegno) dalle tavole 16:9 dei luoghi
leggendari, delle vignette degli eventi storici e delle scene degli avvisi (richiesta di Federico dell'11/12/2026: immagini
senza bordo, come la scena del tradimento del 09/12).

Il filo e' una riga scura sottile parallela al lato: per ogni lato si cerca, nella fascia esterna (14%), la colonna (o riga)
la cui mediana di luminosita' sul tratto centrale e' piu' scura delle vicine di almeno SOGLIA. Si taglia appena dentro il
filo, poi si riporta a 16:9 col ritaglio centrale e a 1280x720. Senza filo su tutti e quattro i lati l'immagine non si tocca.

Uso come modulo: box = cornice(im) -> (x0, y0, x1, y1) o None; pulisci(im) -> immagine senza cornice (o la stessa).
Uso da riga di comando: python tools/togli_cornice.py <file o cartella>... [--scrivi] [--ripiego] (senza --scrivi elenca soltanto;
--ripiego anche senza filo, per le serie tutte incorniciate).
"""
import os
import sys

import numpy as np
from PIL import Image

FASCIA = 60        # px dal lato in cui cercare il filo (le cornici dipinte stanno entro 45 px su 1280x720)
SOGLIA = 18        # quanto il filo e' piu' scuro delle colonne a 4 px (0-255)
SOGLIA_DEBOLE = 7  # secondo tentativo per i fili sbiaditi
SIMMETRIA = 15     # px di differenza ammessa tra lati opposti (una cornice e' quasi centrata)
SALTO = 60         # ripiego senza filo: salto di luminosita' tra pergamena e disegno (6 px di distanza)
MINIMO = 18        # px minimi di cornice nel ripiego
DENTRO = 5         # px tagliati oltre il filo
W, H = 1280, 720


def _filo(profile, limit, soglia):
    """Indice del filo dall'esterno (profile[0] = bordo), o -1."""
    for i in range(3, min(limit, len(profile) - 5)):
        side = min(profile[i - 3], profile[i + 4])
        if side - profile[i] >= soglia and profile[i] < 160:
            # primo filo dall'esterno: si prende il minimo locale del tratto
            j = i
            while j + 1 < limit and profile[j + 1] < profile[j]:
                j += 1
            return j
    return -1


def cornice(im, ripiego=False):
    a = np.asarray(im.convert("L"), dtype=np.float32)
    h, w = a.shape
    k = w / 1280.0
    ys, xs = slice(int(h * 0.2), int(h * 0.8)), slice(int(w * 0.2), int(w * 0.8))
    left = np.median(a[ys, :], axis=0)
    top = np.median(a[:, xs], axis=1)
    limit = int(FASCIA * k)
    for soglia in (SOGLIA, SOGLIA_DEBOLE):
        lx, rx = _filo(left, limit, soglia), _filo(left[::-1], limit, soglia)
        ty, by = _filo(top, limit, soglia), _filo(top[::-1], limit, soglia)
        if min(lx, rx, ty, by) >= 0 and abs(lx - rx) <= SIMMETRIA * k and abs(ty - by) <= SIMMETRIA * k:
            d = round(DENTRO * k)
            return (lx + d, ty + d, w - rx - d, h - by - d)
    if not ripiego:
        return None
    # ripiego (solo per serie che hanno tutte la cornice, come i luoghi leggendari): il bordo del disegno e' il salto di luminosita' piu' netto tra MINIMO e FASCIA px; un lato debole prende la
    # misura del lato opposto (almeno un lato per asse deve essere netto)
    edges = []
    for p in (left, left[::-1], top, top[::-1]):
        g = [abs(p[i + 3] - p[i - 3]) for i in range(int(MINIMO * k) - 6, limit)]
        i = int(np.argmax(g))
        edges.append((i + int(MINIMO * k) - 6, g[i]))
    sides = []
    for a, b in ((0, 1), (1, 0), (2, 3), (3, 2)):
        pos, strength = edges[a]
        if strength < SALTO:
            pos, strength = edges[b]
        if strength < SALTO:
            return None
        sides.append(max(pos, int(MINIMO * k)))
    lx, rx, ty, by = sides
    if abs(lx - rx) > SIMMETRIA * k or abs(ty - by) > SIMMETRIA * k:
        return None
    d = round((DENTRO + 2) * k)
    return (lx + d, ty + d, w - rx - d, h - by - d)


def a_sedici_noni(im):
    w, h = im.size
    if w / h > W / H:
        nw = round(h * W / H)
        im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
    else:
        nh = round(w * H / W)
        im = im.crop((0, (h - nh) // 2, w, (h - nh) // 2 + nh))
    return im.resize((W, H), Image.LANCZOS)


def pulisci(im, ripiego=False):
    box = cornice(im, ripiego)
    if box is None:
        return im, None
    return a_sedici_noni(im.convert("RGB").crop(box)), box


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    write = "--scrivi" in sys.argv
    fallback = "--ripiego" in sys.argv
    files = []
    for a in args:
        if os.path.isdir(a):
            files += [os.path.join(a, f) for f in sorted(os.listdir(a)) if f.lower().endswith((".webp", ".png", ".jpg"))]
        else:
            files.append(a)
    for f in files:
        im = Image.open(f)
        out, box = pulisci(im, fallback)
        print(os.path.basename(f), im.size, box if box else "-")
        if write and box:
            out.save(f, "WEBP", quality=90, method=6) if f.lower().endswith(".webp") else out.save(f)


if __name__ == "__main__":
    main()
