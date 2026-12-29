"""Fabrique assets/dragons/vorndrak/dragon.glb : le modèle choisi, plus un squelette et ses gestes.

    gltfpack -i <modèle d'origine, éclairci> -o leger.glb -si 0.3 -noq -kn -km
    python3 outils/dragons/animer_vorndrak.py leger.glb <sortie.glb>

Le modèle (Pigcraft, CC-BY 4.0) est une statue : ni os, ni geste. Ici on pose les os à la main,
on calcule le poids de chaque os en suivant la peau (une griffe posée contre la queue ne s'y colle
pas), puis on écrit les gestes : vol, plane, pique, sol, souffle, mort. Il faut numpy et scipy.
Un geste donne à chaque os la direction où il pointe, dans le monde : X vers la gauche du
dragon, Y vers le haut, Z vers la tête.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from gltf_outils import Glb, mat_q  # noqa: E402

PIEDS = -0.29  # hauteur des griffes arrière dans le modèle : ce sera le zéro
BATTEMENT = 3.0

# os : (parent, départ, bout), dans le repère du modèle : x vers la tête, y vers le haut, z = écart au milieu.
TRONC = {
    "Root": (None, (-.10, .09, 0), (-.10, .14, 0)),
    "Hips": ("Root", (-.10, .09, 0), (-.20, .03, 0)),
    "Spine.001": ("Root", (-.10, .09, 0), (-.02, .15, 0)),
    "Spine.002": ("Spine.001", (-.02, .15, 0), (.06, .185, 0)),
    "Spine.005": ("Spine.002", (.06, .185, 0), (.15, .185, 0)),
    "Spine.006": ("Spine.005", (.15, .185, 0), (.205, .175, 0)),
    "Spine.007": ("Spine.006", (.205, .175, 0), (.25, .15, 0)),
    "Spine.008": ("Spine.007", (.25, .15, 0), (.285, .115, 0)),
    "Spine.009": ("Spine.008", (.285, .115, 0), (.315, .08, 0)),
    "SkullControl": ("Spine.009", (.315, .08, 0), (.38, .015, 0)),
    "Head.001": ("SkullControl", (.345, .05, 0), (.38, .015, 0)),
    "Jaw.002": ("SkullControl", (.32, .055, 0), (.345, -.04, 0)),
}
# La queue du modèle est enroulée d'un côté : z n'est pas nul.
QUEUE = [(-.20, .03, 0), (-.265, -.035, 0), (-.312, -.11, .01), (-.322, -.185, .045), (-.29, -.255, .105),
         (-.21, -.285, .17), (-.10, -.268, .22), (.02, -.262, .235), (.11, -.295, .20), (.155, -.405, .08)]
# Un seul côté, z positif ; l'autre est son miroir.
COTE = {
    "Arm": ("Spine.002", (.03, .235, .085), (-.05, .275, .235)),
    "Forearm": ("Arm", (-.05, .275, .235), (.20, .40, .27)),
    "Hand": ("Forearm", (.20, .40, .27), (.195, .30, .37)),
    "Finger1.001": ("Hand", (.20, .40, .27), (.19, .22, .455)),
    "Finger1.002": ("Finger1.001", (.19, .22, .455), (.12, .05, .50)),
    "Finger1.003": ("Finger1.002", (.12, .05, .50), (.0, -.36, .32)),
    "Finger2.001": ("Hand", (.20, .40, .27), (.075, .31, .39)),
    "Finger2.002": ("Finger2.001", (.075, .31, .39), (-.02, .13, .45)),
    "Finger2.003": ("Finger2.002", (-.02, .13, .45), (-.11, -.15, .38)),
    "Finger3.001": ("Hand", (.20, .40, .27), (.05, .33, .33)),
    "Finger3.002": ("Finger3.001", (.05, .33, .33), (-.06, .23, .38)),
    "Finger3.003": ("Finger3.002", (-.06, .23, .38), (-.155, .05, .31)),
    "Thigh": ("Hips", (-.15, .0, .06), (-.075, -.085, .105)),
    "Shin": ("Thigh", (-.075, -.085, .105), (-.215, -.115, .095)),
    "Foot": ("Shin", (-.215, -.115, .095), (-.165, -.215, .12)),
    "Toes": ("Foot", (-.165, -.215, .12), (-.10, -.26, .135)),
    "Bras": ("Spine.002", (.08, .13, .085), (.0, .04, .125)),
    "AvantBras": ("Bras", (.0, .04, .125), (.11, -.045, .09)),
    "Main": ("AvantBras", (.11, -.045, .09), (.14, -.13, .06)),
}
AILE = ("Arm", "Forearm", "Hand", "Finger")


def repere(p):
    """Du modèle (tête vers +x) au jeu (tête vers +Z, griffes à zéro)."""
    p = np.asarray(p, float)
    return np.stack([-p[..., 2], p[..., 1] - PIEDS, p[..., 0]], -1)


def squelette():
    os = dict(TRONC)
    for k in range(len(QUEUE) - 1):
        os[f"Tail.00{k + 1}"] = (f"Tail.00{k}" if k else "Hips", QUEUE[k], QUEUE[k + 1])
    for nom, (parent, a, b) in COTE.items():
        for cote, s in (("L", -1), ("R", 1)):  # la gauche du dragon est du côté z négatif
            base, *suite = nom.split(".")
            pere = parent
            if parent in COTE:
                q, *r = parent.split(".")
                pere = ".".join([q, cote, *r])
            os[".".join([base, cote, *suite])] = (pere, (a[0], a[1], s * a[2]), (b[0], b[1], s * b[2]))
    return {n: (p, repere(a), repere(b)) for n, (p, a, b) in os.items()}


OS = squelette()
NOMS = list(OS)


# --- peau ---------------------------------------------------------------------

def au_segment(p, a, b):
    d = b - a
    t = np.clip(((p - a) @ d) / max(d @ d, 1e-12), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * d, axis=1)


def peser(p, tri):
    """Poids des os : la distance se mesure en marchant sur la peau, puis on adoucit."""
    from scipy.sparse import coo_matrix, diags
    from scipy.sparse.csgraph import connected_components, dijkstra
    _, un, ou = np.unique(np.round(p, 5), axis=0, return_index=True, return_inverse=True)
    ou = ou.ravel()
    q = p[un]
    t = ou[tri]
    a = np.concatenate([t[:, 0], t[:, 1], t[:, 2]])
    b = np.concatenate([t[:, 1], t[:, 2], t[:, 0]])
    garde = a != b
    a, b = a[garde], b[garde]
    n = len(q)
    lien = coo_matrix((np.ones(len(a)), (a, b)), (n, n)).tocsr()
    lien = ((lien + lien.T) > 0).astype(float).tocoo()
    pas = coo_matrix((np.linalg.norm(q[lien.row] - q[lien.col], axis=1) + 1e-6, (lien.row, lien.col)), (n, n)).tocsr()
    morceaux, lequel = connected_components(pas)
    print(f"{len(p)} points, {n} soudés, {len(tri)} triangles, {morceaux} morceaux de peau")
    droit = np.stack([au_segment(q, OS[o][1], OS[o][2]) for o in NOMS], 1)
    # Chaque côté ne connaît que ses os ; la queue du modèle passe contre une patte et une aile.
    for k, o in enumerate(NOMS):
        if ".L" in o:
            droit[q[:, 0] < -0.01, k] += 1
        if ".R" in o:
            droit[q[:, 0] > 0.01, k] += 1
    proche = droit.argmin(1)
    loin = np.full((n, len(NOMS)), 9.0)
    for k, o in enumerate(NOMS):
        graines = np.where((proche == k) & (droit[:, k] < 0.09))[0]
        if len(graines) == 0:
            print("aucun point pour", o)
            continue
        # Les graines isolées (une griffe près de la queue) sont écartées : on garde le plus gros paquet.
        sous = pas[graines][:, graines]
        nb, paquet = connected_components(sous)
        taille = np.bincount(paquet)
        graines = graines[taille[paquet] >= max(taille.max() * 0.12, 3)]
        loin[:, k] = dijkstra(pas, indices=graines, min_only=True, limit=0.6)
        loin[graines, k] = 0
    loin[~np.isfinite(loin)] = 9.0
    seuls = loin.min(1) > 1.0  # éclats de peau détachés du reste : l'os le plus proche en ligne droite
    loin[seuls] = droit[seuls]
    w = 1.0 / (loin + 0.012) ** 4
    w /= w.sum(1, keepdims=True)
    marche = coo_matrix((1.0 / (pas.tocoo().data + 0.002), (pas.tocoo().row, pas.tocoo().col)), (n, n)).tocsr()
    marche = diags(1.0 / np.maximum(np.asarray(marche.sum(1)).ravel(), 1e-9)) @ marche
    # Une toile d'aile s'étire en douceur ; une patte ou la tête reste ferme.
    aile = np.isin(np.array(NOMS)[proche], [o for o in NOMS if o.startswith(AILE)])
    for tour in range(60):
        doux = marche @ w
        part = np.where(aile, 0.5, 0.5 if tour < 14 else 0.0)[:, None]
        w = w * (1 - part) + doux * part
    tete = np.isin(np.array(NOMS)[proche], ["SkullControl", "Head.001"])
    w[tete] = 0
    w[tete, NOMS.index("SkullControl")] = 1  # le crâne et les cornes : d'un bloc
    w[:, NOMS.index("SkullControl")] += w[:, NOMS.index("Head.001")]
    w[:, NOMS.index("Head.001")] = 0
    quatre = np.argsort(-w, 1)[:, :4]
    poids = np.take_along_axis(w, quatre, 1)
    poids /= poids.sum(1, keepdims=True)
    return quatre[ou].astype(np.uint8), poids[ou].astype(np.float32), proche[ou]


# --- poses --------------------------------------------------------------------

def unir(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def tour(axe, degres):
    x, y, z = unir(axe)
    a = np.radians(degres)
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + np.sin(a) * k + (1 - np.cos(a)) * k @ k


def vers(a, b):
    """La plus courte rotation de a vers b."""
    a, b = unir(a), unir(b)
    axe = np.cross(a, b)
    if np.linalg.norm(axe) < 1e-8:
        return np.eye(3)
    return tour(axe, np.degrees(np.arctan2(np.linalg.norm(axe), a @ b)))


def cadre(a, n):
    a = unir(a)
    n = unir(np.asarray(n) - a * (np.asarray(n) @ a))
    return np.stack([a, n, np.cross(a, n)], 1)


def sens(nom):
    return OS[nom][2] - OS[nom][1]


MIROIR = np.diag([-1.0, 1, 1])
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
MAIN = OS["Finger1.L.003"][2] - OS["Hand.L"][1]
MAIN_N = np.cross(MAIN, OS["Finger3.L.003"][2] - OS["Hand.L"][1])


def haut(a, avant=0.0):
    """Direction vers la gauche, levée de a degrés, et vers l'avant (positif) ou l'arrière."""
    return np.array([np.cos(np.radians(a)), np.sin(np.radians(a)), avant])


def aile(bras, avant_bras, main, bouts, recul_bras=-.3, avance=.45, recul_main=-.35, vrille=0.0):
    d = {"Arm": vers(sens("Arm.L"), haut(bras, recul_bras)),
         "Forearm": vers(sens("Forearm.L"), haut(avant_bras, avance))}
    a = haut(main, recul_main)
    n = np.array([-np.sin(np.radians(main)), np.cos(np.radians(main)), vrille])
    d["Hand"] = cadre(a, n) @ cadre(MAIN, MAIN_N).T
    plie = unir(np.cross(n, a))  # l'axe de charnière des doigts, dans la toile
    for doigt in (1, 2, 3):
        d[f"Finger{doigt}.001"] = d["Hand"]
        d[f"Finger{doigt}.002"] = tour(plie, -bouts * .45) @ d["Hand"]
        d[f"Finger{doigt}.003"] = tour(plie, -bouts) @ d["Hand"]
    return d


def pose(tronc, cou, tete, gueule, queue, ailes, pattes, bras=((.05, -.35, -.9), (-.05, -.3, 1), (0, -.75, .6)), roulis=0.0,
         monte=0.0, ailes_droites=None):
    """tronc, cou, queue, pattes : pentes en degrés (positif : ça monte). Rend {os: rotation dans le monde}."""
    d = {"Root": np.eye(3)}
    def pente(a, cote=0.0):
        return np.array([np.sin(np.radians(cote)), np.sin(np.radians(a)), np.cos(np.radians(a)) * np.cos(np.radians(cote))])
    d["Hips"] = vers(-sens("Hips"), pente(tronc[0]))
    d["Spine.001"] = vers(sens("Spine.001"), pente(tronc[1]))
    d["Spine.002"] = vers(sens("Spine.002"), pente(tronc[2]))
    for k, (a, c) in enumerate(cou):
        d[f"Spine.00{5 + k}"] = vers(sens(f"Spine.00{5 + k}"), pente(a, c))
    d["SkullControl"] = vers(sens("SkullControl"), pente(*tete))
    d["Head.001"] = d["SkullControl"]
    d["Jaw.002"] = d["SkullControl"] @ tour(X, gueule)  # 0 : la gueule ouverte du modèle ; négatif : elle se ferme
    dernier = d["Hips"]
    for k, (a, c) in enumerate(queue):
        nom = f"Tail.00{k + 1}"
        v = pente(a, c) * [1, 1, -1]
        dernier = vers(dernier @ sens(nom), v) @ dernier
        d[nom] = dernier
    for nom, m in ailes.items():
        d[_du_cote(nom, "L")] = m
    for nom, m in (ailes_droites or ailes).items():
        d[_du_cote(nom, "R")] = MIROIR @ m @ MIROIR
    for nom, v in zip(("Thigh", "Shin", "Foot", "Toes", "Bras", "AvantBras", "Main"), [*pattes, *bras]):
        m = vers(sens(nom + ".L"), v)
        d[nom + ".L"], d[nom + ".R"] = m, MIROIR @ m @ MIROIR
    r = tour(Z, roulis)
    return {n: r @ m for n, m in d.items()}, np.array([0, monte, 0.0])


def _du_cote(nom, cote):
    base, *suite = nom.split(".")
    return ".".join([base, cote, *suite])


def melange(a, b, t):
    """Entre deux poses, sans passer par des rotations impossibles."""
    from scipy.spatial.transform import Rotation as R, Slerp
    return ({n: Slerp([0, 1], R.from_matrix(np.stack([a[0][n], b[0][n]])))(t).as_matrix() for n in a[0]}, a[1] * (1 - t) + b[1] * t)


def onde(p, combien, force_h, force_v, retard=.55):
    return [(force_v * np.sin(p - k * retard) * (.4 + k / combien), force_h * np.sin(p * 1.0 - k * retard - 1.2) * (.3 + k / combien)) for k in range(combien)]


VOL_PATTES = ((-.05, -.35, -.9), (-.05, -.15, -1), (0, -.35, -.9), (0, -.6, -.6))
DEBOUT_PATTES = ((.3, -.55, .8), (.0, -.6, -.8), (.05, -.95, .3), (.05, -.2, 1))
DEBOUT_BRAS = ((.12, -1, -.25), (.0, -1, .12), (0, -.45, .9))


def battre(p, force=1.0):
    """p = 0 : ailes en haut ; elles descendent jusqu'à pi, puis remontent à demi repliées."""
    replie = max(0.0, -np.sin(p)) * force
    return aile(8 + 30 * force * np.cos(p), 4 + 34 * force * np.cos(p - .45), -4 + 38 * force * np.cos(p - 1.0), 16 * np.cos(p - 1.7) * force + 6,
                recul_bras=-.3 - .15 * replie, avance=.45 + .3 * replie, recul_main=-.35 - .55 * replie, vrille=-.12 * np.sin(p) * force)


