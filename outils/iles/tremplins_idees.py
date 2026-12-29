"""tremplins_idees.py — Trois tremplins qui montrent ce qui lance (choix en attente, sujet « tremplin-iles-2 ») :
  c : la faille, de grandes dalles soulevées autour d'une fente d'où sort un geyser ;
  d : le trébuchet, sa nacelle au sol et son contrepoids en l'air ;
  e : la main du géant, un colosse de pierre endormi, sa paume ouverte au sol.
Origine au sol, là où le héros est lancé ; il arrive de +Z, le vide est vers -Z. Ce qui bouge est dans un
second modèle, dont l'origine est le pivot (tremplin_decor.gd le tourne). Couleurs : voir iles.py."""
import os
import sys
import numpy as np
from scipy import ndimage
import maillage as M
import ponts as T
from iles import cellules, distance_segment, bruit

HAUT = T.HAUT


def grille(bas, haut, pas):
    bas = np.asarray(bas, float)
    n = np.ceil((np.asarray(haut) - bas) / pas).astype(int) + 1
    return np.stack(np.meshgrid(*[bas[k] + np.arange(n[k]) * pas for k in range(3)], indexing='ij'), -1), bas


def doux(a, b, k):
    """La réunion de deux formes, fondue sur k mètres."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def os_(p, a, b, ra, rb):
    d, t = distance_segment(p, np.asarray(a, float), np.asarray(b, float))
    return d - (ra * (1 - t) + rb * t)


def boule(p, c, r):
    q = (p - np.asarray(c, float)) / np.asarray(r, float)
    return (np.linalg.norm(q, axis=-1) - 1) * np.min(r)


def sculpter(f, bas, pas, triangles, terre=0.35):
    """Du champ au maillage : bords fermés, miettes retirées, ombre des creux, terre au pied."""
    f = f.copy()
    f[0], f[-1], f[:, 0], f[:, -1], f[:, :, 0], f[:, :, -1] = (1.0,) * 6
    plein, nombre = ndimage.label(f < 0)
    if nombre > 1:
        t = ndimage.sum(f < 0, plein, range(1, nombre + 1))
        petites = np.where(t < t.max() * 0.004)[0] + 1
        f[np.isin(plein, petites)] = 0.3
    m = M.aretes(M.simplifier(M.surface(f, bas, pas), triangles, 0.006), 42)
    P = m['P']
    vrai = (ndimage.distance_transform_edt(f > 0) - ndimage.distance_transform_edt(f <= 0)) * pas
    ombre = np.ones(len(P))
    for d, poids in ((0.15, 0.40), (0.35, 0.32), (0.8, 0.25), (1.6, 0.12)):
        lu = ndimage.map_coordinates(vrai, ((P + m['N'] * d - bas) / pas).T, order=1, mode='nearest')
        ombre -= poids * np.clip(1 - lu / d, 0, 1)
    ombre -= np.clip(-m['N'][:, 1] * 0.35, 0, 0.35)
    return M.habiller(m, np.clip(ombre, 0.10, 1), 0.0, np.clip(1 - P[:, 1] / terre, 0, 0.85), 1.0)


def grain(g, pas, hasard, gros=0.55, fort=0.10):
    """La peau de la roche : des blocs, des fentes, un peu de grain."""
    n = g.shape[:3]
    s, fente = cellules(g.reshape(-1, 3), np.array([gros, gros * 0.8, gros]), hasard, (-0.3, 0.7), 0.25)
    r = (s * fort - fort * 0.9 * np.exp(-fente / 0.05)).reshape(n)
    return r + bruit(n, pas, 0.9, hasard) * fort * 0.45 + bruit(n, pas, 0.25, hasard) * fort * 0.18


def eclat(ou, taille, hasard, terre=0.0, forme=(1.2, 0.8, 1.0)):
    c = M.placer(M.caillou(taille * np.array(forme), hasard), M.tourner(hasard.normal(size=3), hasard.random() * 6), ou)
    return M.habiller(c, np.clip(0.7 + 0.3 * c['N'][:, 1], 0.3, 1), 0, terre, 1)


# --- c : la faille ------------------------------------------------------------------------------

def bord(z, cote):
    """Le bord de la fente, brisé : large sous le héros, fermé aux deux bouts."""
    long = np.clip(1 - ((z + 0.7) / 3.7) ** 2, 0, 1) ** 0.6
    return cote * long * (0.72 + 0.20 * np.sin(z * 2.9 + cote) + 0.12 * np.sin(z * 6.7 + cote * 2.0))


def faille():
    hasard = np.random.default_rng(41)
    pas = 0.075
    g, bas = grille((-4.4, -0.9, -5.0), (4.4, 3.9, 3.8), pas)
    x, y, z = (g[..., k] for k in range(3))
    f = np.full(g.shape[:3], 9.0)
    # De grandes dalles couchées vers dehors, comme une croûte que la pression a crevée.
    dalles = [(-1.75, 0.6, 1.3, 2.3, 0.52), (-1.9, -1.2, 1.5, 3.3, 0.40), (-1.55, -2.9, 1.1, 2.0, 0.62), (-1.5, 2.1, 0.9, 1.0, 0.75),
              (1.75, 0.9, 1.2, 1.7, 0.60), (1.95, -0.7, 1.4, 2.9, 0.44), (1.7, -2.5, 1.3, 2.5, 0.50), (1.4, 2.3, 0.8, 0.8, 0.85),
              (-2.7, -0.2, 1.1, 1.3, 0.85), (2.8, -1.7, 1.1, 1.4, 0.80), (2.6, 0.4, 0.9, 0.9, 0.95)]
    for px, pz, large, haut, penche in dalles:
        cap = np.arctan2(pz * 0.35, px) + hasard.normal() * 0.12
        d = np.array([np.cos(cap), 0, np.sin(cap)])
        monte = np.cos(penche) * HAUT + np.sin(penche) * d
        face = np.cos(penche) * d - np.sin(penche) * HAUT
        q = g - np.array([px, -0.3, pz])
        a, b, c = q @ np.cross(monte, face), q @ monte, q @ face
        epais, fin = hasard.uniform(0.22, 0.36), np.clip(b / haut, 0, 1)
        bout = haut * (1 + 0.28 * np.sign(hasard.normal()) * a / large) + hasard.normal() * 0.1
        pan = np.maximum.reduce([np.abs(a + 0.07 * b * hasard.normal()) - large * 0.62 * (1 - 0.32 * fin),
                                 np.abs(c) - epais * (1.25 - 0.55 * fin), (b - bout) * 0.8, -b - 0.7])
        f = np.minimum(f, pan)
    # La lèvre : le sol se soulève un peu au bord de la fente.
    trou = np.maximum(bord(z, -1) - x, x - bord(z, 1))
    levre = y - 0.30 * np.exp(-np.clip(trou, 0, 9) / 0.42) * (0.75 + 0.35 * bruit(g.shape[:3], pas, 0.8, hasard)) + 0.06
    f = np.minimum(f, np.maximum(levre, trou - 1.5)) - grain(g, pas, hasard, 0.6, 0.11)
    f = np.maximum.reduce([f, -(trou + 0.02 * np.sin(z * 17)), -y - 0.75])  # la fente reste ouverte
    roche = sculpter(f, bas, pas, 9000)
    # Le noir du gouffre, juste au-dessus de l'herbe : l'île dessous n'est pas percée.
    zz = np.linspace(-4.25, 2.85, 48)
    P = np.concatenate([np.stack([bord(zz, c) * 1.06, np.full(48, 0.03), zz], 1) for c in (-1, 1)])
    k = np.arange(47)
    noir = M.normales(dict(P=P, F=np.concatenate([np.stack([k, k + 1, k + 49], 1), np.stack([k, k + 49, k + 48], 1)])))
    if noir['N'][:, 1].mean() < 0:
        noir['F'] = noir['F'][:, ::-1]
        M.normales(noir)
    M.habiller(noir, 0.0, 0, 0, 0.0)
    eclats = []
    for _ in range(46):
        a, r, t = hasard.random() * 2 * np.pi, hasard.uniform(2.0, 4.3), hasard.uniform(0.10, 0.5) ** 1.3
        eclats.append(eclat(np.array([r * np.cos(a), t * 0.2, r * np.sin(a) - 0.5]), t, hasard, hasard.choice([0, 0.5])))
    return {'': [('roche', M.reunir([roche] + eclats)), ('gouffre', noir)]}


# --- d : le trébuchet ---------------------------------------------------------------------------

PIVOT_D = np.array([0, 3.7, -3.1])


def poutre(a, b, gros, hasard, ombre=1.0):
    """Un madrier équarri de a à b, un peu tors, aux arêtes mangées."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    x = (b - a) / np.linalg.norm(b - a)
    z = np.cross(x, HAUT if abs(x[1]) < 0.95 else np.array([0, 0, 1.0]))
    z /= np.linalg.norm(z)
    base = np.stack([x, np.cross(z, x), z], 1) @ M.tourner((1, 0, 0), hasard.normal() * 0.04)
    m = T.planche((np.linalg.norm(b - a), gros * hasard.uniform(0.95, 1.05), gros), hasard, (a + b) / 2, base)
    m['C'][:, 0] *= ombre * 0.92
    return m


