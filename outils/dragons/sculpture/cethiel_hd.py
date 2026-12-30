"""Cethiel en haute définition : la même dragonne que cethiel.py (forme, os, couleurs), en mieux. Choix provisoires.
Changements : museau plus court d'un quart, vraies masses musculaires (épaules, bras, coudes, cuisses, jarrets, doigts),
pointes et cornes enracinées dans la peau, lèvres sur les dents, paupières épaisses, corne ébréchée, quelques cicatrices.
D'après cethiel.py : le Cethiel actuel (Drummyfish, CC0) resculpté. Mêmes articulations, même silhouette : cou dressé, ventre en plaques,
grappes de pointes bleutées aux épaules, aux hanches et au bout de la queue, cornes, défenses de joue, pointe au menton."""
import numpy as np
from moteur import *
from commun import *

corps = Tube([
    (-2.15, 7.60, .56, .50, .52, 2.1), (-1.60, 7.22, .62, .55, .60, 2.1), (-1.20, 6.55, .68, .60, .68, 2.1),
    (-.95, 5.75, .78, .68, .82, 2.1), (-.72, 4.95, 1.00, .84, 1.05, 2.2), (-.28, 4.22, 1.34, 1.02, 1.42, 2.2),
    (.55, 3.70, 1.58, 1.14, 1.55, 2.3), (1.7, 3.52, 1.46, 1.12, 1.30, 2.3), (2.9, 3.44, 1.36, 1.10, 1.12, 2.2),
    (4.2, 3.08, 1.00, .90, .86, 2.2), (5.4, 2.70, .74, .68, .64, 2.1), (6.8, 2.50, .54, .50, .48, 2.1),
    (8.1, 2.74, .41, .39, .38, 2), (9.1, 3.35, .31, .31, .30, 2), (9.75, 4.10, .20, .20, .20, 2)], k=.3)

# la tête : le crâne long et anguleux du prédateur, plus massif, posé au bout du cou de Cethiel
S, SX = 1.06, 1.22
OEIL_Y, MUSEAU = -4.86, .75          # devant l'œil, le museau est raccourci d'un quart
hy = lambda y: (y - (1 - MUSEAU) * (np.minimum(y, OEIL_Y) - OEIL_Y) + 3.9) * S - 2.30
hz = lambda z: (z - 5.0) * S + 7.52
H3 = lambda x, y, z: (x * SX, hy(y), hz(z))
HT = lambda L: [(hy(y), hz(z), w * SX, a * S, b * S, p) for y, z, w, a, b, p in L]
HC = lambda L: [(x * SX, hy(y), hz(z), r * 1.12) for x, y, z, r in L]
HO = lambda c, r, t=(0, 0, 0), **k: Oeuf(H3(*c), (r[0] * SX, r[1] * S, r[2] * S), t, **k)
crane = Tube(HT([
    (-6.60, 4.84, .15, .13, .17, 2.6), (-6.46, 4.91, .26, .19, .25, 3.0), (-6.1, 4.99, .32, .25, .21, 3.2),
    (-5.6, 5.10, .35, .29, .21, 3.2), (-5.1, 5.23, .42, .34, .27, 3.0), (-4.65, 5.37, .56, .39, .36, 2.6),
    (-4.15, 5.43, .68, .42, .50, 2.4), (-3.65, 5.32, .60, .48, .56, 2.2)]), k=.3)
machoire = Tube(HT([
    (-3.90, 4.95, .56, .24, .36, 2.3), (-4.6, 4.66, .47, .17, .30, 2.7), (-5.3, 4.38, .355, .13, .24, 2.9),
    (-5.95, 4.13, .285, .12, .22, 2.9), (-6.30, 4.03, .19, .13, .20, 2.4)]), k=.06)
