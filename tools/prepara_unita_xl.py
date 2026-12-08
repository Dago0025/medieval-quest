"""Carte e schede delle unita' e navi della XL rifatte da testo (revisione 2026-12-03, doc specifiche/revisione_unita_xl.md).

Uso:  python tools/prepara_unita_xl.py <cartella con CODICE.png> <conversione_icone/indice.csv> [--out <cartella campmap>]

Le immagini approvate si chiamano UXnnn.png (unita' U nnn di conversione_icone/indice.csv) o NXnn.png (navi N nn) e stanno
in AI-Playground/media/unita_xl. Per ogni immagine, con le funzioni di tools/prepara_unita.py (fondo e ombra tolti,
figura in basso al centro), scrive al posto della carta convertita nel novembre (ADR-063):
  assets/rifatti/campmap/review_panel/<units|ships>/<nome>.webp  carta 200x200
  assets/rifatti/campmap/info_pics/<units|ships>/<nome>.webp     scheda 732x896
Le carte vecchie si rigenerano con tools/prepara_unita.py dalla cartella conversione_icone. Serve scipy.
"""
import csv
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prepara_unita as pu  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))


def targets(indice):
    out = {}
    with open(indice, encoding="utf-8") as f:
        for r in csv.DictReader(f, delimiter=";"):
            if r["id"][:1] not in ("U", "N"):
                continue
            folder, name = r["originale"].split("/")[1], r["originale"].split("/")[2]
            code = r["id"][0] + "X" + r["id"][1:]
            out[code] = (folder.lower(), name.split(".BIF")[0].lower())
    return out


def main():
    args = sys.argv[1:]
    out_root = os.path.join(HERE, "..", "assets", "rifatti", "campmap")
    if "--out" in args:
        i = args.index("--out"); out_root = args[i + 1]; del args[i:i + 2]
    if len(args) < 2:
        print(__doc__); sys.exit(2)
    folder, indice = args
    tg = targets(indice)
    n = 0
    for name in sorted(os.listdir(folder)):
        stem, ext = os.path.splitext(name)
        if ext.lower() != ".png":
            continue
        if stem.upper() not in tg:
            print("codice sconosciuto:", name); continue
        sub, base = tg[stem.upper()]
        art = pu.cut(os.path.join(folder, name))
        for kind, img in (("review_panel", pu.card_from(art)), ("info_pics", pu.sheet(art))):
            d = os.path.join(out_root, kind, sub, base + ".webp")
            os.makedirs(os.path.dirname(d), exist_ok=True)
            img.save(d, "WEBP", quality=90, method=6)
        print(stem, "->", sub + "/" + base + ".webp"); n += 1
    print("carte preparate:", n)


if __name__ == "__main__":
    main()
