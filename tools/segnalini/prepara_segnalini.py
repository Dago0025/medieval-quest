"""Segnalini dipinti della mappa (ADR-203): prepara le immagini fisse dai dipinti di AI Playground.

Uso:  python tools/segnalini/prepara_segnalini.py <cartella AI-Playground/media/segnalini> [<uscita>]
Uscita predefinita: data/segnalini/ (WebP, ADR-173) e data/segnalini/segnalini.cfg con le misure che legge PaintedTokens.

Ingressi (nomi dei file generati l'11/12/2026): S01_stendardo, S03_cornice_sottile, S06_fiamma_navale, S08_anello_filigrana,
S09_ovale_agente, S11_ancora, S12_cima_sottile, E1..E6 (oggetti degli agenti).
Lo stendardo e la fiamma escono in due strati: la stoffa pallida gia' composta e la «tinta» (R = ombra, G = lucido,
alfa = copertura della stoffa) che il gioco moltiplica per il colore della fazione e posa dal basso (stendardo) o da
sinistra (fiamma) fino al riempimento.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DEFAULT = os.path.join(HERE, '..', '..', 'data', 'segnalini')
BRASS_DARK = np.array([0x6e, 0x52, 0x1e], float)
BRASS = np.array([0xd9, 0xb3, 0x54], float)
BRASS_LIGHT = np.array([0xff, 0xee, 0xb4], float)
OUTLINE = np.array([0x12, 0x0b, 0x06], float)


def save(img, out, name):
    img.save(os.path.join(out, name + '.webp'), 'WEBP', quality=90, method=6)
    imp = os.path.join(out, name + '.webp.import')
    if not os.path.exists(imp):
        open(imp, 'w').write('[remap]\n\nimporter="keep"\n')


def cut_black(path, thr=34, blur=1.0, hole=False):
    im = Image.open(path).convert('RGB')
    a = np.asarray(im, float)
    mx = a.max(axis=2)
    solid = Image.fromarray(np.where(mx > thr, 255, 0).astype(np.uint8), 'L').copy()
    w, h = solid.size
    for seed in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0), (w // 2, h - 1), (0, h // 2), (w - 1, h // 2)]:
        if solid.getpixel(seed) == 0:
            ImageDraw.floodfill(solid, seed, 128)
    if hole and solid.getpixel((w // 2, h // 2)) == 0:
        ImageDraw.floodfill(solid, (w // 2, h // 2), 128)
    alpha = np.where(np.asarray(solid) == 128, 0, 255).astype(np.uint8)
    soft = np.clip((mx - thr * 0.6) / (thr * 1.4), 0, 1) * 255
    alpha = np.minimum(alpha, np.maximum(soft, np.asarray(Image.fromarray(alpha).filter(ImageFilter.MinFilter(9)), float))).astype(np.uint8)
    am = Image.fromarray(alpha).filter(ImageFilter.GaussianBlur(blur))
    out = im.convert('RGBA')
    out.putalpha(am)
    return out.crop(am.point(lambda v: 255 if v > 20 else 0).getbbox())


def thin_frame(path, rin_new, rout, erase_top=False):
    """Cornice generata con la fascia assottigliata (rimappatura radiale): (immagine, cx, cy, ax, ay del foro)."""
    import cv2
    from scipy import ndimage
    c = cut_black(path, 52, hole=True)
    a = np.asarray(c).astype(np.float32)
    al = a[..., 3]
    lab, _ = ndimage.label(al < 60)
    h, w = al.shape
    ys, xs = np.nonzero(lab == lab[h // 2, w // 2])
    cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
    ax, ay = (xs.max() - xs.min()) / 2, (ys.max() - ys.min()) / 2
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dx, dy = (xx - cx) / ax, (yy - cy) / ay
    rho = np.sqrt(dx * dx + dy * dy) + 1e-6
    src = np.where(rho >= rout, rho, 1 + (rho - rin_new) * (rout - 1) / (rout - rin_new))
    k = src / rho
    out = cv2.remap(a, (cx + (xx - cx) * k).astype(np.float32), (cy + (yy - cy) * k).astype(np.float32), cv2.INTER_LINEAR,
                    borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    out[rho < rin_new - 0.004, 3] = 0
    if erase_top:
        ang = np.degrees(np.arctan2(dy, dx))
        out[(rho > rout * 0.985) & (np.abs(ang + 90) < 22), 3] = 0
    im = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGBA')
    bb = im.getchannel('A').getbbox()
    return im.crop(bb), cx - bb[0], cy - bb[1], ax * rin_new, ay * rin_new


def arch_frame(path):
    """Cornice ad arco del ritratto: (immagine, riquadro dell'apertura)."""
    im = Image.open(path).convert('RGB')
    a = np.asarray(im, float)
    mx = a.max(axis=2)
    solid = Image.fromarray(np.where(mx > 34, 255, 0).astype(np.uint8), 'L').copy()
    w, h = solid.size
    for seed in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0), (w // 2, h - 1)]:
        if solid.getpixel(seed) == 0:
            ImageDraw.floodfill(solid, seed, 128)
    if solid.getpixel((w // 2, h // 2)) == 0:
        ImageDraw.floodfill(solid, (w // 2, h // 2), 64)
    s = np.asarray(solid)
    alpha = np.where((s == 128) | (s == 64), 0, 255).astype(np.uint8)
    am = Image.fromarray(alpha).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.0))
    ys, xs = np.nonzero(s == 64)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    rgba = im.convert('RGBA')
    rgba.putalpha(am)
    bb = am.point(lambda v: 255 if v > 20 else 0).getbbox()
    return rgba.crop(bb), (box[0] - bb[0], box[1] - bb[1], box[2] - bb[0], box[3] - bb[1])


def banner_layers(path, height):
    """Stendardo bianco: strato pallido composto e strato di tinta (R ombra, G lucido, alfa stoffa)."""
    im = np.asarray(Image.open(path).convert('RGB'), float)
    mx = im.max(axis=2)
    solid = (mx > 30).astype(np.uint8) * 255
    ff = Image.fromarray(solid, 'L').copy()
    h, w = solid.shape
    for seed in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0), (w // 2, h - 1)]:
        if ff.getpixel(seed) == 0:
            ImageDraw.floodfill(ff, seed, 128)
    alpha = np.where(np.asarray(ff) == 128, 0, 255).astype(np.uint8)
    top = int(h * 0.14)
    alpha[:top][mx[:top] < 40] = 0
    alpha = np.asarray(Image.fromarray(alpha).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2)), float) / 255
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    sat = (mx - im.min(axis=2)) / np.maximum(mx, 1)
    gold = (sat > 0.28) & (r > g) & (g > b)
    cloth = np.asarray(Image.fromarray(((~gold) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5)), float) / 255
    ys, xs = np.nonzero(alpha > 0.5)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    rgb, alpha, cloth = im[y0:y1, x0:x1], alpha[y0:y1, x0:x1], cloth[y0:y1, x0:x1]
    lum = rgb.mean(axis=2) / 255.0
    pale = np.clip(np.stack([lum * 236, lum * 228, lum * 212], axis=2) * 1.02, 0, 255)
    pale_full = rgb * (1 - cloth[..., None]) + pale * cloth[..., None]
    shade = np.clip(lum / 0.86, 0, 1.15) ** 1.25 / 1.15
    spec = np.clip((lum - 0.9) / 0.1, 0, 1)
    pal = Image.fromarray(np.dstack([pale_full, alpha * 255]).astype(np.uint8), 'RGBA')
    tin = Image.fromarray(np.dstack([shade * 255, spec * 255, np.zeros_like(shade), cloth * alpha * 255]).astype(np.uint8), 'RGBA')
    k = height / pal.height
    size = (max(1, round(pal.width * k)), round(height))
    return pal.resize(size, Image.LANCZOS), tin.resize(size, Image.LANCZOS)


def pennant_layers(path, width):
    pen = cut_black(path)
    pen = pen.crop((0, 0, pen.width, int(pen.height * 0.36)))
    k = width / pen.width
    ph = pen.resize((int(pen.width * k), int(pen.height * k)), Image.LANCZOS)
    a = np.asarray(ph, float)
    rgb = a[..., :3]
    mx = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    cloth = ((mx - mn) / np.maximum(mx, 1) < 0.22) & (mx > 120)
    cloth = np.asarray(Image.fromarray((cloth * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), float) / 255
    lum = rgb.mean(axis=2) / 255.0
    pale = np.stack([lum * 236, lum * 228, lum * 212], axis=2)
    pal_rgb = rgb * (1 - cloth[..., None]) + pale * cloth[..., None]
    shade = np.clip(lum / 0.86, 0, 1.15) ** 1.2 / 1.15
    spec = np.clip((lum - 0.9) / 0.1, 0, 1)
    xs = np.nonzero(cloth.max(axis=0) > 0.5)[0]
    x0, x1 = (int(xs.min()), int(xs.max())) if len(xs) else (0, a.shape[1])
    row = a[int(a.shape[0] * 0.97), :, 3]
    cols = np.nonzero(row > 128)[0]
    run = [cols[0]] if len(cols) else [0]
    for c in cols[1:]:
        if c != run[-1] + 1:
            break
        run.append(c)
    pal = Image.fromarray(np.dstack([pal_rgb, a[..., 3]]).astype(np.uint8), 'RGBA')
    tin = Image.fromarray(np.dstack([shade * 255, spec * 255, np.zeros_like(shade), cloth * a[..., 3]]).astype(np.uint8), 'RGBA')
    return pal, tin, x0, x1, (run[0] + run[-1]) / 2


def grid(w, h, cx, cy):
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    dx, dy = xx + 0.5 - cx, yy + 0.5 - cy
    r = np.sqrt(dx * dx + dy * dy)
    return r, dx / np.maximum(r, 1e-6), dy / np.maximum(r, 1e-6)


def brass_ring(size, r_out, thick):
    r, ux, uy = grid(size[0], size[1], size[0] / 2, size[1] / 2)
    light = -(ux * 0.55 + uy * 0.83)
    inner = r_out - thick
    p = np.clip((r - inner) / thick, 0, 1)
    shade = np.clip(0.5 + 0.5 * np.cos(np.pi * (1 - p)) * light, 0, 1)
    dome = np.sin(np.pi * p)
    k = (0.12 + 0.88 * shade) * (0.5 + 0.5 * dome)
    img = BRASS_DARK + (BRASS - BRASS_DARK) * np.clip(k * 1.3, 0, 1)[..., None]
    gloss = np.clip((shade - 0.8) / 0.2, 0, 1) * dome ** 3
    img = img + (BRASS_LIGHT - img) * (0.55 * gloss)[..., None]
    lw = max(1.0, thick * 0.12)
    for line in (inner, r_out - lw):
        d = np.clip(1 - np.abs(r - line) / lw, 0, 1)[..., None]
        img = img * (1 - d) + OUTLINE * d
    a = np.clip(r_out - r, 0, 1) * np.clip(r - inner + 1, 0, 1)
    return Image.fromarray(np.dstack([np.clip(img, 0, 255), a * 255]).astype(np.uint8), 'RGBA')


def main(src, out):
    os.makedirs(out, exist_ok=True)
    P = lambda n: os.path.join(src, n + '.png')
    cfg = []
    fr, cx, cy, ax, ay = thin_frame(P('S08_anello_filigrana'), 1.12, 1.26, erase_top=True)
    fr = fr.resize((fr.width // 2, fr.height // 2), Image.LANCZOS)
    save(fr, out, 'cornice_castello')
    cfg.append('[cornice_castello]\ncx=%.2f\ncy=%.2f\nraggio=%.2f\n' % (cx / 2, cy / 2, ax / 2))
    fr, cx, cy, ax, ay = thin_frame(P('S09_ovale_agente'), 1.13, 1.30)
    fr = fr.resize((fr.width // 2, fr.height // 2), Image.LANCZOS)
    save(fr, out, 'cornice_agente')
    cfg.append('[cornice_agente]\ncx=%.2f\ncy=%.2f\nsemiasse_x=%.2f\nsemiasse_y=%.2f\n' % (cx / 2, cy / 2, ax / 2, ay / 2))
    fr, box = arch_frame(P('S03_cornice_sottile'))
    k = 0.5
    fr = fr.resize((int(fr.width * k), int(fr.height * k)), Image.LANCZOS)
    save(fr, out, 'cornice_ritratto')
    cfg.append('[cornice_ritratto]\napertura=Rect2(%.1f, %.1f, %.1f, %.1f)\n' % (box[0] * k, box[1] * k, (box[2] - box[0]) * k, (box[3] - box[1]) * k))
    pal, tin = banner_layers(P('S01_stendardo'), 420)
    save(pal, out, 'stendardo')
    save(tin, out, 'stendardo_tinta')
    cfg.append('[stendardo]\nstoffa_alto=0.06\nstoffa_basso=0.93\n')
    pal, tin, x0, x1, pole = pennant_layers(P('S06_fiamma_navale'), 420)
    save(pal, out, 'fiamma')
    save(tin, out, 'fiamma_tinta')
    cfg.append('[fiamma]\nstoffa_da=%d\nstoffa_a=%d\nasta_x=%.1f\n' % (x0, x1, pole))
    ring = cut_black(P('S12_cima_sottile'), hole=True)
    ring = ring.resize((ring.width // 2, ring.height // 2), Image.LANCZOS)
    save(ring, out, 'cima')
    cfg.append('[cima]\nraggio_interno=0.905\n')
    an = cut_black(P('S11_ancora'), 34)
    an = an.resize((an.width // 3, an.height // 3), Image.LANCZOS)
    save(an, out, 'ancora')
    for code, name, thr, rot in [('E1', 'emissario', 34, 0), ('E2', 'spia', 70, 0), ('E3', 'assassino', 34, -90),
                                 ('E4', 'vescovo', 34, 0), ('E5', 'principessa', 34, 0), ('E6', 'inquisitore', 40, -90)]:
        em = cut_black(P(code + '_' + name), thr)
        if rot:
            em = em.rotate(rot, expand=True, resample=Image.BICUBIC)
            em = em.crop(em.getchannel('A').getbbox())
        k = 220 / max(em.width, em.height)
        save(em.resize((int(em.width * k), int(em.height * k)), Image.LANCZOS), out, 'oggetto_' + name)
    # perla del grado, distintivo del porto, ombra morbida
    save(brass_ring((64, 64), 31, 30.99), out, 'perla')
    b = Image.new('RGBA', (160, 160), (0, 0, 0, 0))
    ImageDraw.Draw(b).ellipse([2, 2, 157, 157], fill=(0x1e, 0x5c, 0x86, 255))
    b.alpha_composite(brass_ring((160, 160), 79, 17))
    a2 = cut_black(P('S11_ancora'), 34)
    ah = 112
    a2 = a2.resize((int(a2.width * ah / a2.height), ah), Image.LANCZOS)
    b.alpha_composite(a2, (80 - a2.width // 2, 80 - ah // 2))
    save(b, out, 'porto')
    sh = Image.new('L', (128, 128), 0)
    ImageDraw.Draw(sh).ellipse([24, 24, 103, 103], fill=255)
    sh = sh.filter(ImageFilter.GaussianBlur(12))
    o = Image.new('RGBA', (128, 128), (0, 0, 0, 0))
    o.putalpha(sh)
    save(o, out, 'ombra')
    open(os.path.join(out, 'segnalini.cfg'), 'w', encoding='utf-8').write(
        '; Misure delle immagini dei segnalini dipinti (pixel delle immagini), scritte da tools/segnalini/prepara_segnalini.py\n\n' + '\n'.join(cfg))
    print('ok', out)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else OUT_DEFAULT)