G = Oeuf
volumes = [("corps", corps),
    ("corps", G((1.05, .10, 3.75), (.72, .98, 1.00), (10, 0, 0), k=.35)),                       # épaule
    ("corps", G((0, -1.10, 3.45), (1.05, .78, 1.00), (18, 0, 0), k=.40)),                       # poitrail : une seule masse, au milieu
    ("corps", G((1.00, 2.55, 3.55), (.76, 1.10, .95), (-14, 0, 0), k=.35)),                     # hanche
    ("corps", Chaine([(.34, -1.95, 7.10, .24), (.44, -1.30, 6.30, .28), (.62, -.95, 5.20, .34), (.85, -.55, 4.30, .40)], k=.18, kk=.2)),
    ("corps", Chaine([(.34, -1.20, 7.35, .22), (.46, -.70, 6.50, .26), (.60, -.35, 5.50, .32), (.80, .05, 4.60, .36)], k=.18, kk=.2)),
    ("patteAV", Chaine([(1.18, .05, 3.65, .80), (1.74, .32, 2.26, .42), (1.78, -.40, .92, .29), (1.80, -.58, .36, .40)], k=.22, kk=.12)),
    ("patteAV", G((1.72, .02, 2.95), (.44, .50, .86), (12, 0, 0), k=.16)),
    ("patteAV", G((1.70, .48, 2.70), (.36, .36, .74), (-8, 0, 0), k=.14)),
    ("patteAV", G((1.80, -.02, 1.62), (.38, .40, .70), (-26, 0, 0), k=.14)),
    ("patteAR", Chaine([(1.12, 2.45, 3.40, .90), (1.70, 2.48, 2.05, .48), (1.80, 3.55, .98, .29), (1.81, 3.42, .36, .40)], k=.22, kk=.12)),
    ("patteAR", G((1.62, 2.18, 2.80), (.50, .58, 1.00), (6, 0, 0), k=.18)),
    ("patteAR", G((1.56, 2.95, 2.65), (.46, .52, .88), (-10, 0, 0), k=.16)),
    ("patteAR", G((1.78, 3.00, 1.62), (.36, .40, .68), (42, 0, 0), k=.14)),
    ("patteAR", Chaine([(1.78, 3.78, 1.35, .13), (1.80, 3.78, .90, .13), (1.81, 3.62, .45, .14)], k=.10, kk=.06)),
]
griffes = []
orteils(volumes, griffes, "patteAV", "piedAV.G", (1.80, -.58), ((-44, .66, .18), (-15, .88, .205), (14, .88, .205), (44, .64, .18)), z=.29, k=.08)
orteils(volumes, griffes, "patteAR", "piedAR.G", (1.81, 3.42), ((-42, .66, .18), (-14, .88, .205), (15, .86, .205), (46, .62, .18)), z=.29, k=.08)
oeil = (H3(.500, -4.86, 5.44), .125, (.84, -.52, .06))
volumes += [("tete", crane),
    ("tete", HO((.50, -4.05, 5.12), (.30, .52, .42), (18, 0, -8), k=.16)),
    ("tete", Chaine(HC([(.27, -5.45, 5.45, .07), (.44, -5.08, 5.60, .12), (.60, -4.66, 5.70, .15), (.68, -4.15, 5.72, .16)]), k=.10, kk=.08)),
    ("tete", Chaine(HC([(.16, -6.38, 5.09, .07), (.215, -6.0, 5.21, .08), (.22, -5.5, 5.35, .085), (.24, -5.1, 5.50, .085)]), k=.08, kk=.08)),
    ("tete", Chaine(HC([(.30, -6.0, 4.90, .06), (.36, -5.5, 4.97, .07), (.50, -4.85, 5.05, .10), (.70, -4.15, 5.00, .15)]), k=.09, kk=.08)),
    ("tete", HO((.37, -5.45, 5.20), (.08, .33, .09), (12, 0, 5), k=.08, moins=True)),
    ("tete", HO((.65, -4.42, 5.38), (.07, .20, .08), (12, 0, 12), k=.10, moins=True)),
    ("tete", HO((0, -5.6, 5.48), (.10, .60, .09), (12, 0, 0), k=.10, moins=True)),
    ("machoire", machoire),
    ("machoire", HO((.42, -4.10, 4.82), (.26, .48, .34), (-20, 0, 0), k=.12)),
    ("machoire", Chaine(HC([(.44, -4.5, 4.52, .08), (.36, -5.2, 4.27, .07), (.27, -5.9, 4.03, .07)]), k=.08, kk=.08)),
    ("tete", HO((.235, -6.44, 5.06), (.085, .12, .05), (24, 0, 28), k=.035, moins=True)),
    ("machoire", Tube(HT([(-4.05, 5.00, .22, .08, .12, 2.2), (-4.8, 4.73, .20, .08, .10, 2.2), (-5.6, 4.42, .15, .06, .07, 2.2), (-5.95, 4.31, .08, .04, .04, 2)]), k=.05)),
]
paupieres(volumes, *oeil, colere=16, ouvert=.38)
# paupière du haut lourde, pli au-dessus : un regard fatigué ; l'œil reste mouillé et brillant
_c, _r, _d = np.array(oeil[0]), oeil[1], np.array(oeil[2]) / np.linalg.norm(oeil[2])
volumes.append(("tete", G(_c + [0, 0, _r * .78] + _d * _r * .35, (_r * 1.30, _r * 1.15, _r * .42), (14, 0, np.degrees(np.arctan2(_d[1], _d[0]))), k=.03)))
oeil_brillant = .05


def _levre(tube, haut, x_part, z_part, ys, rayon, partie):
    """Lèvre : un bourrelet de peau le long du bord de la gueule, qui couvre la racine des dents."""
    pts = []
    for y in ys:
        i = np.argmin(np.abs(tube.C[:, 0] - y))
        c = tube.C[i] + tube.N[i] * (-tube.A[i, 4] if haut else tube.A[i, 3]) * z_part
        f = (y - ys[0]) / (ys[-1] - ys[0])
        pts.append((tube.A[i, 2] * x_part, *c, rayon * (.7 + .5 * np.sin(np.pi * min(1, f * 1.4)))))
    return (partie, Chaine(pts, k=.05, kk=.06))


LEVRES = [_levre(crane, True, .90, .66, np.linspace(hy(-6.50), hy(-4.25), 14), .085, "tete"),
          _levre(machoire, False, .86, .62, np.linspace(hy(-6.24), hy(-4.30), 12), .075, "machoire")]
