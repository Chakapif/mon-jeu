"""matieres_roches.py <dossier des images> <sortie> <nom>=<image>:<saturation>:<clarté>… : prépare des roches Poly Haven.

Rend <nom>.webp (couleur assagie, creux et bosses dans l'alpha, tirés de la clarté) et <nom>_relief.webp.
Les images : <image>_diff.jpg et <image>_nor_gl.jpg, en 1K.
"""
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

source, sortie = sys.argv[1:3]
for mot in sys.argv[3:]:
    nom, reste = mot.split('=')
    image, saturation, clarte = reste.split(':')
    c = np.asarray(Image.open(f'{source}/{image}_diff.jpg').convert('RGB'), np.float32) / 255
    gris = (c * [0.3, 0.55, 0.15]).sum(-1)
    # Les grandes taches claires ou sombres s'effacent : sinon l'image se répète à l'œil.
    fond = gaussian_filter(gris, 90, mode='wrap')
    c = (gris[..., None] + (c - gris[..., None]) * float(saturation)) * (gris.mean() / fond)[..., None] * float(clarte)
    h = gris - gaussian_filter(gris, 22, mode='wrap')
    bas, haut = np.percentile(h, [2, 98])
    h = ((h - bas) / (haut - bas)).clip(0, 1)
    rgba = (np.dstack([c, h]).clip(0, 1) * 255).round().astype(np.uint8)
    Image.fromarray(rgba, 'RGBA').save(f'{sortie}/{nom}.webp', quality=78, alpha_quality=60, method=5, exact=True)
    Image.open(f'{source}/{image}_nor_gl.jpg').convert('RGB').resize((512, 512), Image.LANCZOS).save(f'{sortie}/{nom}_relief.webp', quality=88, method=5)
    print(nom, [os.path.getsize(f'{sortie}/{nom}{s}.webp') // 1024 for s in ('', '_relief')], 'Ko, clarté moyenne', round(float(c.mean()), 3))
