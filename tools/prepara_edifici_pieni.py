"""Edifici a immagine piena (Federico, 07/12/2026): quadrati, fondo dipinto avorio, senza ritaglio.

Uso:  python tools/prepara_edifici_pieni.py <media/edifici_pieni> <media/conversione_icone> [--solo STILE,...] [--foglio <jpg>]

<media/edifici_pieni>/serie/<CODICE>[_vN].png sono le uscite di AI Playground (Pro 3 Image 1024x1024, prompt in catalogo.json,
generate con gen.py); di ogni codice si usa la versione piu' recente. alias.json: codici non generati -> codice usato.
Codici: B### basi occidentali, UB### / UC_<GRADO> / UC_ATLANTIDE Auror, JB CB HB KB NB ZB QB MB FB AB TB basi delle culture
(come tools/prepara_edifici_culture.py), AC_/TC_ castelli arabi e turchi, JC_ CC_ ZC_ QC_ FC_ MC_ HC_ KC_ castelli delle
altre culture, RC_FORT villaggio dei ribelli.
Ogni icona rifatta assets/rifatti/campmap/review_panel/buildings/<cartella>/<nome>.webp riceve la sua immagine piena in
assets/rifatti/card_intere/buildings/<cartella>/<nome>.webp (512x512), con il simbolo della bottega (S## di
conversione_icone/risultati) in alto a destra e le percentuali dei campi in basso. AssetLibrary.texture la preferisce.
"""
import glob
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prepara_edifici as pe  # noqa: E402
import prepara_edifici_culture as pc  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.environ.get("PIENI_OUT") or os.path.join(HERE, "..", "assets", "rifatti", "card_intere", "buildings")
SIZE = 512
SYMBOL_BOX = 128      # lato massimo del simbolo (su 512)
SYMBOL_MARGIN = 22
FIELD_BASES = {"B031", "B020", "B032", "B033"}
TIERS = ["FORT", "KEEP", "CASTLE", "CITADEL", "FORTRESS"]
CASTLE_STYLES = {"AC": "arab", "TC": "turkic", "JC": "japanese", "CC": "chinese", "ZC": "aztec", "QC": "inca",
                 "FC": "kanem", "MC": "mississippian", "HC": "indian", "KC": "khmer", "UC": "auror", "RC": "rebel"}


class Series:
    def __init__(self, src):
        self.dir = os.path.join(src, "serie")
        p = os.path.join(src, "alias.json")
        self.alias = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {}
        self.cache = {}

    def get(self, code):
        code = self.alias.get(code, code)
        if code in self.cache:
            return self.cache[code]
        files = glob.glob(os.path.join(self.dir, code + ".png")) + glob.glob(os.path.join(self.dir, code + "_v*.png"))
        img = None
        if files:
            img = Image.open(max(files, key=os.path.getmtime)).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
        self.cache[code] = img
        return img


def upright(sym):
    """Simbolo allungato e inclinato (spada, lancia, archibugio...) raddrizzato in verticale (Federico, 07/12/2026), con la
    rotazione minima: l'estremita' che stava in alto resta in alto. I simboli tondi o quasi dritti restano come sono."""
    import numpy as np
    a = np.asarray(sym.getchannel("A")) > 40
    ys, xs = np.nonzero(a)
    if len(xs) < 50:
        return sym
    cov = np.cov(np.vstack([xs - xs.mean(), ys - ys.mean()]))
    vals, vecs = np.linalg.eigh(cov)
    if vals[1] < 3.0 * max(vals[0], 1e-6):
        return sym
    vx, vy = vecs[:, 1]
    if vy > 0:
        vx, vy = -vx, -vy                      # verso l'alto (y dell'immagine cresce verso il basso)
    tilt = np.degrees(np.arctan2(vx, -vy))     # 0 = verticale, positivo = inclinato a destra
    if abs(tilt) < 12:
        return sym
    out = sym.rotate(tilt, resample=Image.BICUBIC, expand=True)
    return out.crop(out.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox())


def with_symbol(img, symbol):
    out = img.convert("RGBA")
    if symbol is not None:
        sym = pe.fit(upright(symbol), (SYMBOL_BOX, SYMBOL_BOX))
        out.alpha_composite(sym, (SIZE - SYMBOL_MARGIN - sym.width, SYMBOL_MARGIN))
    return out


