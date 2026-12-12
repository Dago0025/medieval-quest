"""Icone a immagine piena dei pulsanti sotto la minimappa (Federico, 11/12/2026).

Sorgenti: immagini 1:1 generate con Intel AI Playground (preset Pro 3 Image), salvate come <nome>.png in una cartella
(per esempio Documents/AI-Playground/media/pulsanti). Uscita: assets/ui/veste/pulsanti/<nome>.webp, 128x128, angoli
arrotondati con bordo sfumato (a schermo stanno dentro il filo del pulsante quadrato, raggio 5 su 22 punti), piu' il file
.import con importer "keep": il gioco le legge come file grezzi (OriginalHud.button_icon), come i segnalini.

Uso: python tools/prepara_icone_pulsanti.py <cartella sorgenti>
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

NOMI = ["militare", "alleanze", "economia", "spie", "eredi", "sovrani", "notifiche", "menu"]
LATO = 128
RAGGIO = 22          # 4 punti su 22 (il filo del pulsante ha 5 e l'immagine sta 1 punto dentro)
RITAGLIO = 0.82      # parte centrale tenuta: l'oggetto riempie di piu' il pulsante piccolo
SUPER = 4            # maschera disegnata 4 volte piu' grande e ridotta: bordo sfumato
USCITA = Path(__file__).resolve().parent.parent / "assets" / "ui" / "veste" / "pulsanti"


def angoli(img: Image.Image) -> Image.Image:
    m = Image.new("L", (LATO * SUPER, LATO * SUPER), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, LATO * SUPER - 1, LATO * SUPER - 1), RAGGIO * SUPER, fill=255)
    out = img.convert("RGBA")
    out.putalpha(m.resize((LATO, LATO), Image.LANCZOS))
    return out


def main() -> None:
    src = Path(sys.argv[1])
    USCITA.mkdir(parents=True, exist_ok=True)
    for nome in NOMI:
        p = src / f"{nome}.png"
        if not p.exists():
            print("manca", p)
            continue
        im = Image.open(p).convert("RGB")
        lato = int(min(im.size) * RITAGLIO)
        im = im.crop(((im.width - lato) // 2, (im.height - lato) // 2, (im.width + lato) // 2, (im.height + lato) // 2))
        im = im.resize((LATO, LATO), Image.LANCZOS)
        dst = USCITA / f"{nome}.webp"
        angoli(im).save(dst, "WEBP", quality=92, method=6)
        imp = dst.with_name(dst.name + ".import")
        if not imp.exists():
            imp.write_text('[remap]\n\nimporter="keep"\n', encoding="utf-8")
        print("ok", dst.name, dst.stat().st_size)


if __name__ == "__main__":
    main()