def autour(axe):
    axe = np.asarray(axe, float) / np.linalg.norm(axe)
    u = np.cross(axe, HAUT if abs(axe[1]) < 0.9 else np.array([1.0, 0, 0]))
    u /= np.linalg.norm(u)
    return axe, u, np.cross(axe, u)


def ligature(ou, axe, rayon, tours=4, gros=0.032):
    """Une corde serrée autour d'un assemblage."""
    axe, u, v = autour(axe)
    a = np.linspace(0, tours * 2 * np.pi, tours * 9 + 1)
    carre = np.minimum(1 / np.maximum(np.abs(np.cos(a)), np.abs(np.sin(a))), 1.25)
    c = (np.outer(np.cos(a), u) + np.outer(np.sin(a), v)) * (rayon * carre)[:, None]
    return T.corde(ou + c + np.outer((a / a[-1] - 0.5) * tours * gros * 2.1, axe), gros, 5)


def cercle_de_fer(ou, axe, demi):
    """Une bande de fer clouée autour d'un madrier."""
    axe, u, v = autour(axe)
    coins = [(1, 1), (-1, 1), (-1, -1), (1, -1), (1, 1)]
    return [T.corde([ou + demi * (a * u + b * v) + axe * d for a, b in coins], 0.022, 4, **T.FER) for d in (-0.035, 0.0, 0.035)]


