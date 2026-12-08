"""Cornice a nove parti da una cornice dorata generata con AI Playground (fondo nero).
Prende l'angolo in alto a sinistra (simmetrizzato sulla diagonale) e un listello liscio dal centro del lato alto;
compone un'immagine 3c x 3c con margine c per StyleBoxTexture (Godot) o border-image (CSS). Il contorno esterno
e' ritagliato a rettangolo stondato: il raggio lo decide il codice.
Uso: python3 cornice2.py <immagine> <uscita.png> <c: lato dell'angolo, frazione della larghezza> <raggio frazione di c>"""
import sys
import numpy as np
from PIL import Image, ImageDraw

src, out = sys.argv[1], sys.argv[2]
cf = float(sys.argv[3]) if len(sys.argv) > 3 else 0.26
rf = float(sys.argv[4]) if len(sys.argv) > 4 else 0.45
C = 256          # lato dell'angolo nell'immagine finale

a = np.asarray(Image.open(src).convert("RGB"), np.float32)
lum = a.max(axis=2)
alpha = np.clip((lum - 16.0) / 44.0, 0, 1)
ys, xs = np.where(alpha > 0.5)
x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
rgba = np.dstack([a, alpha * 255])[y0:y1, x0:x1]
H, W = rgba.shape[:2]
c = int(round(min(W, H) * cf))


def img(arr):
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


# angolo: media fra quello in alto a sinistra e gli altri tre riflessi (piu' pulito), poi simmetria diagonale
tl = rgba[:c, :c]
tr = rgba[:c, W - c:][:, ::-1]
bl = rgba[H - c:, :c][::-1, :]
br = rgba[H - c:, W - c:][::-1, ::-1]
corner = tl.copy() if len(sys.argv) > 5 and sys.argv[5] == "solo" else (tl + tr + bl + br) / 4.0
ct = corner.transpose(1, 0, 2)
yy, xx = np.mgrid[0:c, 0:c]
w = np.clip((xx - yy) / 4.0 + 0.5, 0, 1)[..., None]
corner = corner * w + ct * (1 - w)
corner = np.asarray(img(corner).resize((C, C), Image.LANCZOS), np.float32)

# cucitura angolo-listello: gli ultimi 30% dell'angolo sfumano verso il listello (orizzontale e, per simmetria, verticale)
_mid = W // 2
_top = rgba[:c, _mid - 6: _mid + 6].mean(axis=1)
_bot = rgba[H - c:, _mid - 6: _mid + 6][::-1].mean(axis=1)
_s = (_top + _bot) / 2.0
_s = np.asarray(img(np.repeat(_s[:, None, :], C, axis=1)).resize((C, C), Image.LANCZOS), np.float32)
ramp = np.clip((np.arange(C) - 0.70 * C) / (0.30 * C), 0, 1)[None, :, None]
corner = corner * (1 - ramp) + _s * ramp
ct2 = corner.transpose(1, 0, 2)
yy2, xx2 = np.mgrid[0:C, 0:C]
w2 = np.clip((xx2 - yy2) / 6.0 + 0.5, 0, 1)[..., None]
corner = corner * w2 + ct2 * (1 - w2)

# listello: colonne centrali del lato alto e del lato basso (riflesso), mediate
mid = W // 2
top = rgba[:c, mid - 6: mid + 6].mean(axis=1)
bot = rgba[H - c:, mid - 6: mid + 6][::-1].mean(axis=1)
strip = (top + bot) / 2.0                                   # c x 4
strip = np.asarray(img(np.repeat(strip[:, None, :], C, axis=1)).resize((C, C), Image.LANCZOS), np.float32)

N = 3 * C
out_a = np.zeros((N, N, 4), np.float32)
out_a[:C, :C] = corner
out_a[:C, 2 * C:] = corner[:, ::-1]
out_a[2 * C:, :C] = corner[::-1, :]
out_a[2 * C:, 2 * C:] = corner[::-1, ::-1]
out_a[:C, C:2 * C] = strip
out_a[2 * C:, C:2 * C] = strip[::-1]
out_a[C:2 * C, :C] = strip.transpose(1, 0, 2)
out_a[C:2 * C, 2 * C:] = strip.transpose(1, 0, 2)[:, ::-1]
fin = img(out_a)
K = 3
m = Image.new("L", (N * K, N * K), 0)
ImageDraw.Draw(m).rounded_rectangle([0, 0, N * K - 1, N * K - 1], radius=int(C * rf * K), fill=255)
m = np.asarray(m.resize((N, N), Image.LANCZOS))
fin.putalpha(Image.fromarray(np.minimum(np.asarray(fin.split()[3]), m)))
fin.save(out)
col = np.asarray(fin.split()[3])[:, N // 2]
print("lato angolo c=%d (originale %d px), fascia ~%d px su %d" % (C, c, int((col[:C] > 128).sum()), C))