volumes += LEVRES

# ---- vraies masses musculaires (choix provisoires) : (partie, centre, rayons, rotation, raccord)
MUSCLES = [
    # patte avant : épaule (deltoïde), biceps, triceps en deux chefs, pointe du coude, avant-bras (extenseurs, fléchisseurs), poignet
    ("patteAV", (1.40, -.22, 3.80), (.50, .56, .52), (0, 0, 0), .10),
    ("patteAV", (1.52, .30, 3.62), (.42, .46, .46), (0, 0, 0), .10),
    ("patteAV", (1.74, -.20, 2.90), (.30, .30, .60), (-14, 0, 0), .07),
    ("patteAV", (1.62, .66, 2.95), (.34, .36, .64), (10, 0, 0), .07),
    ("patteAV", (1.86, .50, 2.70), (.26, .28, .52), (6, 0, 0), .06),
    ("patteAV", (1.76, .72, 2.22), (.19, .21, .19), (0, 0, 0), .05),
    ("patteAV", (1.88, -.14, 1.86), (.27, .25, .56), (-28, 0, 0), .06),
    ("patteAV", (1.72, .14, 1.66), (.25, .25, .50), (-22, 0, 0), .06),
    ("patteAV", (1.80, -.44, .98), (.27, .23, .19), (0, 0, 0), .05),
    # patte arrière : quadriceps, ischios, rotule, mollet en deux chefs, jambier, pointe du jarret
    ("patteAR", (1.66, 1.95, 2.78), (.42, .48, .90), (-12, 0, 0), .08),
    ("patteAR", (1.42, 3.30, 3.00), (.44, .50, .86), (16, 0, 0), .08),
    ("patteAR", (1.86, 2.55, 2.80), (.30, .40, .70), (0, 0, 0), .07),
    ("patteAR", (1.82, 2.22, 2.06), (.24, .22, .22), (0, 0, 0), .05),
    ("patteAR", (1.86, 3.12, 1.80), (.27, .34, .56), (32, 0, 0), .06),
    ("patteAR", (1.70, 3.22, 1.74), (.25, .32, .52), (32, 0, 0), .06),
    ("patteAR", (1.88, 2.86, 1.36), (.20, .20, .46), (40, 0, 0), .05),
    ("patteAR", (1.80, 3.80, 1.00), (.17, .19, .21), (0, 0, 0), .04),
    # corps : trapèzes à la base du cou, flanc
    ("corps", (.85, -.25, 4.55), (.48, .90, .48), (-25, 0, 0), .16),
    ("corps", (1.30, 1.25, 3.15), (.36, 1.05, .66), (0, 0, 0), .20),
]
for partie, c, r, t, k in MUSCLES:
    volumes.append((partie, G(c, r, t, k=k)))

# doigts : phalanges et coussinets
for patte, pied, liste in (("patteAV", (1.80, -.58), ((-44, .66, .18), (-15, .88, .205), (14, .88, .205), (44, .64, .18))),
                           ("patteAR", (1.81, 3.42), ((-42, .66, .18), (-14, .88, .205), (15, .86, .205), (46, .62, .18)))):
    for an, l, rr in liste:
        a_ = np.radians(an); d = np.array([np.sin(a_), -np.cos(a_)]); c = np.array(pied)
        for t_, z_, f in ((.50, .29 * .95, 1.12), (.78, .29 * .80, 1.08)):
            q = c + d * l * t_
            volumes.append((patte, G((q[0], q[1], z_ + rr * .15), (rr * f, rr * .8, rr * .85), (0, 0, -an), k=.05)))
        q = c + d * l * .30
        volumes.append((patte, G((q[0], q[1], .12), (rr * 1.25, rr * 1.4, .11), (0, 0, -an), k=.06)))


# ---- relief (étape 3, choix provisoires)
# plis aux articulations : (avant, articulation, après, rayon, pas des plis, force)
PLIS = [((1.18, .05, 3.65), (1.74, .32, 2.26), (1.78, -.40, .92), .55, .10, .045),        # coude
        ((1.74, .32, 2.26), (1.78, -.40, .92), (1.85, -1.30, .30), .40, .075, .035),      # poignet
        ((1.12, 2.45, 3.40), (1.70, 2.48, 2.05), (1.80, 3.55, .98), .60, .10, .045),      # genou
        ((1.70, 2.48, 2.05), (1.80, 3.55, .98), (1.81, 3.42, .36), .42, .075, .035),      # jarret
        ((.60, -1.20, 4.10), (1.30, -.45, 3.25), (1.74, .32, 2.26), .55, .09, .030),      # aisselle
        ((.60, 1.90, 2.60), (1.30, 2.10, 2.75), (1.70, 2.48, 2.05), .50, .09, .028)]      # aine
