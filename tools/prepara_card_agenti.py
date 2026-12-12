#!/usr/bin/env python3
"""Card a figura intera degli agenti (12/12/2026), come le card delle unita' (card_unita/monta.py).

Uso:  python tools/prepara_card_agenti.py <AI-Playground/media/card_agenti>

Legge prompt_agenti.json (code, out) e per ogni codice l'ultima versione serie/<code>_vN.png (o quella di OVR),
la porta a 384x569 (riempimento e ritaglio centrato) e la salva in assets/rifatti/card_intere/<out> in WebP.
`out` e' agents[/<cultura>]/<nome>.webp (AssetLibrary.agent_full_card) oppure units/<id>.webp (Cappellani degli Auror).
"""
import json, os, re, sys
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "rifatti", "card_intere")
W, H = 384, 569
OVR = {}   # codice -> versione scelta, se non e' l'ultima


def main(src):
    entries = json.load(open(os.path.join(src, "prompt_agenti.json"), encoding="utf-8"))
    vers = {}
    for f in os.listdir(os.path.join(src, "serie")):
        m = re.match(r"(.+)_v(\d+)\.png$", f)
        if m:
            vers.setdefault(m.group(1), []).append(int(m.group(2)))
    done, missing = 0, []
    for e in entries:
        c = e["code"]
        if c not in vers:
            missing.append(c)
            continue
        v = OVR.get(c, max(vers[c]))
        im = Image.open(os.path.join(src, "serie", f"{c}_v{v}.png")).convert("RGB")
        s = max(W / im.width, H / im.height)
        im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
        l, t = (im.width - W) // 2, (im.height - H) // 2
        dst = os.path.join(OUT, e["out"])
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        im.crop((l, t, l + W, t + H)).save(dst, "WEBP", quality=88, method=6)
        done += 1
    print("fatte", done, "mancanti", missing)


if __name__ == "__main__":
    main(sys.argv[1])