def cou_vol(p, force=1.0):
    return [(a + force * 3 * np.sin(p - k * .7), 0) for k, a in enumerate((22, 24, 16, 4, -6))]


def vol(t, duree=BATTEMENT):
    u = 2 * np.pi * t / duree
    p = u + .15 * np.sin(u)  # la descente, qui pousse, va plus vite
    q = [(-6 + v, h) for v, h in onde(p, 9, 6, 5)]
    return pose((4, 8, 12), cou_vol(p), (-16 - 3 * np.sin(p - 2.8), 0), -24, q, battre(p), VOL_PATTES, monte=-.03 * np.cos(p - .5))


def souffle(t, duree=BATTEMENT):
    """Les mêmes battements que « vol », cou tendu vers le bas et gueule grande ouverte : on passe de l'un à l'autre sans accroc."""
    corps, monte = vol(t, duree)
    u = 2 * np.pi * t / duree
    p = u + .15 * np.sin(u)
    tremble = 1.2 * np.sin(u * 9)
    autre, _ = pose((4, 8, 12), [(14, 0), (4, 0), (-14, 0), (-28, 0), (-38, 0)], (-50 + tremble, 0), 12 + tremble,
                    [(-6 + v, h) for v, h in onde(p, 9, 6, 5)], battre(p), VOL_PATTES)
    for n in ("Spine.005", "Spine.006", "Spine.007", "Spine.008", "Spine.009", "SkullControl", "Head.001", "Jaw.002"):
        corps[n] = autre[n]
    return corps, monte