plaque_bord = .040          # la peau se soulève en bourrelet autour des plaques d'os, au lieu d'une rainure
plaque_socle = .10
plaque_grain = .022         # os grêlé, piqué
plis_hors_plaques = True
cicatrice_bourrelet = .016  # cicatrices refermées en bourrelet, pas des traits peints          # la plaque monte de la peau en bosse carénée, au lieu d'une dalle posée dessus


def _plis(V):
    X, Y, Z = V.astype("f4").T
    P = np.stack([np.abs(X), Y, Z], 1)
    w = bruit(V.astype("f4"), .35, 74, 2)
    pli = np.zeros(len(V), "f4")
    poids = np.zeros(len(V), "f4")
    for a, j, b, R, lam, amp in PLIS:
        a, j, b = (np.array(q, "f4") for q in (a, j, b))
        u1, u2 = (j - a) / np.linalg.norm(j - a), (b - j) / np.linalg.norm(b - j)
        axe = (u1 + u2) / np.linalg.norm(u1 + u2)
        creux = -(u1 - u2); creux -= axe * (axe @ creux); creux /= np.linalg.norm(creux) + 1e-6
        d = P - j
        al_ = d @ axe
        rad = d - al_[:, None] * axe
        rho = np.linalg.norm(rad, axis=1) + 1e-6
        cote = (rad @ creux) / rho
        m = pas(R, R * .35, np.abs(al_)) * pas(R * 1.5, R * .7, rho) * (.30 + .70 * pas(-.4, .6, cote))
        ph = al_ / lam * np.pi + w * 2.2 + .5 * cote
        sillon = 1 - pas(0, .45, np.abs(np.sin(ph)))          # sillons fins et nets, peau gonflée entre eux
        pli += amp * m * (.40 * (1 - sillon) - 1.0 * sillon)
        poids = np.maximum(poids, pas(R * 1.2, R * .4, np.sqrt(al_ ** 2 + rho ** 2)))
    return pli, poids


def zones(V, N):
    d = zones_bete(V, N, corps, crane, machoire, hy(-4.1), (-1.9, -.3),
                   (((1.74, .32, 2.26), .52), ((1.78, -.40, .92), .42), ((1.70, 2.48, 2.05), .56), ((1.80, 3.55, .98), .42)), 1.2, (.3, 3.0))
    d["gueule"] = d["gueule"] * pas(6.0, 6.2, V[:, 2])          # le poitrail est à la même distance que la gueule, mais bien plus bas
    d["fond"] = d["fond"] * pas(6.0, 6.2, V[:, 2])
    pli, _ = _plis(V)
    d["pli"] = d["pli"] + pli
    return d


def taille(V, N):
    X, Y, Z = np.abs(V[:, 0]), V[:, 1], V[:, 2]
    i, v, _ = corps.repere(Y, Z)
    r = v / np.where(v > 0, corps.A[i, 3], corps.A[i, 4])
    t = .075 + .055 * pas(-.3, .8, r)                         # grandes sur le dos, de plus en plus petites vers le ventre
    for (x, y, z), R, q in (((1.7, .1, 3.7), 1.2, .17), ((1.8, 2.5, 3.3), 1.3, .18), ((1.9, 2.3, 2.2), .7, .12), ((1.9, .1, 2.2), .7, .12)):
        d = np.sqrt((X - x) ** 2 + (Y - y) ** 2 + (Z - z) ** 2)
        t = np.maximum(t, t + (q - t) * pas(R, R * .3, d))
    t = t * np.where(Y > 3, np.clip(corps.A[i, 2] / 1.1, .5, 1), 1)          # la queue s'amincit, ses écailles aussi
    _, poids = _plis(V)
    t = t * (1 - .45 * poids)                                  # peau fine et plissée aux articulations
    tete = (Z > 6.3) & (Y < hy(-3.8))
    t = np.where(tete, .052, t)
    t = np.where(tete & (Y < hy(-5.0)), .040, t)
    t = np.where(tete & (Y < hy(-4.5)) & (N[:, 2] > .55) & (Z > hz(5)), .085, t)      # le dessus du crâne : de grandes écailles
    Xs = V[:, 0].astype("f4")
    yeux = np.sqrt((X - oeil[0][0]) ** 2 + (Y - oeil[0][1]) ** 2 + (Z - oeil[0][2]) ** 2)
    t = np.where(tete, t + (.026 - t) * pas(oeil[1] * 2.6, oeil[1] * 1.2, yeux), t)            # paupières : toutes petites écailles
    lev = np.minimum(*(c(Xs, V[:, 1].astype("f4"), V[:, 2].astype("f4")) for _, c in LEVRES))
    t = np.where(tete | (Z > 5.5), t + (.030 - t) * pas(.10, .01, lev), t)                       # lèvres : un rang serré
    t = t - .030 * pas(1.3, .5, Z)
    return np.clip(t, .024, .3)


