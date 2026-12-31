#!/usr/bin/env python3
"""comparer_allure.py avant.json apres.json : ce qui a changé dans la façon de bouger (fichiers de allure.gd).

Pour chaque couloir : le plus grand écart de place au même instant, la distance parcourue, la hauteur atteinte et la part
du temps au sol, avant puis après. « CHANGE » dès qu'un joueur pourrait le sentir : 10 cm d'écart, ou 5 % du temps au sol.
Finit avec le code 1 si quelque chose change : c'est à dire, pas à cacher dans un réglage.
"""
import json, math, sys

ECART_M, SOL = 0.10, 0.05


def resume(suite):
    return suite[-1][2], max(p[1] for p in suite), sum(p[3] for p in suite) / len(suite)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    a, b = (json.load(open(f, encoding="utf8")) for f in sys.argv[1:])
    print(f"avant : {a['moteur']} ; après : {b['moteur']}")
    changes = 0
    for qui in ("heros", "ennemi"):
        for nom, avant in a[qui].items():
            apres = b[qui].get(nom)
            if apres is None or len(apres) != len(avant):
                sys.exit(f"{qui}, {nom} : les deux fichiers ne se comparent pas")
            ecart = max(math.dist(p[:3], q[:3]) for p, q in zip(avant, apres))
            (z1, y1, s1), (z2, y2, s2) = resume(avant), resume(apres)
            change = ecart > ECART_M or abs(s1 - s2) > SOL
            changes += change
            print(f"{'CHANGE' if change else 'pareil'}  {qui:6} {nom:22} écart {ecart:6.3f} m ; loin {z1:6.2f} -> {z2:6.2f} ; "
                  f"haut {y1:6.2f} -> {y2:6.2f} ; au sol {100 * s1:3.0f} -> {100 * s2:3.0f} %")
    print(f"--- {changes} couloir(s) où la façon de bouger change")
    sys.exit(1 if changes else 0)


if __name__ == "__main__":
    main()
