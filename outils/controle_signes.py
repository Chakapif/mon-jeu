"""Refuse, dans nos signes gravés, toute lettre runique connue et toute croix.

Les outils qui dessinent des signes appellent verifier() avant d'écrire leur image. Pour relire
d'un coup toutes les listes du jeu, sans rien dessiner :

    python3 outils/controle_signes.py

Un signe est une liste de lignes brisées, en points (x, y), y vers le haut. Il est comparé à chaque
forme à l'endroit, à l'envers et en miroir, sans tenir compte de sa taille. Le contrôle ne remplace pas l'œil :
regarder aussi le signe en tout petit, et à côté de ses voisins. Il faut numpy.
"""
import json
import os
import re
import sys

import numpy as np

ICI = os.path.dirname(os.path.abspath(__file__))
# Les formes à ne pas dessiner, dans un carré de 0 à 1 : x de gauche à droite, y de bas en haut.
FORMES = {
    "f": [[(0, 0), (0, 1)], [(0, .35), (1, .75)], [(0, .6), (1, 1)]],
    "u": [[(0, 0), (0, 1), (1, .65), (1, 0)]],
    "th": [[(0, 0), (0, 1)], [(0, .78), (1, .5), (0, .22)]],
    "a": [[(0, 0), (0, 1), (1, .72)], [(0, .68), (1, .4)]],
    "a large": [[(0, 0), (0, 1), (1, .62)], [(0, .46), (1, .08)]],
    "r": [[(0, 0), (0, 1), (.9, .76), (0, .5), (1, 0)]],
    "k": [[(1, 1), (0, .5), (1, 0)]],
    "g": [[(0, 0), (1, 1)], [(0, 1), (1, 0)]],
    "w": [[(0, 0), (0, 1), (1, .75), (0, .5)]],
    "h": [[(0, 0), (0, 1)], [(1, 0), (1, 1)], [(0, .65), (1, .35)]],
    "h double": [[(0, 0), (0, 1)], [(1, 0), (1, 1)], [(0, .75), (1, .5)], [(0, .5), (1, .25)]],
    "n": [[(.5, 0), (.5, 1)], [(0, .65), (1, .38)]],
    "j": [[(.45, 1), (0, .7), (.45, .4)], [(.55, .6), (1, .3), (.55, 0)]],
    "ei": [[(1, .75), (.5, 1), (.5, 0), (0, .25)]],
    "p": [[(1, 1), (.5, .72), (0, 1), (0, 0), (.5, .28), (1, 0)]],
    "z": [[(.5, 0), (.5, 1)], [(0, 1), (.5, .55), (1, 1)]],
    "s": [[(1, 1), (0, .62), (1, .38), (0, 0)]],
    "s droit": [[(0, 0), (0, .65), (1, .35), (1, 1)]],
    "t": [[(.5, 0), (.5, 1)], [(0, .68), (.5, 1), (1, .68)]],
    "b": [[(0, 0), (0, 1), (1, .76), (0, .5), (1, .25), (0, 0)]],
    "e": [[(0, 0), (0, 1), (.5, .72), (1, 1), (1, 0)]],
    "m": [[(0, 0), (0, 1), (1, .6)], [(1, 0), (1, 1), (0, .6)]],
    "l": [[(0, 0), (0, 1), (1, .7)]],
    "ng": [[(.5, 1), (0, .5), (.5, 0), (1, .5), (.5, 1)]],
    "o": [[(0, 0), (1, .62), (.5, 1), (0, .62), (1, 0)]],
    "d": [[(0, 0), (0, 1), (1, 0), (1, 1), (0, 0)]],
    "croix": [[(.5, 0), (.5, 1)], [(0, .5), (1, .5)]],
    "croix haute": [[(.5, 0), (.5, 1)], [(0, .68), (1, .68)]],
    "croix coudée": [[(1, 1), (.5, 1), (.5, 0), (0, 0)], [(0, 1), (0, .5), (1, .5), (1, 0)]],
    "trois branches": [[(.5, .4), (.5, 1)], [(.5, .4), (0, 0)], [(.5, .4), (1, 0)]],
}
# L'écart sous lequel deux formes se confondent. Nos signes sont à .23 et plus, une lettre usée à .12 au plus.
PROCHE = .17
PENTE = .25                     # ce que compte la pente d'un trait, à côté de sa place
SENS = {"à l'endroit": (1, 1), "à l'envers": (-1, -1), "en miroir": (-1, 1), "à l'envers, en miroir": (1, -1)}