def trebuchet():
    hasard = np.random.default_rng(42)
    bois, pierres = [], []
    px, h, pz = 1.12, PIVOT_D[1], PIVOT_D[2]
    for s in (-1, 1):
        x = s * px
        bois += [poutre((x, 0.12, pz + 2.1), (x, 0.12, pz - 1.75), 0.30, hasard),                   # semelle
                 poutre((x * 1.16, 0.15, pz + 1.55), (x, h + 0.32, pz - 0.10), 0.26, hasard),        # jambes en A
                 poutre((x * 1.16, 0.15, pz - 1.45), (x, h + 0.32, pz + 0.10), 0.26, hasard),
                 poutre((x * 1.02, 0.15, pz), (x, h - 0.12, pz), 0.24, hasard),                      # poteau
                 poutre((x * 1.13, 1.45, pz + 1.12), (x * 1.13, 1.45, pz - 1.02), 0.17, hasard),     # entrait
                 poutre((s * 2.35, 0.10, pz), (x * 1.08, 2.0, pz), 0.18, hasard),                    # contrefiche
                 poutre((s * 2.5, 0.09, pz), (x, 0.09, pz), 0.22, hasard)]
        for y, z in ((1.45, pz + 1.02), (1.45, pz - 0.92), (h + 0.08, pz)):
            bois.append(ligature(np.array([x * (1.13 if y < 2 else 1.0), y, z]), (0, 1, 0.1), 0.24))
        bois += cercle_de_fer(np.array([x, h - 0.25, pz]), (0, 1, 0), 0.17)
    for z in (pz + 1.9, pz - 1.6):
        bois.append(poutre((-px - 0.35, 0.30, z), (px + 0.35, 0.30, z), 0.24, hasard))
    bois.append(T.corde([(-px - 0.38, h, pz), (0, h, pz), (px + 0.38, h, pz)], 0.115, 9, **T.FER))
    # Le treuil : son tambour, sa corde, ses bras.
    zt = pz + 1.55
    a = np.linspace(-0.95, 0.95, 5)
    bois.append(M.habiller(M.tube(np.stack([a, np.full(5, 0.78), np.full(5, zt)], 1), 0.17, 9, 2.0, T.LAMES[1]), 0.85, 0, 0, 1))
    bois.append(ligature(np.array([0.0, 0.78, zt]), (1, 0, 0), 0.20, 9, 0.028))
    for s in (-1, 1):
        for r in (0.4, 0.4 + np.pi / 2):
            c, d = np.array([s * 0.86, 0.78, zt]), np.array([0, np.cos(r), np.sin(r)]) * 0.62
            bois.append(poutre(c - d, c + d, 0.07, hasard))
    for _ in range(26):  # des pierres de réserve
        t = hasard.uniform(0.2, 0.55)
        pierres.append(eclat(np.array([hasard.choice([-1, 1]) * hasard.uniform(1.9, 2.9), t * 0.25 + (hasard.random() < 0.25) * 0.3,
                                       pz + hasard.uniform(0.5, 1.9)]), t, hasard, hasard.choice([0, 0.4])))

    # Ce qui bouge : le bras et la nacelle, autour de l'axe.
    panier = np.array([0, 0.20, 0.0]) - PIVOT_D
    sens = panier / np.linalg.norm(panier)
    bras = [poutre(-sens * 1.96, sens * 2.4, 0.34, hasard), poutre(sens * 1.7, panier + [0, 0, -0.62], 0.25, hasard)]
    for d in (-1.4, -0.3, 0.35, 1.75, 2.05, 2.35):
        bras += cercle_de_fer(sens * d, sens, 0.19)
    bras.append(ligature(sens * 1.9, sens, 0.215, 6))
    for k in range(8):  # plancher
        bras.append(T.planche((1.75, 0.07, 0.205), hasard, panier + [0, 0, -0.78 + k * 0.222]))
    for s in (-1, 1):
        bras.append(poutre(panier + [s * 0.62, -0.10, -0.95], panier + [s * 0.62, -0.10, 0.95], 0.13, hasard))
    coins = [np.array([sx * 0.86, 0, sz * 0.86]) for sx, sz in ((-1, 1), (-1, -1), (1, -1), (1, 1))]
    for q in coins:
        bras.append(poutre(panier + q, panier + q + [q[0] * 0.10, 1.02, q[2] * 0.06], 0.11, hasard))
        bras.append(ligature(panier + q * 1.05 + HAUT * 0.9, HAUT, 0.085, 3, 0.02))
    for q, r in zip(coins[:-1], coins[1:]):  # garde-corps, ouvert du côté où l'on arrive
        for y, mou in ((0.92, 0.10), (0.52, 0.07)):
            t = np.linspace(0, 1, 9)
            fil = panier + q * (1 + 0.07 * y) + np.outer(t, (r - q) * (1 + 0.07 * y)) + np.outer(y - np.sin(np.pi * t) * mou, HAUT)
            bras.append(T.corde(fil, 0.028, 5))
        for v in np.linspace(0.12, 0.88, 7):
            p = panier + q + (r - q) * v
            bras.append(T.corde([p + HAUT * 0.02, p + HAUT * 0.27 + (q + r) * 0.02, p + HAUT * 0.50], 0.017, 4))
    haut = panier + np.array([0, 1.0, -0.88])
    for s in (-1, 1):  # haubans vers le bras
        p = haut + [s * 0.88, 0, 0]
        bras.append(T.corde([p, p * 0.5 + sens * 1.0, sens * 2.05], 0.024, 4))

    # Le contrepoids : une huche pleine de pierres, pendue, qui reste d'aplomb. Origine : son axe.
    huche, charge = [], []
    for s in (-1, 1):
        huche.append(poutre((s * 0.46, 0.05, 0), (s * 0.60, -1.75, 0), 0.13, hasard))
        for k in range(5):
            y = -0.72 - k * 0.235
            huche.append(T.planche((1.30, 0.225, 0.07), hasard, (0, y, s * 0.62)))
            huche.append(T.planche((1.24, 0.225, 0.07), hasard, (s * 0.66, y, 0), M.tourner(HAUT, np.pi / 2)))
        for z in (-0.62, 0.62):
            huche.append(poutre((s * 0.66, -0.55, z), (s * 0.66, -1.86, z), 0.12, hasard))
    huche.append(poutre((-0.7, -1.84, 0), (0.7, -1.84, 0), 0.16, hasard))
    huche.append(T.corde([(-0.62, 0, 0), (0, 0, 0), (0.62, 0, 0)], 0.075, 8, **T.FER))
    for y in (-0.86, -1.62):
        q = np.array([(0.71, y, 0.68), (-0.71, y, 0.68), (-0.71, y, -0.68), (0.71, y, -0.68), (0.71, y, 0.68)])
        huche += [T.corde(q + [0, d, 0], 0.024, 4, **T.FER) for d in (-0.03, 0.0, 0.03)]
    for _ in range(34):
        charge.append(eclat(np.array([hasard.uniform(-0.45, 0.45), hasard.uniform(-0.85, -0.52), hasard.uniform(-0.42, 0.42)]),
                            hasard.uniform(0.28, 0.5), hasard))
    return {'': [('ouvrage', M.reunir(bois)), ('roche', M.reunir(pierres))],
            '_mobile': [('ouvrage', M.reunir(bras))],
            '_pendu': [('ouvrage', M.reunir(huche)), ('roche', M.reunir(charge))]}


