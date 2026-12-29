"""ponts.py — L'escalier et les six ponts : vieille pierre ou cordes et planches.
Écrit assets/iles/passage_0.glb (l'escalier) à passage_6.glb, dans le repère des îles. Le dessus
suit exactement ce que l'on touche (iles_volantes.gd). Matières : « roche » (pierres taillées :
UV2.x vaut 2 et plus, la partie décimale donne leur ton), « ouvrage » (bois, corde, fer : une bande
d'ouvrages.webp chacun), « etoffe » (UV : la bannière ; r : souplesse ; b : départ)."""
import numpy as np
import maillage as M

LARGEUR = 4.0
BANDES = {'bois': (0.0, 0.5), 'corde': (0.5, 0.5625), 'fer': (0.5625, 0.625)}
LAMES = ((0.062, 0.154), (0.166, 0.261), (0.273, 0.373), (0.386, 0.492))  # quatre planches de l'image
CORDE = dict(metres=0.5, bande=(0.505, 0.5575))
FER = dict(metres=0.6, bande=(0.57, 0.62))
HAUT = np.array([0, 1.0, 0])
UN = np.eye(3)


def pierre(taille, hasard, ou, base=UN, usure=0.06, jeu=0.025, sans=((1, -1),), ombre=1.0, mousse=0.0):
    m = M.bloc(taille, hasard, usure, jeu, sans)
    o = ombre * (0.72 + 0.28 * (m['P'][:, 1] > 0))
    m = M.placer(m, base, ou)
    return M.habiller(m, o, hasard.random(), mousse, 1)


def pave(x0, x1, z0, z1, hasard, dessus=0.0, creux=0.07):
    """Un pavé usé, vu de dessus seulement."""
    b = 0.045 + 0.03 * hasard.random()
    y = dessus + hasard.uniform(-0.025, 0.012)
    j = lambda: hasard.uniform(-0.025, 0.025)
    haut = [(x0 + b + j(), y + j() * 0.4, z0 + b + j()), (x1 - b + j(), y + j() * 0.4, z0 + b + j()),
            (x1 - b + j(), y + j() * 0.4, z1 - b + j()), (x0 + b + j(), y + j() * 0.4, z1 - b + j())]
    bas = [(x0, y - creux, z0), (x1, y - creux, z0), (x1, y - creux, z1), (x0, y - creux, z1)]
    P = np.array(haut + bas)
    F = [[0, 2, 1], [0, 3, 2]]
    for k in range(4):
        s = (k + 1) % 4
        F += [[k, s, 4 + s], [k, 4 + s, 4 + k]]
    m = M.normales(dict(P=P, F=np.array(F)))
    return M.habiller(m, np.where(m['P'][:, 1] < y - creux * 0.6, 0.25, 1.0), hasard.random(), 0, 1)


def planche(taille, hasard, ou, base=UN):
    """Une planche fendillée. Le grain court le long de x."""
    x, y, z = np.array(taille) / 2
    c = lambda: hasard.uniform(-0.035, 0.035)
    b = 0.018
    P, UV = [], []
    v0, v1 = LAMES[hasard.integers(4)]
    u0 = hasard.random()
    bouts = [-x + c(), x + c()]
    for sx in range(2):
        ex = bouts[sx]
        for py, pz, v in ((-y, -z, v0), (y - b, -z, v0 + 0.01), (y, -z + b, v0 + 0.015), (y + c() * 0.3, z - b, v1 - 0.015),
                          (y - b, z, v1 - 0.01), (-y, z, v1)):
            P.append((ex + (c() if py > 0 else 0), py, pz + c() * 0.4))
            UV.append((u0 + (ex + x) / 2.0, v))
    F = []
    for k in range(6):
        s = (k + 1) % 6
        F += [[k, s, 6 + s], [k, 6 + s, 6 + k]]
    F += [[0, k + 1, k] for k in range(1, 5)] + [[6, 6 + k, 7 + k] for k in range(1, 5)]
    F = np.array(F)
    P, UV = np.array(P), np.array(UV)
    dehors = P[F].mean(1) / [x, y, z]
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    envers = (n * dehors).sum(1) < 0
    F[envers] = F[envers][:, ::-1]
    m = M.aretes(dict(P=P, F=F, UV=UV), 50)
    o = np.where(m['N'][:, 1] > 0.5, 1.0, 0.55) * hasard.uniform(0.72, 1.12)
    m = M.placer(m, base, ou)
    return M.habiller(m, o, 0, 0, 1)


