"""Trois têtes du Ver à proposer, calculées : une vraie gueule de ver géant, ronde, plusieurs rangs de dents,
une peau plissée et usée, du volume même de profil. python3 outils/ver/gueules.py
Mêmes mesures que tete.glb : rayon 1 à l'arrière (z = -1, contre le premier anneau), l'avant vers +Z, le dos vers +Y.
Les modèles vont dans outils/ver/propositions/ (pas importés : .gdignore). Celle qui est choisie remplace
assets/boss_final/ver/tete.glb.

  lamproie : une ventouse évasée, plus large que le cou ; six rangs de dents en cercles jusqu'à la gorge.
  gouffre  : un tube profond derrière une lèvre épaisse, roulée comme un muscle ; quatre rangs de crocs en crochet.
  trois    : la lèvre ouverte en trois lobes retroussés, des dents sur chacun ; trois rangs plus bas dans la gorge."""
import os, sys
import numpy as np
ICI = os.path.dirname(os.path.abspath(__file__)); SORTIE = os.path.join(ICI, "propositions", "")
os.environ.setdefault("ATELIER", SORTIE)
sys.path.insert(0, ICI); sys.dont_write_bytecode = True
import fabriquer as F
from fabriquer import Bruit, Forme, doux, dent, PI
F.S = SORTIE
from scipy.ndimage import gaussian_filter1d as lisser

TOUR = 128


def profil(points, n):
    """Une courbe (z, r) lissée, en [param n] pas réguliers le long de son tracé."""
    p = np.asarray([(points[0][0] - .08, points[0][1])] + list(points), float); l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    s = np.linspace(0, l[-1], n); z, r = np.interp(s, l, p[:, 0]), np.interp(s, l, p[:, 1])
    z, r = lisser(z, n / 70, mode="nearest"), lisser(r, n / 70, mode="nearest"); return z, r, s / l[-1]


def plis(t, aigu=.55):
    """Des bourrelets ronds séparés par des sillons nets (aux entiers de t) : 0 au fond du sillon, 1 au sommet."""
    return np.abs(np.sin(PI * t)) ** aigu


def tete(nom, P):
    b, H = Bruit(P["graine"]), np.random.default_rng(P["graine"])
    z0, r0, q = profil(P["profil"], P["rangs"]); n = len(z0); k = int(np.argmin(np.abs(q - P["levre"])))  # la peau finit là
    gorge = int(np.argmax(z0))  # le haut de la lèvre : au-delà, on descend dans la gueule
    a = np.linspace(0, 2 * PI, TOUR + 1); I, A = np.meshgrid(np.arange(n), a, indexing="ij"); z, r = z0[I], r0[I]; Q = q[I]
    c = np.stack([np.cos(A), np.sin(A), z], -1); haut = np.sin(A)  # +1 sur le dos
    dehors = I <= gorge; dedans = ~dehors
    cou = doux(-1.0, -.75, z) * dehors  # pas de pli contre l'anneau : la couture ne se voit pas
    # Du volume de profil : le dos bombe, le dessous pend en bajoues.
    bosse = P["bosse"] * np.maximum(haut, 0) ** 2 * doux(-1, -.4, z) * doux(P["bosse_fin"], P["bosse_fin"] - .5, z) * dehors
    bajoue = P["bajoue"] * np.maximum(-haut, 0) ** 3 * doux(-.6, .1, z) * doux(.75, .35, z) * dehors
    r = r * (1 + bosse + bajoue)
    # Les lobes de la lèvre (trois) : ils avancent et s'écartent ; entre eux, une fente recule.
    if P.get("lobes"):
        m = np.cos(P["lobes"] * (A - PI / 2)); w = doux(P["lobes_de"], P["levre"], Q) * doux(1.0, .55, Q)
        z = z + w * (.24 * m - .08); r = r + w * .2 * m * np.where(dedans, .5, 1)
    # La peau : des plis en travers, serrés derrière la lèvre ; des sillons en long ; usée, griffée.
    t = z * P["plis"] + .9 * b(c * 1.3 + 4, 1, 3) + .25 * np.cos(A * 3 + 1)
    serre = doux(-.9, P["levre_z"], z); travers = plis(t * (1 + .8 * serre)); long = plis(A * P["sillons"] / (2 * PI) + .5 * b(c * 1.1 + 11, 1, 2), .35)
    rides = plis(z * 34 + 3 * b(c * 2.2 + 2, 1, 3), .7) * doux(.2, .5, b(c * 3 + 8, 1, 3) + .3)
    usure = doux(.0, .45, b(c * 1.6 + 20, 1, 4)); griffe = np.exp(-(b(c * np.array([2.6, 2.6, .8]) + 30, 1, 3) / .018) ** 2) * doux(.1, .5, b(c * 1.2 + 50, 1, 2))
    relief = (P["pli_fort"] * (1 + .6 * serre) * (travers - .7) + .035 * (long - .7) + .010 * (rides - .5) + .045 * b(c * 1.8, 1, 4) - .025 * griffe) * (dehors * (Q < P["levre"] + .02))
    r = r + relief * cou
    # La lèvre : des plis en étoile autour de la bouche, comme un muscle qui serre.
    levre = doux(P["levre"] - .08, P["levre"], Q) * doux(P["levre"] + .22, P["levre"] + .10, Q)
    etoile = plis(A * P["plis_levre"] / (2 * PI) + .6 * b(c * 1.4 + 70, 1, 2), .5)
    r = r + levre * (.05 * (etoile - .6) + .03 * b(c * 2.5 + 5, 1, 3)); z = z + levre * .035 * (etoile - .6)
    # Dans la gueule : des anneaux de muscle jusqu'à la gorge, qui se ferme dans le noir.
    fond = doux(q[gorge], 1.0, Q) * dedans
    r = r - fond * .025 * plis(Q * P["anneaux"] + .3 * b(c * 2 + 90, 1, 2), .8) + .02 * b(c * 2.4 + 60, 1, 3) * dedans
    r[-1] = 0
    # Allongée vers l'avant : la gueule dépasse plus loin devant que le cou derrière (test du Ver).
    p = np.stack([np.cos(A) * r, np.sin(A) * r, -1 + (z + 1) * P.get("long", 1.22)], -1)
    # Les couleurs : la teinte multiplie les images. Sombre dans les sillons, pâle là où c'est usé.
    o = .42 + .45 * travers + .13 * long; o = o * (1 - .18 * (1 - rides)) * (1 + .25 * usure) + .35 * griffe; o = o * (.55 + .45 * doux(-1, -.8, z))
    o = np.where(dehors, o, 1.0); o = o * (1 - .97 * doux(.12, .85, fond)) * (.75 + .25 * etoile * levre + .25 * (1 - levre))
    gris = np.stack([o, o * .97, o * .92], -1)
    peau, chair, os_ = Forme(), Forme(), Forme()
    uv = np.stack([A / (2 * PI) * 2, .5 - z * .5], -1)
    peau.grille(p[:k + 1], uv[:k + 1], gris[:k + 1].reshape(-1, 3))
    uvc = np.stack([A / (2 * PI) * 4, Q * 3.4], -1)
    chair.grille(p[k:], uvc[k:], gris[k:].reshape(-1, 3))
    # Les dents : des rangs en cercle sur la paroi, de plus en plus petits vers la gorge.
    for part, nombre, longue, epais, penche in P["dents"]:
        j = gorge + int(round(part * (n - 1 - gorge)))
        for i in range(nombre):
            t = 2 * PI * (i + H.uniform(-.25, .25)) / nombre + part * 5; tire = H.random()
            if tire < .07: continue
            casse = H.uniform(.42, .7) if tire < .17 else 1.0
            ia = int(round(t / (2 * PI) * TOUR)) % TOUR; base = p[j, ia]; d = np.array([np.cos(t), np.sin(t), 0])
            vers = -d * np.cos(penche) + np.array([0, 0, np.sin(penche)]) + np.array([-np.sin(t), np.cos(t), 0]) * H.normal(0, .12)
            dent(os_, base + d * .015, vers, np.array([0, 0, 1.0]), longue * H.uniform(.7, 1.2), epais * H.uniform(.8, 1.2), casse, H.random(), b, 9, 7, chair)
    F.glb(nom, {"ecailles": peau, "chair": chair, "os": os_})