def plane(t, duree=4.0):
    p = 2 * np.pi * t / duree
    a = aile(12 + 2 * np.sin(p), 7 + 2.5 * np.sin(p - .6), -2 + 3 * np.sin(p - 1.2), 7 + 3 * np.sin(p - 1.8))
    return pose((2, 5, 8), cou_vol(p, .5), (-12, 0), -24, [(-3 + v, h) for v, h in onde(p, 9, 5, 3)], a, VOL_PATTES, monte=.008 * np.sin(p))


def pique(t, duree=1.2):
    """Il fond : ailes ramenées en arrière, cou tendu, griffes en avant à la fin du geste du jeu."""
    p = 2 * np.pi * t / duree
    a = aile(24 + 1.5 * np.sin(p), 14 + 2 * np.sin(p), 10 + 2.5 * np.sin(p - 1), -4, recul_bras=-.6, avance=.15, recul_main=-1.5)
    return pose((0, 0, 0), [(4, 0), (2, 0), (0, 0), (-2, 0), (-2, 0)], (-6, 0), -14, [(v, h) for v, h in onde(p, 9, 2.5, 2)], a, VOL_PATTES)


SOL_MONTE = -.012  # pour que les griffes touchent le sol


def sol(t, duree=4.0):
    p = 2 * np.pi * t / duree
    s = np.sin(p)
    a = aile(34 + s, 30 + 1.5 * s, -46 + 1.5 * s, -10, recul_bras=-.5, avance=.9, recul_main=-.75)
    q = [(v + b, h) for (v, h), b in zip(onde(p, 9, 9, 1.5, .4), (-28, -30, -24, -14, -6, 0, 2, 4, 6))]
    return pose((-2, 1, 4), [(38 + s, 0), (36, 0), (18, 0), (-4, 0), (-20, 0)], (-30 + 2 * s, 5 * np.sin(p - 1)), -10, q, a, DEBOUT_PATTES, bras=DEBOUT_BRAS, monte=SOL_MONTE + .004 * s)