def corde(trace, rayon, cotes=5, **bande):
    t = M.tube(trace, rayon, cotes, **(bande or CORDE), bouts=False)
    return M.habiller(t, np.clip(0.75 + 0.3 * t['N'][:, 1], 0.4, 1), 0, 0, 1)


def pendue(a, longueur, hasard, rayon=0.03):
    p = [np.array(a, float)]
    for _ in range(5):
        p.append(p[-1] + [hasard.normal() * 0.05, -longueur / 5, hasard.normal() * 0.05])
    return corde(p, np.linspace(rayon, rayon * 0.5, 6), 4)


def pile(hasard, base, ou, hauteur=3.1, bas=-1.7, fer=False):
    """Un pilier de blocs empilés, planté juste devant le bord de l'île."""
    pierres, metal = [], []
    y = bas
    while y < hauteur - 0.1:
        h = min(hasard.uniform(0.38, 0.62), hauteur - y)
        l = 0.92 - 0.12 * (y - bas) / (hauteur - bas)
        b = base @ M.tourner(HAUT, hasard.normal() * 0.035)
        c = ou + HAUT * (y + h / 2) + base @ np.array([hasard.normal() * 0.025, 0, hasard.normal() * 0.025])
        if hasard.random() < 0.45:
            part = hasard.uniform(0.35, 0.65)
            for x, w in ((-l / 2 + part * l / 2, part), (l / 2 - (1 - part) * l / 2, 1 - part)):
                pierres.append(pierre((w * l - 0.015, h, l), hasard, c + b @ np.array([x, 0, 0]), b, 0.06, 0.03))
        else:
            pierres.append(pierre((l, h, l), hasard, c, b, 0.07, 0.03))
        y += h
    pierres.append(ame((0.7, hauteur - bas, 0.7), ou + HAUT * (hauteur + bas) / 2, base))
    b = base @ M.tourner((hasard.normal(), 0, hasard.normal() + 0.01), 0.04)
    pierres.append(pierre((1.12, 0.24, 1.12), hasard, ou + HAUT * (hauteur + 0.1), b, 0.08, 0.05, sans=()))
    if fer:  # la tige qui attire la foudre
        t = np.array([[0, 0.1, 0], [0.01, 0.6, 0.01], [-0.02, 1.0, 0.0], [0.03, 1.45, 0.03]])
        metal.append(corde(ou + HAUT * (hauteur + 0.1) + t @ base.T, [0.06, 0.05, 0.035, 0.006], 5, **FER))
        for yy, r in ((0.32, 0.15), (0.62, 0.11)):
            a = np.linspace(0, 2 * np.pi, 9)
            anneau = np.stack([np.cos(a) * r, np.full(9, yy), np.sin(a) * r], 1)
            metal.append(corde(ou + HAUT * (hauteur + 0.1) + anneau @ base.T, 0.022, 4, **FER))
    # Les racines du pilier : de la roche qui sort de l'île.
    for _ in range(4):
        t = hasard.uniform(0.7, 1.35, 3)
        c = M.placer(M.caillou(t, hasard, 15), M.tourner(hasard.normal(size=3), hasard.random() * 6),
                     ou + base @ np.array([hasard.uniform(-0.35, 0.35), hasard.uniform(-2.0, -0.75), hasard.uniform(0.0, 0.7)]))
        pierres.append(M.habiller(c, np.clip(0.6 + 0.4 * c['N'][:, 1], 0.25, 1), hasard.random(), 0.2, 1))
    return pierres, metal


