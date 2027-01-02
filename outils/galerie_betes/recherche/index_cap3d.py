# uid -> (zip, nom, décalage, taille) depuis les répertoires centraux des zips Cap3D (sans tout télécharger).
import sys, json, zipfile, struct
sys.path.insert(0, sys.argv[0].rsplit("/", 1)[0])
from distant import Distant
from concurrent.futures import ThreadPoolExecutor
BASE = "https://huggingface.co/datasets/tiange/Cap3D/resolve/main/RenderedImage_perobj_zips/compressed_imgs_perobj_%03d.zip"
def un(i):
    f = Distant(BASE % i, bloc=4 << 20); z = zipfile.ZipFile(f)
    return [(i, zi.filename, zi.header_offset, zi.compress_size, len(zi.filename.encode()) , zi.flag_bits) for zi in z.infolist()]
out = open(sys.argv[1], "w")
with ThreadPoolExecutor(8) as ex:
    for rows in ex.map(un, range(int(sys.argv[2]), int(sys.argv[3]))):
        for r in rows:
            uid = r[1].rsplit("/", 1)[-1].replace(".zip", "")
            out.write(json.dumps(dict(uid=uid, z=r[0], nom=r[1], off=r[2], taille=r[3])) + "\n")
        print("zip", rows[0][0] if rows else "?", len(rows), flush=True)