def with_caption(img, text):
    font = ImageFont.truetype(os.path.join(HERE, "..", "assets", "fonts", pe.CAPTION_FONT), 92)
    out = img.copy()
    d = ImageDraw.Draw(out)
    x0, y0, x1, y1 = d.textbbox((0, 0), text, font=font, stroke_width=6)
    d.text(((SIZE - (x1 - x0)) // 2 - x0, SIZE - 14 - y1), text, font=font, fill=(246, 234, 200, 255), stroke_width=6,
           stroke_fill=(28, 18, 8, 255))
    return out


def save(img, *parts):
    d = os.path.join(OUT, *parts)
    os.makedirs(os.path.dirname(d), exist_ok=True)
    img.convert("RGB").save(d, "WEBP", quality=90, method=6)
    return d


def buildings(series, icons, prefix, folder, comp, symbols, keep="", dharma=False):
    """Come prepara_edifici (prefix "B", folder None: cartelle dei percorsi originali) o prepara_edifici_culture."""
    alias = comp.get("alias_basi", {})
    paths = pe.original_paths(icons)
    res = os.path.join(icons, "risultati")
    names, out = set(), []
    kept = {str(e.get("stem", "")).lower() for e in comp["edifici"].values()
            if keep and str(e.get("rel", "")).lower() == keep}
    if dharma:
        for bid, label in pc.DHARMA.items():
            img = series.get(prefix + bid[1:])
            if img is not None:
                save(img, folder, label + ".webp")
                names.add(label)
                out.append(label)
    for eid, e in sorted(comp["edifici"].items()):
        bid = e["base"]
        if dharma and bid in pc.DHARMA:
            continue
        # campi (Federico, 07/12/2026): ovunque la stessa immagine generica, grano con la falce (B031), per ogni cultura
        img = series.get("B031") if bid in FIELD_BASES else series.get(prefix + alias.get(bid, bid)[1:])
        if img is None:
            continue
        sym = None
        concept = e.get("concetto")
        if e.get("insegna") and concept:
            if concept not in symbols:
                symbols[concept] = pe.cut_grey(os.path.join(res, concept + ".png"), pe.SYMBOL_KEEP, concept in pe.SYMBOL_SINGLE)
            sym = symbols[concept]
        full = with_symbol(img, sym)
        if eid in pe.CAPTIONS:
            full = with_caption(full, pe.CAPTIONS[eid])
        for original in paths[eid]:
            rel = original.replace("\\", "/").lower()[len("campmap/review_panel/buildings/"):]
            if folder is None:
                if rel in names:
                    continue
                names.add(rel)
                save(full, rel + ".webp")
                out.append(rel)
            else:
                key = os.path.basename(rel)
                if key in names or key in kept:
                    continue
                names.add(key)
                save(full, folder, key + ".webp")
                out.append(folder + "/" + key)
    return out


def castles(series):
    out = []
    for prefix, folder in CASTLE_STYLES.items():
        for tier in TIERS:
            img = series.get("%s_%s" % (prefix, tier))
            if img is not None:
                save(img, folder, tier.lower() + ".webp")
                out.append("%s/%s" % (folder, tier.lower()))
    # templi del Dharma di Cinesi e Coreani (DH_*, stile cinese) e ripiego comune della religione Dharma (cartella asian)
    for code, label in (("DH_TEMPLE", "dharma temple"), ("DH_MONASTERY", "dharma monastery"), ("DH_PAGODA", "great pagoda")):
        img = series.get(code)
        if img is not None:
            for folder in ("chinese", "asian"):
                save(img, folder, label + ".webp")
                out.append("%s/%s" % (folder, label))
    img = series.get("UC_ATLANTIDE")
    if img is not None:
        save(img, "fortezza_auror.webp")
        out.append("fortezza_auror")
    return out


def main():
    args = sys.argv[1:]
    if len(args) < 2:
        print(__doc__)
        sys.exit(2)
    sheet = only = None
    if "--foglio" in args:
        i = args.index("--foglio"); sheet = args[i + 1]; del args[i:i + 2]
    if "--solo" in args:
        i = args.index("--solo"); only = set(args[i + 1].split(",")); del args[i:i + 2]
    src, icons = args[0], args[1]
    series = Series(src)
    comp = json.load(open(os.path.join(icons, "lotto", "composizione.json"), encoding="utf-8"))
    symbols, done = {}, []
    if not only or "occidentale" in only:
        done += buildings(series, icons, "B", None, comp, symbols)
    if not only or "auror" in only:
        done += buildings(series, icons, "UB", "auror", comp, symbols)
    for it, (prefix, style, dharma) in pc.STYLES.items():
        if not only or it in only:
            done += buildings(series, icons, prefix, style, comp, symbols, pc.KEEP_RELIGION.get(style, ""), dharma)
    if not only or "castelli" in only:
        done += castles(series)
    print("immagini piene scritte:", len(done))
    if sheet:
        cols, w = 12, 128
        rows = (len(done) + cols - 1) // cols
        sh = Image.new("RGB", (cols * w, max(1, rows) * (w + 14)), (30, 30, 30))
        d = ImageDraw.Draw(sh)
        for i, rel in enumerate(done):
            x, y = (i % cols) * w, (i // cols) * (w + 14)
            sh.paste(Image.open(os.path.join(OUT, rel + ".webp")).resize((w, w)), (x, y + 14))
            d.text((x + 2, y + 1), rel[-20:], fill=(255, 255, 255))
        sh.save(sheet, quality=80)


if __name__ == "__main__":
    main()