def voute(longueur, creux, hasard, demi=2.05, pas=0.55):
    """Le dessous d'un passage de pierre : deux flancs et une voûte rugueuse. creux(s) : épaisseur."""
    n = max(4, int(longueur / pas))
    s = np.linspace(0, longueur, n + 1)
    ep = np.array([creux(v) for v in s])
    rangs = [(-demi, 0.0, 0.0), (-demi, 0.4, 0.0), (-demi + 0.03, 1.0, 0), (-demi * 0.33, 1.0, 0.18), (demi * 0.33, 1.0, 0.18),
             (demi - 0.03, 1.0, 0), (demi, 0.4, 0.0), (demi, 0.0, 0.0)]
    P = np.array([[(x + hasard.uniform(-0.09, 0.09) * (0 < part), -0.04 - (e - 0.04) * part + creu + hasard.uniform(-0.1, 0.1) * (part > 0),
                    -(v + hasard.uniform(-0.12, 0.12) * (0 < k < n))) for x, part, creu in rangs]
                  for k, (v, e) in enumerate(zip(s, ep))])
    t = len(rangs)
    F = []
    for k in range(n):
        for j in range(t - 1):
            a, b, c, d = k * t + j, k * t + j + 1, (k + 1) * t + j + 1, (k + 1) * t + j
            F += [[a, b, c], [a, c, d]] if (k + j) % 2 else [[a, b, d], [b, c, d]]
    P, F = P.reshape(-1, 3), np.array(F)
    n_ = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    m_ = P[F].mean(1)
    dehors = np.stack([np.where(np.abs(m_[:, 0]) > demi * 0.8, np.sign(m_[:, 0]), 0), -np.where(np.abs(m_[:, 0]) > demi * 0.8, 0.1, 1.0),
                       np.zeros(len(F))], 1)
    envers = (n_ * dehors).sum(1) < 0
    F[envers] = F[envers][:, ::-1]
    m = M.aretes(dict(P=P, F=F), 45)
    tout = [M.habiller(m, np.where(m['N'][:, 1] < -0.5, 0.35, 0.75), 0.4, 0.1, 1)]
    # Les claveaux : l'arc de pierres qui tient tout.
    v = 0.0
    while v < longueur - 0.3:
        l = hasard.uniform(0.45, 0.75)
        c = min(v + l / 2, longueur - 0.2)
        pente = np.arctan2(creux(min(c + 0.2, longueur)) - creux(max(c - 0.2, 0)), 0.4)
        base = M.tourner((1, 0, 0), -pente)
        for x in (-demi, demi):
            tout.append(pierre((0.34, 0.52, l - 0.02), hasard, (x + hasard.normal() * 0.02, -creux(c) + 0.16, -c), base, 0.05, 0.03, ()))
        v += l
    return tout


def parapet(longueur, hasard, ruine=0.12, debut=0.0):
    tout = []
    for x in (-1, 1):
        y = 0.0
        for rang, h in enumerate((0.44, 0.40, 0.36)):
            v = debut + hasard.uniform(0, 0.3) * (rang > 0)
            while v < longueur - 0.2:
                l = min(hasard.uniform(0.6, 1.25), longueur - v)
                if l > 0.25 and (rang < 2 or hasard.random() > ruine):
                    ep = 0.40 - 0.03 * rang
                    tout.append(pierre((ep, h - 0.012, l - 0.02), hasard,
                                       (x * 2.17 + hasard.normal() * 0.018, y + h / 2, -(v + l / 2)),
                                       M.tourner(HAUT, hasard.normal() * 0.02), 0.05, 0.022, mousse=0.35 * (rang == 0) * hasard.random()))
                v += l
            y += h
        long = longueur - debut
        tout.append(ame((0.27, 0.78, long), (x * 2.17, 0.39, -(debut + long / 2))))
    return tout


def dallage(longueur, hasard, debut=0.0):
    tout, v = [], debut
    while v < longueur:
        l = min(hasard.uniform(0.5, 0.8), longueur - v + 0.02)
        x = -2.02
        while x < 1.99:
            w = hasard.uniform(0.6, 1.2)
            w = 2.02 - x if x + w > 1.6 else w
            tout.append(pave(x, x + w, -(v + l), -v, hasard, 0.0))
            x += w
        v += l
    return tout


def seuil(hasard):
    """Quelques dalles usées sur l'île, à l'entrée du passage."""
    tout = []
    for _ in range(9):
        x, z = hasard.uniform(-1.6, 1.6), hasard.uniform(0.2, 2.6)
        a, b = hasard.uniform(0.3, 0.55), hasard.uniform(0.25, 0.45)
        m = pave(-a, a, -b, b, hasard, 0.025, 0.05)
        tout.append(M.placer(m, M.tourner(HAUT, hasard.random() * 3), (x, 0, z)))
    return tout