def _vers_arriere(V, N):
    """Sens où pointe le bord libre des écailles : vers la queue sur le corps, vers la nuque sur la tête, vers les doigts sur les pattes."""
    X, Y, Z = V.astype("f4").T
    i, _, _ = corps.repere(Y, Z)
    d = np.zeros((len(V), 3), "f4"); d[:, 1:] = corps.T[i]
    j, _, _ = crane.repere(Y, Z)
    dh = np.zeros_like(d); dh[:, 1:] = crane.T[j]
    wh = pas(.30, .05, np.minimum(crane(X, Y, Z), machoire(X, Y, Z)))
    wl = pas(.10, .55, corps(X, Y, Z)) * (1 - wh) * (np.abs(X) > .9)
    bas = np.stack([np.zeros_like(Z), -pas(.9, .35, Z), -np.ones_like(Z)], 1)
    d = d * (1 - wh - wl)[:, None] + dh * wh[:, None] + bas * wl[:, None]
    d -= N * (N * d).sum(1)[:, None]
    return d / (np.linalg.norm(d, axis=1, keepdims=True) + 1e-6)


def ecailles_relief(V, N, part, bord, num, C, tc, Q, al, dome, usee):
    """Écailles en tuiles : basses devant, elles montent vers leur bord libre et retombent net sur la suivante."""
    d = _vers_arriere(V, N)
    q = (Q - C) / tc[:, None]
    s = (q * d).sum(1)
    trav = np.sqrt(np.clip((q ** 2).sum(1) - (q * N).sum(1) ** 2 - s ** 2, 0, None))
    f = np.clip(.5 + s * 1.15, 0, 1)
    tuile = f ** 1.3 * pas(0, .09 + .06 * al[num, 1], bord)
    arete = np.clip(1 - trav * 3.2, 0, 1) * pas(.45, .8, part["dos"]) * f
    h = tc * (.06 * dome + (.20 + .14 * al[num, 0]) * tuile + .07 * arete * dome)
    global _TUILE
    _TUILE = tuile.astype("f4")
    return h * (1 - .5 * usee)


def teinte_ecailles(K, V, N, part, num, al):
    """Mêmes couleurs qu'aujourd'hui, nuancées : bord libre des écailles usé et plus clair, grandes zones un peu plus violettes ou plus chaudes."""
    P = V.astype("f4")
    K = K / (.72 + .56 * al[num, 3])[:, None] * (.84 + .32 * al[num, 3])[:, None]        # écailles moins disparates
    K = K * (.76 + .48 * _TUILE)[:, None]                      # plus de contraste : creux sombres, bords libres clairs
    z = bruit(P, 2.2, 81, 3)[:, None]
    K = K * (1 + .10 * z * np.array([1, -.35, .55]))
    K = K * (1 - .22 * pas(.35, .9, part["dos"]))[:, None]      # le dos plus sombre que les flancs
    return K


def etire(V, N):
    X, Y, Z = V.astype("f4").T
    i, v, _ = corps.repere(Y, Z)
    r = v / np.where(v > 0, corps.A[i, 3], corps.A[i, 4])
    m = pas(-.45, -.8, r) * (np.abs(X) < 1.1) * (Z < 7)
    e = np.ones((len(V), 3)); e[:, 0] = 1 - .6 * m
    return e


def plaques(V, N, arbre, rng):
    L = []
    # ventre et gorge : une seule rangée de larges plaques en chevron, comme sur l'actuel
    for u in np.arange(.035, .62, .0265):
        P, n, t, i = sur(corps, u, -90, False)
        L.append((P, t, .37, corps.A[i, 2] * 1.02, .15, .45, .30))      # les plaques ocre du ventre gardent leur épaisseur
    # dos et flancs du cou, puis reins et queue : des rangs de plaques d'os
    for u in np.arange(.02, .95, .024):
        _, _, _, i = sur(corps, u, 90, False)
        g = min(corps.A[i, 2], 1.2)
        for j, (ang, e) in enumerate(((66, 1.0), (38, .86), (10, .62))):
            P, n, t, _ = sur(corps, u + (.012 if j == 1 else 0) + rng.normal(0, .0015), ang + rng.normal(0, 2), False)
            for s in (1, -1):
                if rng.random() < (.05, .15, .35)[j]:
                    continue
                l = np.clip(g * .24, .06, .25) * e * rng.uniform(.85, 1.12)
                L.append((P * [s, 1, 1], t + rng.normal(0, .06, 3), l * 1.45, l, l * .62, 1.1))
    for x, y, z, a, b in ((0, -4.35, 5.85, .24, .16), (.24, -4.5, 5.84, .19, .12), (0, -4.8, 5.74, .21, .14), (.19, -5.0, 5.66, .16, .10), (0, -5.25, 5.58, .18, .10), (.36, -4.15, 5.85, .20, .13), (.16, -4.1, 5.88, .19, .12)):
        for s in ((1,) if x == 0 else (1, -1)):
            L.append((tuple(np.array(H3(x, y, z)) * [s, 1, 1]), (0, 1, 0), a, b, .07, .9))
    # épaules et cuisses : boucliers qui descendent sur la patte
    for (x, y, z), dd, e in (((1.75, -.35, 3.85), (.2, .3, -1), 1.1), ((1.80, .20, 3.90), (.2, .1, -1), 1.1), ((1.85, .70, 3.65), (.1, .2, -1), 1), ((2.0, -.05, 3.30), (.1, .1, -1), 1.05), ((2.0, .50, 3.05), (0, 0, -1), .95), ((2.1, .15, 2.65), (0, 0, -1), .85), ((2.1, .20, 2.1), (0, -.2, -1), .65),
                             ((1.80, 1.85, 3.75), (.2, -.1, -1), 1.1), ((1.85, 2.45, 3.80), (.2, .1, -1), 1.1), ((1.80, 3.05, 3.55), (.1, .2, -1), 1), ((2.05, 2.15, 3.15), (.1, 0, -1), 1.05), ((2.05, 2.75, 3.05), (0, .1, -1), 1), ((2.1, 2.30, 2.50), (0, 0, -1), .85), ((2.1, 2.55, 1.95), (0, .3, -1), .65)):
        for s in (1, -1):
            f = rng.uniform(.88, 1.1)
            L.append(((x * s, y, z), np.array(dd) * [s, 1, 1], .36 * e * f, .24 * e * f, .12 * e, 1.0))
    return L


