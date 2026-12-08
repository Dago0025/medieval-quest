"""Pannello della veste Galleria (scelta di Federico dell'08/12/2026) come immagine a nove parti per StyleBoxTexture.
Riproduce il CSS della tavola: radial-gradient(120% 90% at 50% 0%, #2a1f15 0%, #1a130c 70%), bordo 1px #b8914a,
raggio 20, ombre interne 5px #1d150e e 6px rgba(201,163,92,.35) (le due righe dorate).
Uso: python3 tools/prepara_pannello_galleria.py [uscita=assets/ui/veste/pannello_galleria.webp] [lato=256]"""
import sys
import numpy as np
from PIL import Image

out = sys.argv[1] if len(sys.argv) > 1 else "assets/ui/veste/pannello_galleria.webp"
N = int(sys.argv[2]) if len(sys.argv) > 2 else 256
K = 4                      # sovracampionamento per i bordi stondati
R, B, IN1, IN2 = 20, 1, 5, 6


def hexc(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32)


C0, C1 = hexc("2a1f15"), hexc("1a130c")
BORDER, RING, LINE = hexc("b8914a"), hexc("1d150e"), hexc("c9a35c")
S = N * K
yy, xx = (np.mgrid[0:S, 0:S].astype(np.float32) + 0.5) / K


def rr_inside(inset, radius):
    """Copertura (0/1 sul campione) del rettangolo stondato rientrato di `inset` px con raggio `radius`."""
    x0 = y0 = inset
    x1 = y1 = N - inset
    r = max(radius, 0.0)
    cx = np.clip(xx, x0 + r, x1 - r)
    cy = np.clip(yy, y0 + r, y1 - r)
    d = np.hypot(xx - cx, yy - cy)
    return ((xx >= x0) & (xx <= x1) & (yy >= y0) & (yy <= y1) & (d <= r)).astype(np.float32)


# sfumatura radiale (in coordinate normalizzate: si stira con il pannello come il CSS in percentuale)
u = (xx / N - 0.5) / 1.2
v = (yy / N) / 0.9
t = np.clip(np.hypot(u, v) / 0.7, 0, 1)[..., None]
grad = C0 * (1 - t) + C1 * t
outer = rr_inside(0, R)
inner_b = rr_inside(B, R - B)
ring5 = rr_inside(B + IN1, R - B - IN1)
ring6 = rr_inside(B + IN2, R - B - IN2)
col = grad.copy()
m6 = (inner_b - ring6)[..., None]          # fascia di 6 px dentro il bordo: riga dorata velata
col = col * (1 - m6 * 0.35) + LINE * (m6 * 0.35)
m5 = (inner_b - ring5)[..., None]          # i primi 5 px: fascia scura piena (la riga dorata resta al sesto)
col = col * (1 - m5) + RING * m5
mb = (outer - inner_b)[..., None]          # bordo esterno
col = col * (1 - mb) + BORDER * mb
rgba = np.dstack([col, outer * 255])
img = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA")
img = img.resize((N, N), Image.LANCZOS)
img.save(out, lossless=True)
print("ok", out, N)