def _points(lignes):
    """Le signe en points serrés, ramené à un carré de côté 1 autour de 0, avec la pente du trait."""
    tout = np.concatenate([np.asarray(l, float) for l in lignes])
    bas, cote = tout.min(0), np.ptp(tout, 0)
    # Un trait seul n'a pas de largeur : on ne l'étire pas.
    cote = np.where(cote < .15 * cote.max(), cote.max(), cote)
    points = []
    for ligne in lignes:
        p = (np.asarray(ligne, float) - bas - np.ptp(tout, 0) / 2) / cote
        for a, b in zip(p, p[1:]):
            n = max(2, int(np.hypot(*(b - a)) / .03) + 1)
            angle = 2 * np.arctan2(*(b - a)[::-1])          # une direction, sans sens
            pente = PENTE * np.array([np.cos(angle), np.sin(angle)])
            points.append(np.hstack([a + (b - a) * np.linspace(0, 1, n)[:, None], np.tile(pente, (n, 1))]))
    return np.concatenate(points)


def _ecart(a, b):
    """L'écart moyen du tiers le moins bien couvert : un trait en trop ou en moins suffit à distinguer."""
    d = np.sqrt(((a[:, None] - b[None]) ** 2).sum(-1))
    return max(np.sort(m)[-len(m) // 3:].mean() for m in (d.min(0), d.min(1)))


def ressemblance(signe):
    """(écart, forme, sens) de la forme interdite la plus proche."""
    p = _points(signe)
    return min((_ecart(p * (*sens, 1, sens[0] * sens[1]), _points(forme)), nom, dit)
               for nom, forme in FORMES.items() for dit, sens in SENS.items())


def verifier(signes, d_ou=""):
    """signes : {nom: signe}. Arrête l'outil si l'un d'eux est une forme interdite."""
    mauvais = []
    for nom, signe in signes.items():
        ecart, forme, sens = ressemblance(signe)
        if ecart < PROCHE:
            mauvais.append(f"  {d_ou}{nom} : trop proche de « {forme} » {sens} (écart {ecart:.3f})")
    if mauvais:
        raise SystemExit("Signes à redessiner, voir outils/controle_signes.py :\n" + "\n".join(mauvais))


def _toutes_les_listes():
    import motifs_graves
    sys.argv = [sys.argv[0]]
    import signes_halo
    noms = {n: m for n, m in vars(motifs_graves).items() if n.isupper() and n != "MOTIFS"}
    yield "motifs_graves.py, ", noms
    yield "signes_halo.py, ", {f"signe {i + 1}": signes_halo.en_lignes(s) for i, s in enumerate(signes_halo.SIGNES)}
    script = open(os.path.join(ICI, "..", "scripts", "runes_boss.gd"), encoding="utf-8").read()
    corps = re.sub(r"#.*", "", re.search(r"const TRAITS := \[\n(.*?)\n\]", script, re.S).group(1))
    traits = json.loads("[" + corps.strip().rstrip(",") + "]")
    yield "runes_boss.gd, ", {f"signe {i + 1}": [[(a, b), (c, d)] for a, b, c, d in s] for i, s in enumerate(traits)}


if __name__ == "__main__":
    # Le contrôle se contrôle : chaque forme doit se faire refuser elle-même, un peu usée et étirée.
    hasard = np.random.default_rng(1)
    for nom, forme in FORMES.items():
        usee = [[(x * .55 + hasard.normal(0, .02), y + hasard.normal(0, .02)) for x, y in l] for l in forme]
        if ressemblance(usee)[0] >= PROCHE:
            raise SystemExit(f"Le contrôle laisse passer « {nom} ».")
    for d_ou, signes in _toutes_les_listes():
        for nom, signe in signes.items():
            print("%-40s %.3f  %s %s" % (d_ou + nom, *ressemblance(signe)))
        verifier(signes, d_ou)
    print("Aucune forme interdite.")
