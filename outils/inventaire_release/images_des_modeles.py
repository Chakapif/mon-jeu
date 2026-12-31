#!/usr/bin/env python3
"""images_des_modeles.py — Un modèle dont le « .import » est dans le dépôt y a-t-il aussi ses images ?

    python3 -I outils/inventaire_release/images_des_modeles.py [arbre] [--contre origin/main] [--tout]

Godot tire du .glb les images qu'il contient et les écrit à côté (« osric_couleur.webp »). Avec le
« .import » dans le dépôt mais sans ces images, une copie qui reprend un import déjà fait ne les
refait pas : le modèle ne se charge plus, et disparaît du jeu (le 31/12 : 16 modèles). Sans
« .import », Godot réimporte tout, et les images avec.

Lit le dépôt git où il est lancé, sans Godot et sans rien écrire. [arbre] : un commit, une branche
ou un arbre (HEAD d'office). Seuls les modèles touchés depuis --contre sont lus ; --tout : tous
(une dizaine de secondes). Sort en 0 si tout va, en 1 en nommant les modèles, en 2 s'il ne peut pas lire.
"""
import json
import re
import struct
import subprocess
import sys

IMAGES = ("png", "jpg", "jpeg", "webp")
EXTRAIRE = "gltf/embedded_image_handling=1"  # « Extract Textures », le réglage d'office de Godot


def git(*mots):
    fini = subprocess.run(["git", *mots], capture_output=True)
    if fini.returncode > 1:  # 1 : « git grep » n'a rien trouvé
        raise RuntimeError(fini.stderr.decode(errors="replace").strip()[:200])
    return fini.stdout.decode(errors="replace")


def simple(chemin):
    """Godot remplace ce qu'un nom de fichier ne supporte pas : on compare sans ces signes."""
    return re.sub(r"[^\w/]", "_", chemin)


def base(chemin):
    """« a/b.gltf.glb » → « a/b » : le début du nom de ses images."""
    dossier, _, nom = chemin.rpartition("/")
    return dossier + "/" + nom.split(".")[0]


def images_du_modele(arbre, glb):
    """Les noms des images contenues dans ce .glb : seul son en-tête est lu."""
    lecture = subprocess.Popen(["git", "cat-file", "blob", "%s:%s" % (arbre, glb)],
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    try:
        debut = lecture.stdout.read(20)
        if debut[:4] != b"glTF":
            return []
        fiche = json.loads(lecture.stdout.read(struct.unpack("<I", debut[12:16])[0]))
    finally:
        lecture.stdout.close()
        lecture.kill()
        lecture.wait()
    return [image.get("name") or str(rang) for rang, image in enumerate(fiche.get("images", []))
            if "bufferView" in image or str(image.get("uri", "")).startswith("data:")]


def main():
    mots = sys.argv[1:]
    tout = "--tout" in mots
    contre = mots[mots.index("--contre") + 1] if "--contre" in mots else "origin/main"
    libres = [m for i, m in enumerate(mots) if not m.startswith("--") and (i == 0 or mots[i - 1] != "--contre")]
    arbre = libres[0] if libres else "HEAD"
    fichiers = set(git("ls-tree", "-r", "--name-only", "-z", arbre).split("\0"))
    voulus = [l.split(":", 1)[1] if ":" in l else l
              for l in git("grep", "-lF", EXTRAIRE, arbre, "--", "*.glb.import").splitlines()]
    modeles = sorted(v[:-len(".import")] for v in voulus if v[:-len(".import")] in fichiers)
    if not tout:
        touches = {base(f) for f in git("diff", "--name-only", "-z", contre, arbre, "--", "*.glb", "*.import",
                                        *("*." + e for e in IMAGES)).split("\0") if f}
        # Une image s'appelle « modèle_nom » : le modèle est touché si le début du nom est le sien.
        modeles = [m for m in modeles if any(t == base(m) or t.startswith(base(m) + "_") for t in touches)]
    la = {simple(f.rpartition(".")[0]) for f in fichiers if f.rpartition(".")[2].lower() in IMAGES}
    mauvais = 0
    for glb in modeles:
        absentes = [n for n in images_du_modele(arbre, glb)
                    if simple(base(glb) + "_" + n) not in la
                    and simple(base(glb) + "_" + (n.rpartition(".")[0] or n)) not in la]
        if absentes:
            mauvais += 1
            print("MODELE SANS SES IMAGES : %s (il en manque %d : %s%s)" % (
                glb, len(absentes), ", ".join(absentes[:3]), "…" if len(absentes) > 3 else ""))
    print("IMAGES DES MODELES : %d modèles lus%s, %d sans leurs images" % (
        len(modeles), "" if tout else " (touchés)", mauvais))
    return 1 if mauvais else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError, OSError, IndexError) as erreur:
        print("images des modèles : lecture impossible (%s)" % erreur)
        sys.exit(2)
