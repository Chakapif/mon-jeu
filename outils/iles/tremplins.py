"""tremplins.py — Les deux tremplins : « la pierre du vent » (a) et « les mâts du vent » (b).
Origine au sol, l'élan part vers -Z. Rien de solide n'est ajouté au jeu : tout est au ras du sol ou fin
comme un mât. Matières : « roche » et « ouvrage » (ponts.py), « ruban » : une toile que le souffle
dresse (UV2 : hauteur de l'attache, part de la longueur ; b des points : départ)."""
import numpy as np
import maillage as M
import ponts as T

HAUT, UN = T.HAUT, T.UN
TOILE = (0.64, 0.98)


def secteur(r0, r1, a0, a1, hasard, dessus, creux=0.12, pas=4):
    """Une dalle en part de cercle, usée."""
    j = 0.03 / max(r1, 0.5)
    a = np.linspace(a0 + j, a1 - j, pas)
    y = dessus + hasard.uniform(-0.015, 0.015)
    penche = hasard.normal(size=2) * 0.008
    dedans = np.stack([np.cos(a) * (r0 + 0.02), np.zeros(pas), np.sin(a) * (r0 + 0.02)], 1)
    dehors = np.stack([np.cos(a) * (r1 - 0.02), np.zeros(pas), np.sin(a) * (r1 - 0.02)], 1) * (1 + hasard.normal(size=(pas, 1)) * 0.012)
    tour = np.concatenate([dehors, dedans[::-1]])
    n = len(tour)
    milieu = tour.mean(0)
    haut = milieu + (tour - milieu) * 0.955
    haut[:, 1] = y + haut[:, 0] * penche[0] + haut[:, 2] * penche[1]
    bas = tour.copy()
    bas[:, 1] = y - creux
    k = np.arange(n)
    s = (k + 1) % n
    F = np.concatenate([np.stack([k, s, n + s], 1), np.stack([k, n + s, n + k], 1),
                        np.array([[i, n - 1 - i, i + 1] for i in range(pas - 1)] + [[i + 1, n - 1 - i, n - 2 - i] for i in range(pas - 1)])])
    P = np.concatenate([haut, bas])
    c = P[F]
    no = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    vers = c.mean(1) - (milieu + [0, y - 0.6, 0])
    envers = (no * vers).sum(1) < 0
    F[envers] = F[envers][:, ::-1]
    m = M.aretes(dict(P=P, F=F), 50)
    return M.habiller(m, np.where(m['P'][:, 1] < y - creux * 0.6, 0.2, 1.0), hasard.random(), 0, 1)


def gravure(trace, large, dessus):
    """Un sillon : un trait sombre au creux de la pierre."""
    p = np.asarray(trace, float)
    d = np.gradient(p, axis=0)
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    n = np.stack([-d[:, 1], d[:, 0]], 1) * (large / 2 * np.sin(np.linspace(0.25, np.pi - 0.15, len(p))) ** 0.5)[:, None]
    k = len(p)
    P = np.concatenate([p + n, p - n])
    P = np.stack([P[:, 0], np.full(2 * k, dessus + 0.022), P[:, 1]], 1)
    i = np.arange(k - 1)
    F = np.concatenate([np.stack([i, i + 1, k + i + 1], 1), np.stack([i, k + i + 1, k + i], 1)])
    m = dict(P=P, F=F, N=np.tile([0, 1.0, 0], (2 * k, 1)))
    c = P[F[0]]
    if np.cross(c[1] - c[0], c[2] - c[0])[1] < 0:
        m['F'] = F[:, ::-1]
    return M.habiller(m, 0.12, 0.0, 0, 1)


def socle(hasard, rayon=1.62, dessus=0.035):
    tout = [secteur(0.0, 0.52, k * 2 * np.pi / 3, (k + 1) * 2 * np.pi / 3, hasard, dessus, pas=5) for k in range(3)]
    a = 0.2
    fin = a + 2 * np.pi
    while a < fin - 0.05:
        b = min(a + hasard.uniform(0.62, 0.85), fin)
        b = fin if fin - b < 0.4 else b
        tout.append(secteur(0.54, 1.08, a, b, hasard, dessus))
        a = b
    a = 0.0
    while a < 2 * np.pi - 0.05:
        b = min(a + hasard.uniform(0.42, 0.62), 2 * np.pi)
        b = 2 * np.pi if 2 * np.pi - b < 0.3 else b
        tout.append(secteur(1.10, rayon + hasard.uniform(-0.05, 0.12), a, b, hasard, dessus))
        a = b
    return tout