def seuils(a, b, hasard, droit=None):
    if droit is None:
        d = (b - a) * [1, 0, 1] / np.linalg.norm((b - a) * [1, 0, 1])
        droit = np.stack([np.cross(d, HAUT), HAUT, -d], 1)
    tout = [M.placer(m, droit, a) for m in seuil(hasard)] if a is not None else []
    return tout + [M.placer(m, droit @ np.diag([-1, 1, -1]), b) for m in seuil(hasard)]


def ame(taille, ou, base=UN):
    """Le cœur sombre d'un ouvrage, au fond des joints : rien ne se voit au travers."""
    x, y, z = np.array(taille) / 2
    P = np.array([(a, b, c) for a in (-x, x) for b in (-y, y) for c in (-z, z)])
    F = np.array([[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]])
    return M.habiller(M.placer(M.facettes(dict(P=P, F=F)), base, ou), 0.22, 0.3, 0.3, 1)


def repere(a, b):
    avant = (b - a) / np.linalg.norm(b - a)
    cote = np.cross(avant, HAUT)
    cote /= np.linalg.norm(cote)
    return np.stack([cote, np.cross(cote, avant), -avant], 1)


def pont_de_corde(a, b, hasard):
    base, longueur = repere(a, b), np.linalg.norm(b - a)
    bois, pierres = [], []
    for k in range(int(longueur / 0.7) + 1):
        s = min((k + 0.5) * 0.7, longueur - 0.25)
        l, x = 4.15 + hasard.uniform(-0.1, 0.25), hasard.normal() * 0.05
        if hasard.random() < 0.14:  # un bout cassé, d'un côté
            perdu = hasard.uniform(0.25, 0.5)
            l, x = l - perdu, x + perdu / 2 * hasard.choice([-1, 1])
        bois.append(planche((l, 0.085, 0.58 + hasard.uniform(-0.05, 0.05)), hasard, (x, -0.045 + hasard.uniform(-0.02, 0.012), -s),
                            M.tourner(HAUT, hasard.normal() * 0.018) @ M.tourner((0, 0, 1), hasard.normal() * 0.006)))
    n = max(6, int(longueur / 1.4))
    s = np.linspace(-0.3, longueur + 0.3, 2 * n + 1)
    onde = lambda ampl: np.interp(s, np.linspace(-1, longueur + 1, n), hasard.normal(size=n)) * ampl
    for x in (-1.75, -0.6, 0.6, 1.75):
        bois.append(corde(np.stack([x + onde(0.02), -0.14 + onde(0.015), -s], 1), 0.05, 4))
    for x in (-2.18, 2.18):
        part = 2 * np.clip(s, 0, longueur) / longueur - 1
        cable = np.stack([np.full(len(s), x) + onde(0.02), 1.28 + 1.55 * part ** 2 + onde(0.015), -s], 1)
        bois.append(corde(cable, 0.06, 5))
        for y in (1.05, 0.52):
            main = np.stack([x + onde(0.03), y + onde(0.03) - 0.03 * np.abs(np.sin(np.pi * s / 1.4)), -s], 1)
            bois.append(corde(main, 0.033, 4))
        for k in range(n):
            v = (k + 0.5) * longueur / n
            haut = np.interp(v, s, cable[:, 1])
            pied = (x * 0.97, -0.12, -v)
            bois.append(corde([pied, ((x + hasard.normal() * 0.02), haut / 2, -v + hasard.normal() * 0.03), (x, haut, -v)], 0.024, 3))
            if hasard.random() < 0.5:  # le nœud
                bois.append(M.habiller(M.placer(M.tube([(0, -0.07, 0), (0, 0, 0), (0, 0.07, 0)], [0.03, 0.06, 0.03], 5, **CORDE),
                                                UN, (x, haut, -v)), 0.7, 0, 0, 1))
    tout = [M.placer(m, base, a) for m in bois]
    for _ in range(int(longueur / 3)):
        v, x = hasard.uniform(0.05, 0.95) * longueur, hasard.choice([-1.9, 1.9, -0.6, 0.6])
        bout = a + base @ np.array([x, -0.15, -v])
        l = hasard.uniform(0.5, 2.4)
        tout.append(pendue(bout, l, hasard))
        if hasard.random() < 0.3:
            tout.append(planche((hasard.uniform(0.7, 1.6), 0.07, 0.4), hasard, bout - HAUT * (l + 0.3),
                                M.tourner((0.2, 0.1, 1), hasard.uniform(0.9, 1.5))))
    return pierres + seuils(a, b, hasard), tout