# --- e : la main du géant -----------------------------------------------------------------------

COUDE = np.array([3.9, -0.1, 0.15])


def main_du_geant(p):
    """Paume au ciel, posée au sol ; les doigts, vers -X, se referment un peu ; l'avant-bras vient de +X."""
    q = (p - [0.05, -0.12, 0.0]) / [1.28, 0.34, 1.12]
    f = (np.linalg.norm(q, axis=-1) - 1) * 0.34                                   # la paume, un coussin
    f = doux(f, os_(p, (0.95, -0.02, -0.62), (0.25, 0.10, -0.95), 0.36, 0.30), 0.18)  # talon, base du pouce
    f = doux(f, os_(p, (0.98, 0.0, 0.55), (0.1, 0.02, 0.92), 0.33, 0.24), 0.18)
    for z in (-0.72, -0.24, 0.24, 0.70):
        f = doux(f, boule(p, (-0.98, 0.0, z), (0.34, 0.27, 0.27)), 0.12)
    # Les doigts : trois os chacun, un bourrelet à chaque pli.
    doigts = [(-0.76, 1.00, 0.255, -0.16), (-0.25, 1.12, 0.265, -0.03), (0.26, 1.04, 0.25, 0.05), (0.74, 0.84, 0.215, 0.16)]
    for k, (z, l, r, ouvre) in enumerate(doigts):
        a, leve = np.array([-1.08, -0.02, z]), 0.16 + 0.07 * k
        for j, (part, plie) in enumerate(((0.62, 0.0), (0.46, 0.62), (0.36, 1.18))):
            d = np.array([-np.cos(leve + plie), np.sin(leve + plie), ouvre * (1 - 0.4 * j)])
            b = a + d / np.linalg.norm(d) * l * part * 1.35
            f = doux(f, os_(p, a, b, r * (1 - 0.10 * j), r * (0.86 - 0.10 * j)), 0.05)
            f = doux(f, boule(p, a, np.full(3, r * (1.08 - 0.10 * j))), 0.04)
            a = b
    pouce = [(0.35, 0.05, -1.05), (-0.25, 0.42, -1.62), (-0.72, 0.98, -1.72), (-0.98, 1.42, -1.55)]  # du côté du vide
    for j in range(3):
        f = doux(f, os_(p, pouce[j], pouce[j + 1], 0.32 - 0.04 * j, 0.27 - 0.05 * j), 0.07)
    f = doux(f, os_(p, (0.95, -0.08, 0), (2.0, 0.02, 0.05), 0.52, 0.50), 0.25)    # poignet, avant-bras
    return doux(f, os_(p, (2.0, 0.02, 0.05), COUDE + [0.5, -0.1, 0], 0.50, 0.92), 0.30)


