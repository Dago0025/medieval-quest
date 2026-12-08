"""Applica ritocchi.py a una cartella data/mappa_mondo gia' generata, senza rifare la crescita: bitmap regioni e regioni_auror,
pixel/origine/etichetta delle regioni toccate in mondo.json, SetOrigin nello startpos (castelli e porti controllati).

Uso: python3 applica_ritocchi.py <cartella mappa_mondo> <cartella geo>
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

import fase3_finale as F3
import proiezione as P
import ritocchi
from atlantide_confini import label_point, read_index, write_index

Image.MAX_IMAGE_PIXELS = None


def main(d, geo):
    mondo = json.load(open(os.path.join(d, 'mondo.json')))
    index_of = {r['id']: r['index'] for r in mondo['regions']}
    changed = set()
    for name in ('regioni.webp', 'regioni_auror.webp'):
        lab = read_index(os.path.join(d, name))
        changed |= ritocchi.apply(lab, index_of, geo)
        write_index(os.path.join(d, name), lab)
        if name == 'regioni.webp':
            base = lab
    S = P.STARTPOS_SCALE
    sp = open(os.path.join(d, 'startpos_mondo.txt'), encoding='latin-1').read().replace('\r\n', '\n').split('\n')
    castles = {l.split('\t')[1]: (int(l.split('\t')[2]) // S, int(l.split('\t')[3]) // S) for l in sp if l.startswith('SetCastle::')}
    objs = ndimage.find_objects(base.astype(np.int32))
    info = {}
    for rid in changed:
        i = index_of[rid]
        s = objs[i - 1]
        m = base[s] == i
        px, py, _ = F3.pole(m)
        cx, cy = castles[rid]
        if base[cy, cx] != i:
            raise SystemExit('castello di %s fuori dalla regione' % rid)
        info[rid] = ([px + s[1].start, py + s[0].start], int(m.sum()), label_point(m, s[1].start, s[0].start, cx, cy))
    for r in mondo['regions']:
        if r['id'] in info:
            r['origin'], r['pixels'], r['label'] = info[r['id']]
    json.dump(mondo, open(os.path.join(d, 'mondo.json'), 'w'))
    out = []
    for l in sp:
        f = l.split('\t')
        if l.startswith('SetOrigin::') and f[1] in info:
            ox, oy = info[f[1]][0]
            l = 'SetOrigin::\t%s\t%d\t%d' % (f[1], ox * S + S // 2, oy * S + S // 2)
        out.append(l)
    while out and out[-1] == '':
        out.pop()
    open(os.path.join(d, 'startpos_mondo.txt'), 'w', encoding='latin-1', newline='\r\n').write('\n'.join(out) + '\n')
    print('regioni ritoccate', sorted(changed), info)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
