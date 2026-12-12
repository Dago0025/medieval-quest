"""Scarica a strisce le righe <r0>..<r1> di un raster Natural Earth 10m non compresso (ADR-204).

Uso: python3 scarica_raster.py SR_HR 1080 8700   e   python3 scarica_raster.py NE1_HR_LC 1080 8700
Da raw.githubusercontent.com/nvkelso/natural-earth-raster (pubblico dominio): legge l'intestazione TIFF e chiede solo i
byte delle righe che servono (richieste Range). Scrive <nome>_r<riga>_w21600_c<canali>.raw per dipingi_v2.py.
"""
import struct, urllib.request, sys
URL = 'https://raw.githubusercontent.com/nvkelso/natural-earth-raster/master/10m_rasters/%s/%s.tif'
def rng(url, a, b):
    r = urllib.request.Request(url, headers={'Range': 'bytes=%d-%d' % (a, b)})
    return urllib.request.urlopen(r, timeout=300).read()
name, r0, r1 = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])  # es. SR_HR 1080 8700 (righe da 72N a 55S)
url = URL % (name, name)
h = rng(url, 0, 15); ifd = struct.unpack('<I', h[4:8])[0]
n = struct.unpack('<H', rng(url, ifd, ifd + 1))[0]
ent = rng(url, ifd + 2, ifd + 2 + 12 * n); tags = {}
for i in range(n):
    t, ty, c, v = struct.unpack('<HHII', ent[i * 12:i * 12 + 12]); tags[t] = (ty, c, v)
W = tags[256][2]; spp = tags.get(277, (0, 0, 1))[2]; assert tags[259][2] == 1
rps = tags[278][2]; ty, cnt, off = tags[273]
offs = struct.unpack('<%dI' % cnt, rng(url, off, off + 4 * cnt - 1))
rowbytes = W * spp; s0, s1 = r0 // rps, (r1 - 1) // rps
a = offs[s0]; b = offs[s1] + rps * rowbytes - 1
assert all(offs[i + 1] - offs[i] == rps * rowbytes for i in range(s0, s1))
data = bytearray(); step = 32 * 1024 * 1024; p = a
while p <= b:
    data += rng(url, p, min(b, p + step - 1)); p += step
open('%s_r%d_w%d_c%d.raw' % (name, s0 * rps, W, spp), 'wb').write(bytes(data)); print(name, len(data) / 1e6)
