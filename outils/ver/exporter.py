"""Range les images et les modèles dans le jeu. python3 outils/ver/exporter.py [taille]"""
import os, shutil, sys
from PIL import Image
Z = os.path.join(os.environ["ATELIER"], ""); D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/boss_final/ver/"); N = int(sys.argv[1]) if len(sys.argv) > 1 else 1024
def ecrire(im, nom, q=88): im.convert("RGB").resize((N, N), Image.LANCZOS).save(D + nom + ".webp", quality=q, method=5)
for n in ("ecailles", "chair", "os"):
    for s in ("couleur", "relief", "orm"): ecrire(Image.open(f"{Z}sorties/{n}_{s}.png"), f"{n}_{s}", 93 if s == "relief" else 86)
d = Z + "telecharges/sandstone_cracks/"; a, r = Image.open(d + "AO.jpg").convert("L"), Image.open(d + "Rough.jpg").convert("L")
for n in ("pierre",): ecrire(Image.open(d + "Diffuse.jpg"), n + "_couleur", 86); ecrire(Image.open(d + "nor_gl.jpg"), n + "_relief", 93); ecrire(Image.merge("RGB", (a, r, a.point(lambda x: 0))), n + "_orm", 86)
for n in ("tete", "anneau", "petite_tete", "colonne_a", "colonne_b", "colonne_basse", "tambour", "rocher_a", "rocher_b", "rocher_c"): shutil.copy(f"{Z}sorties/{n}.glb", D + n + ".glb")
print(sum(os.path.getsize(D + f) for f in os.listdir(D)) // 1024, "Ko")
