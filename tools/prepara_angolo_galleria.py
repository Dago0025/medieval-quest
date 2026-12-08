"""Ornamento d'angolo leggero da un'immagine di AI Playground (filigrana dorata in alto a sinistra su fondo nero).
Scontorna il nero, ritaglia, rende simmetrico sulla diagonale e stonda l'angolo esterno con il raggio voluto.
Uso: python3 angolo_ia.py <immagine> <uscita.png> [lato=320] [raggio=36] [margine=6]"""
import sys
import numpy as np
from PIL import Image, ImageDraw

src, out = sys.argv[1], sys.argv[2]
S = int(sys.argv[3]) if len(sys.argv) > 3 else 320
R = int(sys.argv[4]) if len(sys.argv) > 4 else 36
M = int(sys.argv[5]) if len(sys.argv) > 5 else 6
a = np.asarray(Image.open(src).convert("RGB"), np.float32)
lum = a.max(axis=2)
alpha = np.clip((lum - 18.0) / 50.0, 0, 1)
ys, xs = np.where(alpha > 0.4)
x0, y0 = xs.min(), ys.min()
side = max(xs.max() - x0, ys.max() - y0) + 1
rgba = np.dstack([a, alpha * 255])[y0:y0 + side, x0:x0 + side]
pad = np.zeros((side, side, 4), np.float32)
pad[:rgba.shape[0], :rgba.shape[1]] = rgba
q = np.asarray(Image.fromarray(pad.astype(np.uint8), "RGBA").resize((S - M, S - M), Image.LANCZOS), np.float32)
qt = q.transpose(1, 0, 2)
yy, xx = np.mgrid[0:S - M, 0:S - M]
w = np.clip((xx - yy) / 5.0 + 0.5, 0, 1)[..., None]
q = q * w + qt * (1 - w)
full = np.zeros((S, S, 4), np.float32)
full[M:, M:] = q
img = Image.fromarray(np.clip(full, 0, 255).astype(np.uint8), "RGBA")
K = 4
m = Image.new("L", (S * K * 2, S * K * 2), 0)
ImageDraw.Draw(m).rounded_rectangle([M * K, M * K, S * K * 2, S * K * 2], radius=R * K, fill=255)
m = m.resize((S * 2, S * 2), Image.LANCZOS).crop((0, 0, S, S))
img.putalpha(Image.fromarray(np.minimum(np.asarray(img.split()[3]), np.asarray(m))))
img.save(out)
print("ok", out, S)