cicatrices = [((1.9, 1.3, 3.4), (0, .8, -.6), .75, .06), ((1.9, 1.55, 3.5), (0, .8, -.6), .6, .05), (H3(-.42, -5.2, 5.2), (.1, .7, -.8), .34, .032), ((-1.9, .8, 3.2), (0, .5, .8), .6, .055)]


def pieces(p):
    r = np.random.default_rng(8)
    h = np.array([0, 0, 1])
    # les deux grandes cornes de Cethiel, dressées vers l'arrière
    grande = np.array([(.46, -2.62, 8.18), (.60, -2.30, 8.55), (.74, -1.85, 8.95), (.84, -1.30, 9.28), (.86, -.70, 9.46), (.82, -.20, 9.48)])
    p.corne(grande, [.27, .235, .175, .115, .058, .01], "corne", "tete", (18, 16), stries=.10, graine=1, miroir=False)
    # l'autre, ébréchée : cassée aux trois quarts, bout émoussé et de travers
    p.corne(grande[:5] * [-1, 1, 1] + np.array([[0, 0, 0]] * 4 + [[.05, -.18, -.06]]), [.27, .235, .175, .115, .085], "corne", "tete", (18, 16), stries=.10, graine=51, miroir=False)
    p.corne([(.74, -2.42, 7.86), (1.02, -2.05, 8.00), (1.26, -1.55, 8.06), (1.36, -1.10, 8.02)], [.16, .135, .08, .01], "corne", "tete", (12, 9), stries=.09, graine=2)
    # défenses de joue, claires, dirigées vers le haut comme sur l'actuel
    p.corne([(.68, -2.60, 7.00), (.94, -2.88, 6.96), (1.14, -3.16, 7.18), (1.20, -3.26, 7.58), (1.12, -3.18, 7.98)], [.155, .150, .118, .068, .01], "defense", "machoire", (14, 12), stries=.05, graine=3)
    # pointe au menton
    p.corne([(0, hy(-6.18), hz(3.98)), (0, hy(-6.30), hz(3.66)), (0, hy(-6.22), hz(3.28)), (0, hy(-6.0), hz(2.96))], [.15, .12, .07, .01], "corne", "machoire", (12, 9), stries=.09, graine=4, miroir=False)
    for k, (y, z, l) in enumerate(((-4.55, 4.33, .34), (-4.95, 4.18, .28), (-5.6, 4.02, .26))):
        x = np.interp(y, [-6.3, -5.3, -4.5], [.13, .26, .36])
        p.corne([H3(x, y, z + .08), H3(x * 1.05, y + l * .15, z - l * .45), H3(x * 1.05, y + l * .6, z - l * .85)], [.075, .05, .008], "corne", "machoire", (9, 6), stries=.08, graine=5 + k)
    # deux cornes sur le museau
    p.corne([H3(0, -6.20, 5.14), H3(0, -6.32, 5.38), H3(0, -6.26, 5.66)], [.125, .085, .01], "corne", "tete", (12, 8), stries=.09, graine=9, miroir=False)
    p.corne([H3(0, -5.72, 5.30), H3(0, -5.80, 5.58), H3(0, -5.70, 5.92)], [.14, .095, .01], "corne", "tete", (12, 8), stries=.09, graine=10, miroir=False)
    for k, (x, y, z, l) in enumerate(((.46, -5.02, 5.68, .18), (.57, -4.80, 5.77, .25), (.65, -4.55, 5.81, .32))):
        p.corne([H3(x, y, z - .04), H3(x + l * .22, y + l * .30, z + l * .5), H3(x + l * .35, y + l * .95, z + l * .80)], [l * .32, l * .21, .008], "corne", "tete", (9, 6), stries=.08, graine=14 + k)
    # crête : grandes lames sur la nuque et à la place des moignons d'ailes, plus basses vers la queue
    for k, u in enumerate(np.arange(.012, .90, .026)):
        P, n, t, i = sur(corps, u, 90, False)
        l = (.62 + .75 * np.exp(-((u - .33) / .07) ** 2) + .15 * np.exp(-((u - .08) / .08) ** 2)) * np.clip(corps.A[i, 2] / .62, .55, 1) * r.uniform(.68, 1.18) * (.5 if r.random() < .10 else 1)
        a = P - n * .09; r0 = l * .26 + .02
        o = "cou3" if u < .06 else "cou2" if u < .16 else "cou1" if u < .28 else "dos1" if u < .47 else "dos2" if u < .60 else "queue1" if u < .74 else "queue2"
        p.corne([a, a + n * l * .5 + t * l * .16, a + n * l * .88 + t * l * .58], [r0, r0 * .70, .010], "corne", o, (10, 7), aplati=2.2, stries=.08, graine=20 + k, miroir=False)
    # piquants clairs qui bordent les plaques du ventre, sur le cou
    for k, u in enumerate(np.arange(.12, .34, .036)):
        P, n, t, i = sur(corps, u, -28, False)
        l = .38 * r.uniform(.85, 1.15)
        a = P - n * .06
        p.corne([a, a + n * l * .55 + t * l * .1, a + n * l + t * l * .30], [.105, .075, .009], "defense", "cou2" if u < .18 else "cou1", (9, 6), stries=.06, graine=60 + k)
    # grappes bleutées : (base, pointe, rayon, os)
    G_ = [((1.55, -.55, 3.85), (2.25, -2.05, 3.35), .26, "epaule.G"), ((1.80, -.25, 3.40), (2.55, -1.35, 2.75), .21, "epaule.G"), ((1.55, .25, 4.25), (2.30, .20, 5.25), .24, "epaule.G"), ((1.75, .75, 3.95), (2.60, 1.25, 4.60), .20, "epaule.G"),
          ((1.35, 1.75, 4.15), (2.00, 1.45, 5.45), .26, "hanche.G"), ((1.40, 2.30, 4.25), (2.25, 2.35, 5.80), .31, "hanche.G"), ((1.45, 2.90, 4.05), (2.20, 3.45, 5.40), .27, "hanche.G"), ((1.75, 2.55, 3.80), (2.75, 2.85, 4.55), .22, "hanche.G"), ((1.60, 3.35, 3.45), (2.30, 4.55, 3.75), .20, "hanche.G")]
    for k, (a, b, r0, o) in enumerate(G_):
        a, b = np.array(a), np.array(b); d = b - a; l = np.linalg.norm(d)
        c = np.cross(d, [0, 1, 0]); c = c / np.linalg.norm(c) * l * .07
        p.corne([a - d * .10, a + d * .35 + c, a + d * .72 + c * .8, b], [r0, r0 * .84, r0 * .46, .012], "cristal", o, (12, 9), aplati=1.3, stries=.09, graine=70 + k)
    # bout de la queue
    for k, (u, ang, l, r0) in enumerate(((.88, 60, .85, .15), (.91, 20, .80, .14), (.94, 62, 1.15, .17), (.955, -10, .80, .13), (.975, 40, 1.05, .15))):
        P, n, t, i = sur(corps, u, ang, False)
        a = P - n * .08
        p.corne([a, a + n * l * .42 + t * l * .22, a + n * l * .70 + t * l * .85], [r0, r0 * .72, .010], "cristal", "queue3", (10, 8), aplati=1.3, stries=.09, graine=90 + k)
    P, n, t, i = sur(corps, .985, 90, False)
    p.corne([P - n * .1 - t * .15, P + t * .55 + n * .15, P + t * 1.35 + n * .45], [.20, .14, .012], "cristal", "queue3", (12, 9), aplati=1.3, stries=.09, graine=99, miroir=False)
    poser_griffes(p, griffes, 1.25, 110)
    # ses dents d'aujourd'hui, toutes (nombre, longueur, crocs) : la gueule doit rester aussi menaçante ; la lèvre ne couvre que leur racine
    dents(p, crane, np.linspace(hy(-6.46), hy(-4.55), 16), True, "tete", .16, ((hy(-6.22), .15, .17), (hy(-5.4), .13, .23)), r, .050, g0=120)
    dents(p, machoire, np.linspace(hy(-6.20), hy(-4.65), 13), False, "machoire", .14, ((hy(-6.12), .19, .13), (hy(-5.55), .09, .2)), r, .046, .80, g0=150)