def pont_de_pierre(a, b, hasard):
    base, longueur = repere(a, b), np.linalg.norm(b - a)
    creux = lambda s: 0.62 + 2.0 * np.abs(2 * np.clip(s / longueur, 0, 1) - 1) ** 2.4
    pierres = dallage(longueur, hasard) + parapet(longueur, hasard, 0.2, 0.9) + voute(longueur, creux, hasard)
    pierres = [M.placer(m, base, a) for m in pierres]
    return pierres + seuils(a, b, hasard), []


def escalier(a, b, hasard, pente, sol=0.0):
    base, longueur = repere(a, b), np.linalg.norm(b - a)
    a_plat = (b - a) * [1, 0, 1]
    a_plat /= np.linalg.norm(a_plat)
    droit = np.stack([np.cross(a_plat, HAUT), HAUT, -a_plat], 1)
    avant = (b - a) / longueur
    pierres = []
    for k in range(int(longueur / 0.6)):
        m = a + avant * (k + 0.5) * 0.6
        if m[1] < sol - 1.0:
            continue
        x = -2.0
        while x < 1.98:
            w = hasard.uniform(0.8, 1.7)
            w = 2.0 - x if x + w > 1.4 else w
            pierres.append(pierre((w - 0.015, 0.46, 0.6 * np.cos(np.radians(pente)) + 0.05), hasard,
                                  m + droit @ np.array([x + w / 2, -0.21 + hasard.uniform(-0.02, 0.008), 0]), droit, 0.05, 0.018,
                                  ((1, -1), (2, -1))))
            x += w
    debut = (sol - 0.5 - a[1]) / avant[1]
    long = longueur - debut
    pierres.append(ame((3.9, 0.3, long - 0.4), a + avant * (debut + long / 2) - base[:, 1] * 0.52, base))
    arche = 7.4
    creux = lambda s: 0.75 + 1.5 * np.abs(2 * ((s / arche) % 1.0) - 1) ** 2.2 if s > 11 else 0.75 + 1.5 * np.clip((s - 3) / 8, 0, 1)
    pierres += [M.placer(m, base, a) for m in parapet(longueur, hasard, 0.16, debut) + voute(longueur, creux, hasard)]
    # D'anciennes piles, cassées net au-dessus du vide.
    for k in range(2, int(longueur / arche) + 1):
        s = k * arche
        c = a + avant * s
        long = min(hasard.uniform(1.6, 3.6), c[1] - 2.3 - 3.6)
        if s > longueur - 2 or long < 0.6:
            continue
        y = -2.0
        while y > -2.0 - long:
            h = hasard.uniform(0.45, 0.7)
            reste = 1 - max(0, (-y - 2.0) / long) ** 2 * 0.65
            for x in (-1.35, 0, 1.35):
                if hasard.random() < reste + 0.1:
                    pierres.append(pierre((1.34, h, 1.5 * reste + 0.25), hasard, c + droit @ np.array([x + hasard.normal() * 0.04, y - h / 2, hasard.normal() * 0.06]),
                                          droit, 0.08, 0.05, (), 0.75))
            y -= h
    return pierres + seuils(None, b, hasard, droit)


