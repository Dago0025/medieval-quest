"""Edifici per cultura (28/11/2026) dalle immagini di AI Playground.

Uso:  python tools/prepara_edifici_culture.py <media/edifici_culture> <media/conversione_icone> [--indice <file>] [--foglio <png>]

Le immagini (Edit by Prompt 2 sulle icone occidentali rifatte, prompt nei documenti di progetto prompt/edifici_<stile>.md e in
media/edifici_culture/_strumenti/coda.json) stanno in <media/edifici_culture>/<cartella italiana>/<PREFISSO>B###.png:
  giapponese JB, cinese CB, indiano HB, khmer KB, mongolo NB, azteco ZB, inca QB, mississippiano MB, africano FB,
  arabo AB, turco TB (29/11/2026: Egiziani e Almohadi, Turchi e Karakhanidi; gli Arabi tengono le varianti musulmane).
Come prepara_edifici_auror: ogni edificio E### di lotto/composizione.json che usa la base B### riceve la base dello stile
+ il suo simbolo, in assets/rifatti/campmap/review_panel/buildings/<stile>/<nome del livello>.webp (272x200).
Per gli stili del Dharma le basi della chiesa, del monastero e della cattedrale (B060, B061, B057) diventano tempio, monastero
e grande pagoda del Dharma (nomi di prepara_asiatici.DHARMA), non chiesa, monastero e cattedrale.
BuildingArt sceglie la cartella dello stile (data/edifici_culture.cfg, RegionStyle.building_style) prima di quella della
religione. Con --indice si aggiungono a data/ui/indice_immagini.txt le voci campmap/review_panel/Buildings/<Stile>/<Nome>.BIF.
"""
import json
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prepara_edifici as pe  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "rifatti", "campmap")
INDEX_TAG = "rifatta-cultura"
# cartella italiana delle immagini -> (prefisso, cartella dello stile nel gioco, stile del Dharma)
STYLES = {
    "giapponese": ("JB", "japanese", True),
    "cinese": ("CB", "chinese", True),
    "indiano": ("HB", "indian", True),
    "khmer": ("KB", "khmer", True),
    "mongolo": ("NB", "mongol", True),
    "azteco": ("ZB", "aztec", False),
    "inca": ("QB", "inca", False),
    "mississippiano": ("MB", "mississippian", False),
    "africano": ("FB", "kanem", False),
    "arabo": ("AB", "arab", False),
    "turco": ("TB", "turkic", False),
}
# stili che tengono le varianti della religione gia' fatte (29/11/2026): gli Arabi conservano moschee, palazzi, mercati,
# guardie, locande e scuderie musulmane dell'originale; lo stile fa solo gli edifici che l'originale aveva in comune con
# gli Europei (botteghe, fonderie, taverne, miniere, campi, porti, cantieri, torri). I Turchi rifanno anche quelli.
KEEP_RELIGION = {"arab": "muslim"}
DHARMA = {"B060": "dharma temple", "B061": "dharma monastery", "B057": "great pagoda"}


def save(img, *parts):
    d = os.path.join(OUT, *parts)
    os.makedirs(os.path.dirname(d), exist_ok=True)
    img.save(d, "WEBP", quality=90, method=6)
    return d


def style_buildings(src, icons, folder, prefix, style, dharma):
    comp = json.load(open(os.path.join(icons, "lotto", "composizione.json"), encoding="utf-8"))
    alias = comp.get("alias_basi", {})
    paths = pe.original_paths(icons)
    res = os.path.join(icons, "risultati")
    bases, symbols, names, out = {}, {}, {}, []
    base_dir = os.path.join(src, folder)

    def base(img_id):
        if img_id not in bases:
            p = os.path.join(base_dir, prefix + img_id[1:] + ".png")
            bases[img_id] = pe.cut_grey(p, pe.BASE_KEEP) if os.path.isfile(p) else None
        return bases[img_id]

    keep = KEEP_RELIGION.get(style, "")
    kept = {str(e.get("stem", "")).lower() for e in comp["edifici"].values()
            if keep and str(e.get("rel", "")).lower() == keep}
    if dharma:
        for bid, label in DHARMA.items():
            b = base(bid)
            if b is None:
                continue
            img = pe.compose(b, pe.original_box(icons, bid), None, None)
            save(img, "review_panel", "buildings", style, label + ".webp")
            names[label] = label
            out.append((label, img))
    for eid, e in sorted(comp["edifici"].items()):
        bid = e["base"]
        if dharma and bid in DHARMA:
            continue
        img_id = alias.get(bid, bid)
        b = base(img_id)
        if b is None:
            continue
        sym, box = None, None
        concept = e.get("concetto")
        if e.get("insegna") and concept:
            if concept not in symbols:
                symbols[concept] = pe.cut_grey(os.path.join(res, concept + ".png"), pe.SYMBOL_KEEP, concept in pe.SYMBOL_SINGLE)
            sym, box = symbols[concept], e["bbox"]
        img = pe.compose(b, pe.original_box(icons, bid), sym, box)
        for original in paths[eid]:
            name = os.path.basename(original)
            key = name.lower()
            if key in names or key in kept:
                continue
            names[key] = name
            save(img, "review_panel", "buildings", style, key + ".webp")
            out.append((name, img))
    return out


def add_index(index, entries):
    lines = open(index, encoding="utf-8-sig").read().splitlines()
    have = {l.split(";")[1].lower() for l in lines[1:] if ";" in l}
    added = 0
    with open(index, "a", encoding="utf-8", newline="\n") as f:
        if lines and not open(index, "rb").read().endswith(b"\n"):
            f.write("\n")
        for style, name in sorted(entries):
            orig = "campmap/review_panel/Buildings/%s/%s.BIF" % (style.capitalize(), name)
            if orig.lower() in have:
                continue
            f.write("03_Illustrazioni_Info;%s;03_Illustrazioni_Info/%s.png;68;50;1;%s\n" % (orig, orig, INDEX_TAG))
            added += 1
    return added


def main():
    args = sys.argv[1:]
    if len(args) < 2:
        print(__doc__)
        sys.exit(2)
    index = sheet = None
    if "--indice" in args:
        i = args.index("--indice"); index = args[i + 1]; del args[i:i + 2]
    if "--foglio" in args:
        i = args.index("--foglio"); sheet = args[i + 1]; del args[i:i + 2]
    src, icons = args[0], args[1]
    items, entries = [], []
    for folder, (prefix, style, dharma) in STYLES.items():
        b = style_buildings(src, icons, folder, prefix, style, dharma)
        print(style, len(b))
        items += [("%s: %s" % (style, n), im) for n, im in b]
        entries += [(style, n) for n, _ in b]
    if index:
        print("voci aggiunte all'indice", add_index(index, entries))
    if sheet:
        cols, cw, ch = 10, 272, 230
        rows = (len(items) + cols - 1) // cols
        sh = Image.new("RGBA", (cols * cw, max(1, rows) * ch), (74, 52, 34, 255))
        from PIL import ImageDraw
        d = ImageDraw.Draw(sh)
        for i, (n, im) in enumerate(items):
            x, y = (i % cols) * cw, (i // cols) * ch
            t = im.copy(); t.thumbnail((cw - 8, ch - 30))
            sh.alpha_composite(t, (x + 4, y + ch - 24 - t.height))
            d.text((x + 6, y + ch - 20), n[:40], fill=(240, 225, 190))
        sh.convert("RGB").save(sheet)


if __name__ == "__main__":
    main()