def spirales(dessus, rayon=0.92):
    """Trois spirales nées du centre : le signe du vent."""
    tout = []
    for k in range(3):
        t = np.linspace(0, 1, 46)
        a = k * 2 * np.pi / 3 - np.pi / 2 + 0.4 + t * 2.1
        bras = np.stack([np.cos(a), np.sin(a)], 1) * (0.06 + t * rayon * 0.62)[:, None]
        centre = bras[-1] * 1.0
        u = np.linspace(0, 1, 46)
        cap = a[-1] + np.pi / 2
        r = rayon * 0.30 * (1 - u * 0.86)
        depart = cap - np.pi / 2
        roule = centre + np.stack([np.cos(depart) * rayon * 0.30, np.sin(depart) * rayon * 0.30])
        b = depart + np.pi + u * 8.2
        boucle = roule + np.stack([np.cos(b) * r, np.sin(b) * r], 1)
        tout.append(gravure(np.concatenate([bras[:-1], boucle]), 0.055, dessus))
    return tout


def ruban(attache, vers, longueur, large, hasard):
    """Une bande de toile déchirée, dessinée dressée par le souffle."""
    n = 12
    t = np.linspace(0, 1, n + 1)
    vers = np.asarray(vers, float)
    cote = np.cross(vers, HAUT)
    cote = cote / max(np.linalg.norm(cote), 1e-6)
    ligne = attache + np.outer(t * longueur, HAUT) + np.outer(t ** 1.6 * longueur * 0.42, vers)
    demi = large / 2 * (1 - 0.72 * t ** 1.5) * (1 + hasard.uniform(-0.18, 0.18, n + 1))
    P = np.concatenate([ligne - cote * demi[:, None], ligne + cote * demi[:, None]])
    i = np.arange(n)
    F = np.concatenate([np.stack([i, n + 1 + i, n + 2 + i], 1), np.stack([i, n + 2 + i, i + 1], 1)])
    v0 = hasard.uniform(TOILE[0], TOILE[1] - large * 0.2)
    m = dict(P=P, F=F, UV=np.stack([np.tile(t * longueur * 0.5, 2) + hasard.random(), np.repeat([v0, v0 + large * 0.2], n + 1)], 1))
    M.normales(m)
    m = M.habiller(m, np.tile(np.linspace(0.8, 1.15, n + 1), 2) * hasard.uniform(0.6, 0.86), 0, hasard.random(), 1)
    m['UV2'] = np.stack([np.full(2 * (n + 1), attache[1]), np.tile(t, 2)], 1)
    return m


def pierre_du_vent():
    hasard = np.random.default_rng(31)
    pierres = socle(hasard) + spirales(0.035 + 0.012)
    # La langue de pierre : elle s'effile vers le vide, à l'opposé de l'arrivée.
    z, demi = -1.72, 0.98
    for long, fin in ((0.95, 0.74), (0.9, 0.5), (0.95, 0.24), (0.8, 0.02)):
        P = [(-demi + 0.02, z), (demi - 0.02, z), (fin, z - long + 0.03), (-fin, z - long + 0.03)]
        moities = ([(P[0], (0.0 - 0.015, z), (-0.015, z - long + 0.03), P[3])] + [((0.015, z), P[1], P[2], (0.015, z - long + 0.03))]
                   if fin > 0.3 else [P])
        for q in moities:
            q = np.array(q) + hasard.normal(size=(4, 2)) * 0.014
            m = T.pave(-1, 1, -1, 1, hasard, 0.05, 0.12)
            u, w = (m['P'][:, 0] + 1) / 2, (m['P'][:, 2] + 1) / 2
            bas = q[0] * (1 - u)[:, None] + q[1] * u[:, None]
            loin = q[3] * (1 - u)[:, None] + q[2] * u[:, None]
            plan = bas * (1 - w)[:, None] + loin * w[:, None]
            m['P'] = np.stack([plan[:, 0], m['P'][:, 1], plan[:, 1]], 1)
            m['F'] = m['F'][:, ::-1]
            M.normales(m)
            pierres.append(m)
        z, demi = z - long, fin
    for s in (-1, 1):  # deux sillons qui filent vers la pointe
        t = np.linspace(0, 1, 24)
        pierres.append(gravure(np.stack([s * (0.62 - 0.56 * t ** 1.2), -1.25 - 3.5 * t], 1), 0.05, 0.062))
    # Des éclats dressés autour, couchés vers dehors par des siècles de souffle.
    for a in np.radians([18, 47, 133, 162, 205, 236, 304, 335]):
        r = hasard.uniform(1.86, 2.15)
        d = np.array([np.cos(a), 0, np.sin(a)])
        t = np.array([hasard.uniform(0.3, 0.5), hasard.uniform(0.35, 0.85), hasard.uniform(0.14, 0.2)])
        base = np.stack([np.cross(HAUT, d), HAUT, d], 1) @ M.tourner((1, 0, 0), hasard.uniform(0.35, 0.7))
        pierres.append(T.pierre(t, hasard, d * r + HAUT * t[1] * 0.3, base, 0.09, 0.08, ()))
    return [('roche', M.reunir(pierres))]