couleurs = dict(dos=(.200, .168, .178), ventre=(.285, .240, .232), tache=(.120, .102, .114), usee=(.315, .265, .265), os=(.255, .218, .226), os_ventre=(.42, .345, .245),
    cicatrice=(.34, .285, .285), gueule=(.30, .115, .10), terre=(.27, .235, .20),
    corne=((.13, .105, .105), (.46, .37, .32)), defense=((.25, .20, .155), (.60, .54, .45)), cristal=((.070, .072, .080), (.285, .315, .330)),
    griffe=((.16, .14, .125), (.52, .47, .40)), dent=((.42, .34, .24), (.72, .66, .53)), iris=(.85, .52, .06))
vues = [(45, (0, 2.2, 4.6), 29, 5), (90, (0, 2.6, 4.7), 31, 3), (150, (0, 2.2, 4.4), 30, 16), (42, (0, -3.0, 7.4), 7.6, 2),
        (62, (1.8, .2, 2.3), 13, 6), (118, (1.8, 2.9, 2.0), 13, 6), (62, (.61, -3.3, 7.98), 2.4, 4), (165, (0, -2.4, 8.3), 7.5, 22),
        (75, (1.8, .4, 2.2), 3.0, 5), (105, (1.85, 3.3, 1.4), 3.0, 5), (70, (2.0, .3, 3.4), 3.0, 12)]      # gros plans : coude, jarret, plaques
