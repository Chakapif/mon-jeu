# recadre.py source_dossier sortie_dossier gauche haut droite bas cote : les images d'un modèle à plusieurs pièces sur une
# seule planche, réduites au carré d'une pièce (fractions de la planche, l'origine en haut à gauche) et à cote x cote pixels.
# python3 -I recadre.py scene/textures /tmp/quart 0 0 0.5 0.5 512
import os, sys
from PIL import Image
Image.MAX_IMAGE_PIXELS = None
src, dst = sys.argv[1], sys.argv[2]
g, h, d, b = map(float, sys.argv[3:7]); cote = int(sys.argv[7])
os.makedirs(dst, exist_ok=True)
for nom in sorted(os.listdir(src)):
    if nom.rsplit('.', 1)[-1].lower() not in ('png', 'jpg', 'jpeg'):
        continue
    i = Image.open(os.path.join(src, nom))
    w, t = i.size
    i = i.crop((round(g * w), round(h * t), round(d * w), round(b * t))).resize((cote, cote), Image.LANCZOS)
    i.save(os.path.join(dst, nom), quality=92) if nom.lower().endswith(('jpg', 'jpeg')) else i.save(os.path.join(dst, nom))
    print('RECADRE', nom, (w, t), '->', i.size)