def tete(p, centre, face):
    """Un vieux visage de pierre, les yeux clos."""
    face = np.asarray(face, float) / np.linalg.norm(face)
    droite = np.cross(HAUT, face)
    droite /= np.linalg.norm(droite)
    q = (p - centre) @ np.stack([droite, np.cross(face, droite), face], 1)
    f = boule(q, (0, 0.10, 0), (0.98, 1.32, 1.02))
    f = doux(f, boule(q, (0, -0.85, 0.30), (0.74, 0.62, 0.72)), 0.25)                            # mâchoire
    for s in (-1, 1):
        f = doux(f, os_(q, (s * 0.10, 0.38, 1.02), (s * 0.74, 0.30, 0.66), 0.20, 0.18), 0.12)     # arcade
        f = doux(f, boule(q, (s * 0.52, -0.22, 0.74), (0.27, 0.22, 0.25)), 0.16)                 # pommette
        f = -doux(-f, boule(q, (s * 0.38, 0.06, 1.02), (0.25, 0.17, 0.24)), 0.07)                # orbite
        f = np.minimum(f, boule(q, (s * 0.38, 0.05, 0.80), (0.19, 0.14, 0.17)))                  # paupière close
        f = doux(f, boule(q, (s * 1.0, 0.0, 0.02), (0.13, 0.34, 0.22)), 0.08)                    # oreille
        f = doux(f, os_(q, (s * 0.20, -0.36, 1.00), (s * 0.52, -0.80, 0.72), 0.09, 0.10), 0.10)  # pli de la joue
    f = doux(f, os_(q, (0, 0.34, 1.02), (0, -0.26, 1.30), 0.12, 0.19), 0.10)                     # nez
    for s in (-1, 1):
        f = doux(f, boule(q, (s * 0.15, -0.27, 1.16), (0.11, 0.09, 0.12)), 0.05)
    f = doux(f, os_(q, (-0.27, -0.52, 1.02), (0.27, -0.52, 1.02), 0.085, 0.085), 0.08)            # lèvres
    f = doux(f, os_(q, (-0.23, -0.72, 0.98), (0.23, -0.72, 0.98), 0.095, 0.095), 0.08)
    f = -doux(-f, os_(q, (-0.33, -0.62, 1.12), (0.33, -0.62, 1.12), 0.045, 0.045), 0.03)          # bouche
    return doux(f, boule(q, (0, -1.02, 0.86), (0.30, 0.22, 0.24)), 0.14)                         # menton


