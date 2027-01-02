# Tire les rendus Cap3D d'un objet (sous-zip lu par plage) ; renvoie {nom: octets}.
import sys, io, zipfile, struct, zlib
sys.path.insert(0, __file__.rsplit("/", 1)[0])
from distant import Distant
BASE = "https://huggingface.co/datasets/tiange/Cap3D/resolve/main/RenderedImage_perobj_zips/compressed_imgs_perobj_%03d.zip"
_d = {}
def rendus(rec, garder=None):
    z = rec["z"]
    if z not in _d: _d[z] = Distant(BASE % z)
    f = _d[z]
    tete = f.plage(rec["off"], 30)
    meth = struct.unpack("<H", tete[8:10])[0]
    n, m = struct.unpack("<HH", tete[26:30])
    data = f.plage(rec["off"] + 30 + n + m, rec["taille"])
    if meth == 8: data = zlib.decompress(data, -15)
    zz = zipfile.ZipFile(io.BytesIO(data))
    out = {}
    for nm in zz.namelist():
        base = nm.rsplit("/", 1)[-1]
        if garder is None or base in garder: out[base] = zz.read(nm)
    return out
if __name__ == "__main__":
    import json
    rec = json.loads(sys.argv[1]); r = rendus(rec)
    for k in sorted(r): print(k, len(r[k]))