def mats(a, pente, bas_escalier, hasard):
    """Deux grands mâts de bois au pied de l'escalier ; leur bannière se voit de loin."""
    bois, toile, pierres = [], [], []
    x = a[0] - bas_escalier / np.tan(np.radians(pente))
    for signe in (-1, 1):
        pied = np.array([x, 0.0, a[2] + signe * (LARGEUR * 0.5 + 0.8)])
        y = np.linspace(-1, 9.3, 9)
        trace = np.stack([np.interp(y, [-1, 3, 9.3], [0, 0.05, -0.12]), y, np.interp(y, [-1, 5, 9.3], [0, 0.07 * signe, 0])], 1)
        t = M.tube(trace + pied, np.linspace(0.21, 0.12, 9), 9, 2.0, (0.02, 0.45))
        bois.append(M.habiller(t, np.repeat(np.linspace(0.6, 1, 9), 10), 0, 0, 1))
        for yy in (2.2, 5.0, 8.35):
            bois.append(corde([pied + [0.0, yy - 0.07, 0.03 * signe], pied + [0.0, yy + 0.07, 0.03 * signe]], 0.215 - 0.009 * yy, 9, **FER))
        bois.append(M.habiller(M.tube([pied + [-0.35, 8.5, 0], pied + [0.8, 8.56, 0], pied + [2.0, 8.48, 0]], [0.06, 0.07, 0.045], 6, 2.0, (0.02, 0.2)), 0.9, 0, 0, 1))
        for xx in (0.32, 1.05, 1.8):
            bois.append(corde([pied + [xx, 8.4, 0.07], pied + [xx, 8.6, 0.0], pied + [xx, 8.4, -0.07]], 0.02, 3))
        nx, ny = 6, 12
        gx, gy = np.meshgrid(np.linspace(0, 1, nx + 1), np.linspace(0, 1, ny + 1))
        P = np.stack([pied[0] + 0.24 + gx * 1.65, pied[1] + 8.42 - gy * 3.9, np.full_like(gx, pied[2])], -1).reshape(-1, 3)
        i = np.arange(ny * (nx + 1)).reshape(ny, nx + 1)[:, :-1].ravel()
        F = np.concatenate([np.stack([i, i + nx + 1, i + 1], 1), np.stack([i + 1, i + nx + 1, i + nx + 2], 1)])
        t = dict(P=P, F=F, N=np.tile([0, 0, 1.0], (len(P), 1)), UV=np.stack([gx.ravel(), gy.ravel()], 1))
        toile.append(M.habiller(t, gy.ravel(), 0, hasard.random(), 1))
        for _ in range(7):
            c = M.placer(M.caillou(hasard.uniform(0.2, 0.42, 3), hasard), UN,
                         pied + [hasard.uniform(-0.4, 0.4), 0.0, hasard.uniform(-0.35, 0.35)])
            pierres.append(M.habiller(c, np.clip(0.7 + 0.3 * c['N'][:, 1], 0.3, 1), hasard.random(), 0.3, 1))
    return pierres, bois, toile


def fabriquer(formes, dossier, genres, pente=24.0, bas_escalier=-2.0):
    """genres : « pierre » ou « corde » pour chaque pont."""
    for t, points in enumerate(formes['trajets']):
        a, b = np.array(points[1]), np.array(points[2])
        hasard = np.random.default_rng(900 + t)
        pierres, bois, toile = [], [], []
        droit = (b - a) * [1, 0, 1]
        droit /= np.linalg.norm(droit)
        base = np.stack([np.cross(droit, HAUT), HAUT, -droit], 1)
        if t == 0:
            pierres = escalier(a, b, hasard, pente)
            p, o, toile = mats(a, pente, bas_escalier, hasard)
            pierres, bois = pierres + p, bois + o
        else:
            p, o = (pont_de_pierre if genres[t - 1] == 'pierre' else pont_de_corde)(a, b, hasard)
            pierres, bois = pierres + p, bois + o
        for bout, s, sens in ((a, 0.5, 1), (b, -0.5, -1)):
            if t == 0 and sens == 1:
                continue  # au pied de l'escalier : les mâts
            for x in (-2.76, 2.76):
                p, o = pile(hasard, base @ np.diag([sens, 1, sens]), bout + droit * s + base @ np.array([x, 0, 0]), 3.0, fer=t > 0 and sens == 1)
                pierres, bois = pierres + p, bois + o
        surfaces = [('roche', M.reunir(pierres))]
        if bois:
            surfaces.append(('ouvrage', M.reunir(bois)))
        if toile:
            surfaces.append(('etoffe', M.reunir(toile)))
        for nom, m in surfaces:  # ce qui ne sert pas ne pèse pas
            m.pop('UV2')
            if nom == 'roche':
                m.pop('UV')
        M.ecrire('%s/passage_%d.glb' % (dossier, t), surfaces)
        print('passage_%d (%s, %.1f m) : %s' % (t, 'escalier' if t == 0 else genres[t - 1], np.linalg.norm(b - a),
              ', '.join('%s %d' % (n, len(m['F'])) for n, m in surfaces)), flush=True)