def geant():
    hasard = np.random.default_rng(43)
    pas = 0.055
    g, bas = grille((-3.3, -1.3, -2.4), (5.4, 2.3, 1.9), pas)
    main = sculpter(main_du_geant(g) - grain(g, pas, hasard, 0.42, 0.055), bas, pas, 11000, 0.16)
    main['P'] = main['P'] - COUDE  # elle tourne autour du coude
    # Le corps dort : l'épaule et la tête, à demi sous l'herbe.
    pas = 0.075
    g, bas = grille((2.2, -1.2, -5.0), (8.3, 3.4, 2.6), pas)
    f = boule(g, COUDE + [0.75, -0.75, 0], (1.45, 1.15, 1.35))
    f = doux(f, os_(g, COUDE + [0.7, -0.35, -0.1], (6.6, 0.0, -1.3), 0.95, 1.15), 0.4)
    f = doux(f, boule(g, (6.6, -0.6, -2.4), (1.6, 1.35, 1.7)), 0.4)
    f = np.minimum(f, tete(g, np.array([5.35, 1.25, -2.75]), (-0.62, 0.10, 0.78)))
    pierres = [sculpter(f - grain(g, pas, hasard, 0.55, 0.06), bas, pas, 13000, 0.5)]
    for _ in range(40):  # la terre crevée autour du bras et du cou
        a, t = hasard.random() * 2 * np.pi, hasard.uniform(0.15, 0.6)
        centre, r = (COUDE, hasard.uniform(1.1, 1.8)) if hasard.random() < 0.55 else (np.array([5.4, 0, -2.6]), hasard.uniform(1.2, 2.0))
        pierres.append(eclat(np.array([centre[0] + r * np.cos(a), t * 0.15, centre[2] + r * np.sin(a)]), t, hasard, hasard.choice([0.2, 0.8])))
    return {'': [('roche', M.reunir(pierres))], '_mobile': [('roche', main)]}