CHUTE = 4.0  # « mort_choc_s » dans dragon.gd
MORT = 5.6


def mort(t, duree=MORT):
    """Touché en vol, il se cabre, tombe les ailes molles au-dessus de lui, s'écrase à CHUTE et s'affaisse."""
    p = 5.2 * t
    cabre = pose((22, 34, 44), [(50, 6), (54, 10), (46, 12), (34, 8), (20, 4)], (24, 6), 14, [(-26 - 3 * k, 8) for k in range(9)],
                 aile(40, 46, 30, 24), VOL_PATTES)
    tombe = pose((-8, -14, -20), [(-26 + 5 * np.sin(p), 14), (-34 + 6 * np.sin(p - .6), 20), (-38, 22), (-40, 18), (-40, 10)], (-46 + 6 * np.sin(p - 1.2), 0), 2,
                 [(20 + 5 * k + 7 * np.sin(p - k * .5), 10 * np.sin(p * .7 - k * .4)) for k in range(9)],
                 aile(58 + 4 * np.sin(p), 66 + 6 * np.sin(p - .5), 74 + 9 * np.sin(p - 1), 22 + 10 * np.sin(p - 1.6), recul_main=-.6), VOL_PATTES, roulis=16 * np.sin(1.3 * t),
                 ailes_droites=aile(50 + 5 * np.sin(p + 1), 58 + 6 * np.sin(p + .5), 62 + 9 * np.sin(p), 26, recul_main=-.8))
    couche = pose((0, -3, -8), [(-14, 10), (-12, 22), (-6, 34), (0, 42), (0, 46)], (-4, 52), 4, [(-10 + 1.5 * k, 6 * k) for k in range(9)],
                  aile(0, 2, -7, 4, recul_main=-.55), ((.8, -.02, .3), (.3, .02, -1), (.3, -.03, .8), (.2, 0, 1)),
                  bras=((.8, -.08, -.3), (.4, .0, .9), (0, 0, 1)), roulis=4, monte=-.27, ailes_droites=aile(4, 9, -9, 10, recul_main=-.95))
    rebond = pose((6, 4, -6), [(4, 8), (8, 18), (4, 28), (-8, 34), (-18, 36)], (-24, 40), 14, [(6 - 1.0 * k, 5 * k) for k in range(9)],
                  aile(16, 30, 18, 26, recul_main=-.5), ((.7, -.4, .2), (.2, -.3, -1), (.2, -.5, .6), (.2, 0, 1)), roulis=3, monte=-.15, ailes_droites=aile(22, 34, 22, 30, recul_main=-.8))
    doux = lambda a, b: float(np.clip((t - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((t - a) / (b - a), 0, 1)))
    r = melange(vol(0.0), cabre, doux(0, .45))
    r = melange(r, tombe, doux(.55, 1.5))
    r = melange(r, rebond, doux(CHUTE - .12, CHUTE + .1))
    return melange(r, couche, doux(CHUTE + .12, MORT - .2))


GESTES = {"vol": (BATTEMENT, vol, 20), "plane": (4.0, plane, 10), "pique": (1.2, pique, 15), "sol": (4.0, sol, 10), "souffle": (BATTEMENT, souffle, 20), "mort": (MORT, mort, 20)}


# --- fichier ------------------------------------------------------------------

def locale(p):
    """De rotations dans le monde à une pose glTF : {rang d'os: (place, rotation, échelle)}."""
    tours, monte = p
    rendu = {}
    for k, nom in enumerate(NOMS):
        pere, a, _ = OS[nom]
        t = a - OS[pere][1] if pere else a + monte
        r = tours[pere].T @ tours[nom] if pere else tours[nom]
        rendu[k] = (t, mat_q(r), np.ones(3))
    return rendu


def reunir(source):
    """Toute la peau en un seul morceau : un seul dessin."""
    g = Glb(source)
    monde = g.monde(g.repos())
    morceaux, base = {k: [] for k in ("POSITION", "NORMAL", "TEXCOORD_0", "tri")}, 0
    for i, n in enumerate(g.j["nodes"]):
        for prim in g.j["meshes"][n["mesh"]]["primitives"] if "mesh" in n else []:
            at = prim["attributes"]
            m = monde[i]
            p = g.lire(at["POSITION"]).astype(float) @ m[:3, :3].T + m[:3, 3]
            morceaux["POSITION"].append(repere(p))
            nn = g.lire(at["NORMAL"]).astype(float) @ m[:3, :3].T
            morceaux["NORMAL"].append(np.stack([-nn[:, 2], nn[:, 1], nn[:, 0]], 1))
            morceaux["TEXCOORD_0"].append(g.lire(at["TEXCOORD_0"]).astype(float))
            if "TEXCOORD_1" in at:
                ecart = np.abs(g.lire(at["TEXCOORD_1"]).astype(float) - morceaux["TEXCOORD_0"][-1]).max()
                if ecart > 1e-4:
                    print("ATTENTION : le deuxième dépliage diffère de", ecart)
            morceaux["tri"].append(g.lire(prim["indices"])[:, 0].astype(int).reshape(-1, 3) + base)
            base += len(p)
    return g, {k: np.concatenate(v) for k, v in morceaux.items()}


def fabriquer(source, sortie):
    ancien, peau = reunir(source)
    p = peau["POSITION"]
    os4, poids, proche = peser(p, peau["tri"])
    g = Glb()
    g.j["asset"] = dict(ancien.j["asset"])
    for k in ("samplers", "extensionsUsed", "extensionsRequired"):
        if k in ancien.j:
            g.j[k] = [e for e in ancien.j[k] if e not in ("KHR_mesh_quantization", "EXT_meshopt_compression")] if k != "samplers" else ancien.j[k]
    g.j["textures"], g.j["materials"], g.j["images"] = ancien.j["textures"], ancien.j["materials"], []
    for im in ancien.j["images"]:
        v = ancien.j["bufferViews"][im["bufferView"]]
        d = v.get("byteOffset", 0)
        g.j["images"].append({**im, "bufferView": g.vue(bytes(ancien.bin[d:d + v["byteLength"]]))})
    for m in g.j["materials"]:
        m["doubleSided"] = True
        for t in (m["pbrMetallicRoughness"].get("baseColorTexture"), m.get("normalTexture")):
            if t:
                t.pop("texCoord", None)
    n = peau["NORMAL"] / np.maximum(np.linalg.norm(peau["NORMAL"], axis=1, keepdims=True), 1e-9)
    prim = {"attributes": {"POSITION": g.ajouter(p, "VEC3", bornes=True), "NORMAL": g.ajouter(n, "VEC3"),
                           "TEXCOORD_0": g.ajouter(peau["TEXCOORD_0"], "VEC2"), "JOINTS_0": g.ajouter(os4, "VEC4", 5121),
                           "WEIGHTS_0": g.ajouter(poids, "VEC4")},
            "indices": g.ajouter(peau["tri"].reshape(-1, 1), "SCALAR", 5125), "material": 0}
    g.j["meshes"] = [{"name": "Vorndrak", "primitives": [prim]}]
    repos = ({o: np.eye(3) for o in NOMS}, np.zeros(3))
    g.j["nodes"] = [{"name": o, "translation": locale(repos)[k][0].tolist(), "rotation": [0, 0, 0, 1], "scale": [1, 1, 1]} for k, o in enumerate(NOMS)]
    for k, o in enumerate(NOMS):
        if OS[o][0]:
            g.j["nodes"][NOMS.index(OS[o][0])].setdefault("children", []).append(k)
    inverses = np.stack([np.eye(4) for _ in NOMS])
    for k, o in enumerate(NOMS):
        inverses[k, 3, :3] = -OS[o][1]  # rangée comme le veut glTF : colonne après colonne
    g.j["skins"] = [{"joints": list(range(len(NOMS))), "skeleton": 0, "inverseBindMatrices": g.ajouter(inverses.reshape(-1, 16), "MAT4")}]
    g.j["nodes"].append({"name": "Peau", "mesh": 0, "skin": 0})
    g.j["scenes"], g.j["scene"] = [{"nodes": [0, len(NOMS)]}], 0
    for nom, (duree, geste, ips) in GESTES.items():
        animer(g, nom, duree, geste, ips)
    g.ecrire(sortie)
    print(sortie, round(Path(sortie).stat().st_size / 1e6, 1), "Mo,", len(p), "points")
    return g, proche


def animer(g, nom, duree, geste, ips):
    """Seules les rotations bougent, et la place du corps : trois fois moins lourd que tout écrire."""
    temps = np.linspace(0, duree, int(round(duree * ips)) + 1)
    poses = [locale(geste(t)) for t in temps]
    entree = g.ajouter(temps[:, None], "SCALAR", bornes=True)
    a = {"name": nom, "samplers": [], "channels": []}
    for k in range(len(NOMS)):
        v = np.array([p[k][1] for p in poses])
        for i in range(1, len(v)):
            if v[i] @ v[i - 1] < 0:
                v[i] = -v[i]
        pistes = [("rotation", v, "VEC4")]
        if k == 0:
            pistes.append(("translation", np.array([p[0][0] for p in poses]), "VEC3"))
        for quoi, valeurs, genre in pistes:
            a["samplers"].append({"input": entree, "output": g.ajouter(valeurs, genre), "interpolation": "LINEAR"})
            a["channels"].append({"sampler": len(a["samplers"]) - 1, "target": {"node": k, "path": quoi}})
    g.j.setdefault("animations", []).append(a)


if __name__ == "__main__":
    fabriquer(sys.argv[1], sys.argv[2])