def mats_du_vent():
    hasard = np.random.default_rng(32)
    pierres = [m for m in socle(hasard, 1.5) if hasard.random() > 0.12]
    bois, rubans = [], []
    # Au milieu, une grille de fer d'où monte l'air.
    a = np.linspace(0, 2 * np.pi, 29)
    for r in (0.66, 0.44):
        bois.append(T.corde(np.stack([np.cos(a) * r, np.full(29, 0.085), np.sin(a) * r], 1), 0.03, 5, **T.FER))
    for x in np.linspace(-0.5, 0.5, 6):
        l = np.sqrt(0.66 ** 2 - x ** 2)
        bois.append(T.corde([(x, 0.075, -l), (x, 0.08, 0), (x, 0.075, l)], 0.02, 4, **T.FER))
    sommets = []
    for k, angle in enumerate(np.radians([20, 70, 110, 160, 218, 322])):  # rien devant, vers -Z : on s'élance par là
        d = np.array([np.cos(angle), 0, np.sin(angle)])
        long, penche = hasard.uniform(4.9, 6.0), hasard.uniform(0.20, 0.27)
        pied = d * 1.78
        t = np.linspace(0, 1, 8)
        courbe = pied - HAUT * 0.3 + np.outer(t * long, HAUT) + np.outer((penche * t + 0.10 * t ** 2.4) * long, d)
        m = M.tube(courbe, np.linspace(0.085, 0.032, 8), 7, 2.0, (0.166, 0.261))
        bois.append(M.habiller(m, np.repeat(np.linspace(0.65, 1.0, 8), 8), 0, 0, 1))
        for part in (0.30, 0.62, 0.93):
            p = np.array([np.interp(part, t, courbe[:, c]) for c in range(3)])
            bois.append(T.corde([p - HAUT * 0.07, p + HAUT * 0.07], 0.095 - 0.045 * part, 7))
        sommets.append(np.array([np.interp(0.55, t, courbe[:, c]) for c in range(3)]))
        for part, l, w in ((0.99, 2.6, 0.34), (0.86, 1.7, 0.24), (0.68, 1.1, 0.18)):
            p = np.array([np.interp(part, t, courbe[:, c]) for c in range(3)])
            rubans.append(ruban(p, d, l * hasard.uniform(0.8, 1.15), w, hasard))
        for _ in range(3):
            c = M.placer(M.caillou(hasard.uniform(0.12, 0.24, 3), hasard), UN, pied + [hasard.uniform(-0.2, 0.2), 0, hasard.uniform(-0.2, 0.2)])
            pierres.append(M.habiller(c, np.clip(0.7 + 0.3 * c['N'][:, 1], 0.3, 1), hasard.random(), 0.2, 1))
    for a_, b_ in zip([4, 0, 1, 2, 3], [3, 5, 0, 1, 2]):  # la corde passe d'un mât à l'autre, ouverte devant
        p, q = sommets[a_], sommets[b_]
        t = np.linspace(0, 1, 9)
        fil = p + np.outer(t, q - p) - np.outer(np.sin(np.pi * t) * 0.28, HAUT)
        bois.append(T.corde(fil, 0.02, 4))
        for v in (0.3, 0.55, 0.78):
            rubans.append(ruban(np.array([np.interp(v, t, fil[:, c]) for c in range(3)]), (p + q) * [1, 0, 1] / np.linalg.norm((p + q) * [1, 0, 1]),
                                hasard.uniform(0.35, 0.6), 0.12, hasard))
    return [('roche', M.reunir(pierres)), ('ouvrage', M.reunir(bois)), ('ruban', M.reunir(rubans))]


def fabriquer(dossier):
    for nom, surfaces in (('a', pierre_du_vent()), ('b', mats_du_vent())):
        for genre, m in surfaces:
            if genre != 'ruban':
                m.pop('UV2')
            if genre == 'roche':
                m.pop('UV')
        M.ecrire('%s/tremplin_%s.glb' % (dossier, nom), surfaces)
        print('tremplin_%s : %s' % (nom, ', '.join('%s %d' % (g, len(m['F'])) for g, m in surfaces)))