def vapeur(chemin, cote=512):
    """Quatre bouffées de vapeur, dans une image de deux cases sur deux."""
    from PIL import Image
    hasard = np.random.default_rng(44)
    n = cote // 2
    y, x = np.mgrid[0:n, 0:n] / n * 2 - 1
    r = np.hypot(x, y)
    image = np.zeros((cote, cote, 4))
    for k in range(4):
        b = sum(bruit((n, n), 1.0, n / c, hasard) * a for c, a in ((3, 0.5), (6, 0.3), (12, 0.2), (26, 0.12), (52, 0.06)))
        a = np.clip((0.62 - r + b * 0.55) / 0.5, 0, 1) * np.clip((0.97 - r) / 0.25, 0, 1)
        relief = np.clip(0.78 - np.gradient(ndimage.gaussian_filter(b, 2), axis=0) * 14 + b * 0.12, 0.45, 1)
        image[(k // 2) * n:(k // 2 + 1) * n, (k % 2) * n:(k % 2 + 1) * n] = np.stack([relief] * 3 + [a ** 1.3], -1)
    Image.fromarray((image * 255).astype(np.uint8)).save(chemin, quality=88, method=6)


if __name__ == '__main__':
    dossier = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'iles')
    vapeur(dossier + '/vapeur.webp')
    for nom, faire in (('c', faille), ('d', trebuchet), ('e', geant)):
        for suite, surfaces in faire().items():
            for genre, m in surfaces:
                m.pop('UV2')
                if genre != 'ouvrage':
                    m.pop('UV')
            M.ecrire('%s/tremplin_%s%s.glb' % (dossier, nom, suite), surfaces)
            print('tremplin_%s%s : %s' % (nom, suite, ', '.join('%s %d' % (g, len(m['F'])) for g, m in surfaces)), flush=True)