TETES = {
    "lamproie": {"graine": 7, "rangs": 120, "levre": .50, "levre_z": .55, "plis": 4.2, "pli_fort": .05, "sillons": 9, "plis_levre": 30, "anneaux": 9,
        "bosse": .12, "bosse_fin": .45, "bajoue": .09,
        "profil": [(-1, .99), (-.75, 1.0), (-.45, 1.03), (-.15, 1.08), (.15, 1.15), (.40, 1.24), (.58, 1.31), (.70, 1.34), (.78, 1.31), (.82, 1.22),
            (.80, 1.06), (.73, .90), (.63, .74), (.52, .60), (.39, .47), (.24, .36), (.06, .27), (-.12, .19), (-.3, .1), (-.42, 0)],
        "dents": [(.06, 34, .22, .040, .25), (.18, 30, .20, .036, .05), (.31, 26, .17, .032, -.15), (.45, 22, .15, .028, -.35), (.59, 18, .12, .024, -.5), (.72, 14, .10, .02, -.6)]},
    "gouffre": {"graine": 13, "rangs": 120, "levre": .44, "levre_z": .62, "plis": 3.3, "pli_fort": .07, "sillons": 7, "plis_levre": 22, "anneaux": 14,
        "bosse": .18, "bosse_fin": .55, "bajoue": .13,
        "profil": [(-1, 1.0), (-.7, 1.03), (-.35, 1.06), (0, 1.07), (.30, 1.05), (.50, 1.05), (.64, 1.07), (.76, 1.03), (.83, .93), (.85, .80), (.81, .68),
            (.72, .61), (.55, .58), (.35, .57), (.12, .54), (-.12, .49), (-.32, .41), (-.48, .28), (-.58, .14), (-.62, 0)],
        "dents": [(.05, 22, .36, .048, .35), (.14, 20, .32, .044, .1), (.26, 18, .26, .038, -.25), (.40, 16, .20, .032, -.55)]},
    "trois": {"graine": 29, "rangs": 128, "levre": .47, "levre_z": .5, "plis": 3.8, "pli_fort": .06, "sillons": 8, "plis_levre": 27, "anneaux": 11,
        "bosse": .14, "bosse_fin": .45, "bajoue": .11, "lobes": 3, "lobes_de": .32,
        "profil": [(-1, 1.0), (-.7, 1.02), (-.4, 1.05), (-.1, 1.09), (.2, 1.13), (.45, 1.17), (.62, 1.2), (.76, 1.17), (.84, 1.06), (.84, .92),
            (.78, .80), (.68, .70), (.55, .62), (.38, .55), (.18, .48), (-.04, .41), (-.24, .32), (-.40, .2), (-.5, 0)],
        "dents": [(.04, 30, .26, .042, .3), (.15, 26, .22, .038, .05), (.30, 22, .18, .032, -.3), (.46, 18, .15, .028, -.5), (.62, 14, .12, .022, -.6)]},
}

if __name__ == "__main__":
    os.makedirs(SORTIE, exist_ok=True)
    for nom in (sys.argv[1:] or TETES):
        tete("tete_" + nom, TETES[nom])