import os as _os
if _os.environ.get("VUES_HD"):
    vues = [vues[int(i)] for i in _os.environ["VUES_HD"].split(",")]

GUEULE = H3(0, -6.45, 4.62)
y_tete = -2.45
triangles = 40000
_os = [("base", (0, -.85, 2.93), (0, 0, 4.0), None, "corps"), ("cou1", (0, 0, 4.0), (0, -.87, 5.62), "base", "corps"), ("cou2", (0, -.87, 5.62), (0, -1.1, 7.34), "cou1", "corps"), ("cou3", (0, -1.1, 7.34), (0, -2.24, 7.92), "cou2", "corps"),
    ("tete", (0, -2.34, 7.97), (0, -3.56, 7.54), "cou3", "tete"), ("machoire", (0, -2.38, 7.39), (0, -3.45, 6.68), "cou3", "machoire"),
    ("dos1", (0, 0, 4.0), (0, 2.01, 4.09), "base", "corps"), ("dos2", (0, 2.01, 4.09), (0, 4.2, 3.23), "dos1", "corps"), ("queue1", (0, 4.2, 3.23), (0, 6.32, 2.52), "dos2", "corps"), ("queue2", (0, 6.32, 2.52), (0, 8.33, 2.75), "queue1", "corps"), ("queue3", (0, 8.33, 2.75), (0, 9.79, 4.14), "queue2", "corps"),
    ("epaule.G", (0, 0, 4.0), (1.75, .09, 3.77), "base", "patteAV"), ("bras.G", (1.75, .09, 3.77), (1.72, .26, 2.26), "epaule.G", "patteAV"), ("avant.G", (1.72, .26, 2.26), (1.8, -.58, .42), "bras.G", "patteAV"), ("piedAV.G", (1.8, -.58, .42), (2.04, -2.58, .23), "avant.G", "patteAV"),
    ("hanche.G", (0, 2.01, 4.09), (1.25, 2.43, 3.47), "dos1", "patteAR"), ("cuisse.G", (1.25, 2.43, 3.47), (1.68, 2.78, 2.02), "hanche.G", "patteAR"), ("jambe.G", (1.68, 2.78, 2.02), (1.81, 3.88, .43), "cuisse.G", "patteAR"), ("piedAR.G", (1.81, 3.88, .43), (2.15, 1.97, .36), "jambe.G", "patteAR")]
squelette = [(n, a, b, 1.0, p, [q]) for n, a, b, p, q in _os]
# noms des os du Cethiel actuel
renomme = {"base": "base", "cou1": "neck1", "cou2": "neck2", "cou3": "neck3", "tete": "jaw_upper", "machoire": "jaw_lower", "dos1": "back1", "dos2": "back2", "queue1": "tail1", "queue2": "tail2", "queue3": "tail3",
    "epaule": "leg_front_shoulder", "bras": "leg_front_upper", "avant": "leg_front_lower", "piedAV": "leg_front_foot", "hanche": "leg_back_hip", "cuisse": "leg_back_upper", "jambe": "leg_back_lower", "piedAR": "leg_back_foot"}


def _racine(c, axe, ref, r, partie, k):
    """Bourrelet de peau soulevée au pied d'une pointe : un œuf couché dont l'axe court suit la pointe."""
    z = np.array(axe, float); z /= np.linalg.norm(z)
    x = np.array(ref, float) - z * (z @ np.array(ref, float)); x /= np.linalg.norm(x) + 1e-9
    o = G(c, r, k=k)
    o.R = np.stack([x, np.cross(z, x), z], 1)
    m = np.abs(o.R) @ o.r
    o.bas, o.hautb = o.c - m - .08, o.c + m + .08
    return (partie, o)


PARTIE_DE = lambda o: "tete" if o == "tete" else "machoire" if o == "machoire" else "patteAV" if o.startswith(("epaule", "piedAV")) and False else "corps"
_p = Pieces()
pieces(_p)
for pts, ray, mat, os_, tour, ap, cote, stries, graine in _p.liste:
    if mat in ("dent", "griffe") or pts[0][0] < -.05:
        continue
    axe = pts[1] - pts[0]
    r0 = ray[0]
    volumes.append(_racine(pts[0] + axe / np.linalg.norm(axe) * r0 * .15, axe, cote if cote is not None else (1, 0, 0),
                           (r0 * 1.45 / ap ** .5, r0 * 1.55, r0 * .70), PARTIE_DE(os_), r0 * .9))
CHARNIERE = H3(0, -3.95, 5.02)

