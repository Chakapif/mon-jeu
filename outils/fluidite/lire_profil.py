#!/usr/bin/env python3
"""lire_profil.py : les vingt scripts qui prennent le plus de temps sur le fil principal.

  python3 -I outils/fluidite/lire_profil.py passage1.txt [passage2.txt passage3.txt]

Lit les sorties de profil.sh. Le temps d'un script est son temps propre : ce qu'il fait lui-même, appels à Godot
compris (move_and_slide compte donc pour le script qui l'appelle), sans les autres scripts qu'il appelle.
Avec plusieurs passages : la valeur du milieu, puis la plus petite et la plus grande.
"""
import collections, re, statistics, sys

IMAGE = re.compile(r"FRAME: total: ([\d.eE+-]+) script: ([\d.eE+-]+)")
QUI = re.compile(r"\d+:(res://\S+?)::(\d+)::(.+)")
COMBIEN = re.compile(r"total: ([\d.eE+-]+)/.*self: ([\d.eE+-]+)/.*tcalls: (\d+)")


def lire(chemin):
    """Ne garde que les images prises entre DEBUT et FIN."""
    images, courante, nom, dedans = [], None, None, False
    with open(chemin, errors="replace") as f:
        for l in f:
            if l.startswith("DEBUT"):
                dedans = True
            elif l.startswith("FIN"):
                dedans = False
            if m := IMAGE.match(l):
                courante = {"total": float(m[1]), "scripts": float(m[2]), "f": {}} if dedans else None
                if courante:
                    images.append(courante)
            elif courante is not None:
                if m := QUI.match(l):
                    nom = (m[1].removeprefix("res://scripts/").removeprefix("res://"), m[3].strip())
                elif nom and (m := COMBIEN.search(l)):
                    a = courante["f"].setdefault(nom, [0.0, 0.0, 0])
                    a[0] += float(m[1]); a[1] += float(m[2]); a[2] += int(m[3])
                    nom = None
    if len(images) < 30:
        sys.exit(f"{chemin} : {len(images)} images entre DEBUT et FIN, trop peu pour conclure")
    n = len(images)
    fichiers, fonctions = collections.Counter(), collections.defaultdict(lambda: [0.0, 0.0])
    for i in images:
        for (fichier, fonction), (_, propre, appels) in i["f"].items():
            fichiers[fichier] += 1000 * propre / n
            fonctions[fichier, fonction][0] += 1000 * propre / n
            fonctions[fichier, fonction][1] += appels / n
    return {"n": n, "total": 1000 * sum(i["total"] for i in images) / n, "scripts": 1000 * sum(i["scripts"] for i in images) / n,
            "fichiers": fichiers, "fonctions": fonctions}


def trois(valeurs):
    return f"{statistics.median(valeurs):.3f} ({min(valeurs):.3f} à {max(valeurs):.3f})"


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    passages = [lire(c) for c in sys.argv[1:]]
    print(f"{len(passages)} passage(s), {'+'.join(str(p['n']) for p in passages)} images. En ms par image, milieu (moins, plus).")
    print("image entière", trois([p["total"] for p in passages]), "; scripts", trois([p["scripts"] for p in passages]))
    tous = {f for p in passages for f in p["fichiers"]}
    for f in sorted(tous, key=lambda f: -statistics.median(p["fichiers"][f] for p in passages))[:20]:
        print(f"  {trois([p['fichiers'][f] for p in passages])}  {f}")
        qui = {k for p in passages for k in p["fonctions"] if k[0] == f}
        for k in sorted(qui, key=lambda k: -statistics.median(p["fonctions"][k][0] for p in passages))[:3]:
            ms = statistics.median(p["fonctions"][k][0] for p in passages)
            if ms >= 0.02:
                print(f"        {ms:.3f}  {k[1]}, {statistics.median(p['fonctions'][k][1] for p in passages):.1f} appels")


if __name__ == "__main__":
    main()
