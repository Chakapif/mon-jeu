"""Images de galerie de Cethiel HD, à partir des photos du jeu (cethiel_hd_photos.gd) :
chaque cadrage, l'ancienne à gauche et la nouvelle à droite, 200 Ko au plus chacune.
    python3 outils/dragons/cethiel_hd_galerie.py <dossier des photos> <galerie>"""
import os
import sys

from PIL import Image, ImageDraw

photos, galerie = sys.argv[1], sys.argv[2]
os.makedirs(galerie, exist_ok=True)
CADRAGES = [("1_trois_quarts", "jour_trois_quarts"), ("2_profil", "jour_profil"), ("3_arriere", "jour_arriere"),
            ("4_tete", "jour_tete"), ("5_en_marche", "jour_marche"), ("6_nuit", "nuit_trois_quarts"), ("7_nuit_tete", "nuit_tete")]


def reduire(im, chemin):
    for q in (88, 82, 76, 70, 62, 55):
        im.save(chemin, quality=q)
        if os.path.getsize(chemin) <= 200_000:
            return
    im.resize((im.width * 3 // 4, im.height * 3 // 4), Image.LANCZOS).save(chemin, quality=70)


for nom, base in CADRAGES:
    paire = [os.path.join(photos, "%s_%s.png" % (base, c)) for c in ("avant", "apres")]
    if not all(os.path.exists(p) for p in paire):
        print("ECHEC : photo absente pour", nom)
        continue
    a, b = (Image.open(p).convert("RGB") for p in paire)
    w, h = 800, 450
    o = Image.new("RGB", (w * 2 + 8, h), (20, 20, 20))
    o.paste(a.resize((w, h), Image.LANCZOS), (0, 0))
    o.paste(b.resize((w, h), Image.LANCZOS), (w + 8, 0))
    d = ImageDraw.Draw(o)
    for x, t in ((10, "Cethiel aujourd'hui"), (w + 18, "Cethiel HD")):
        d.rectangle((x - 4, 6, x + 7 * len(t) + 4, 22), fill=(0, 0, 0))
        d.text((x, 8), t, fill=(255, 230, 120))
    reduire(o, os.path.join(galerie, nom + ".jpg"))
    print("galerie :", nom, os.path.getsize(os.path.join(galerie, nom + ".jpg")) // 1000, "Ko")
