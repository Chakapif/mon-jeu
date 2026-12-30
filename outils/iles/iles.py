"""iles.py — Les sept îles volantes : de la roche arrachée à la terre, collée à ce que l'on touche.
Lit formes.json (exporter_formes.gd), écrit assets/iles/ile_1.glb à ile_7.glb et masques.webp.
Tout est dans le repère des îles. Couleurs des points : r ombre des creux, v dessus herbeux,
b terre, a roche (0 : racine). UV2 : balancement des pierres qui flottent (départ, ampleur en mètres)."""
import sys
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree
import maillage as M

PAS = 0.2
CASES = (4, 2)          # le masque : une case par île
COTE_CASE = 256


def bruit(forme, pas, taille, hasard):
    """Du bruit doux : un point au hasard tous les « taille » mètres."""
    n = [int(np.ceil(f * pas / taille)) + 4 for f in forme]
    g = hasard.uniform(-1, 1, n)
    c = [np.arange(f) * pas / taille + 1.2 for f in forme]
    return ndimage.map_coordinates(g, np.meshgrid(*c, indexing='ij'), order=3, mode='nearest')


def distance_coque(points, tri):
    """Distance signée à la forme touchée (négative dedans)."""
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    sortie = np.empty(len(points))
    for d in range(0, len(points), 20000):
        p = points[d:d + 20000, None]
        ab, ac, ap = b - a, c - a, p - a
        d1, d2 = (ab * ap).sum(-1), (ac * ap).sum(-1)
        bp = p - b
        d3, d4 = (ab * bp).sum(-1), (ac * bp).sum(-1)
        cp = p - c
        d5, d6 = (ab * cp).sum(-1), (ac * cp).sum(-1)

        def seg(o, e, q):
            t = np.clip((q * e).sum(-1) / (e * e).sum(-1), 0, 1)
            return ((q - t[..., None] * e) ** 2).sum(-1)
        bords = np.minimum(np.minimum(seg(a, ab, ap), seg(a, ac, ap)), seg(b, c - b, bp))
        va, vb, vc = d3 * d6 - d5 * d4, d5 * d2 - d1 * d6, d1 * d4 - d3 * d2
        dans = (va >= 0) & (vb >= 0) & (vc >= 0)
        n = np.cross(ab, ac)
        plan = (ap * n).sum(-1) ** 2 / (n * n).sum(-1)
        dist = np.sqrt(np.where(dans, plan, bords).min(1))
        la, lb, lc = (np.linalg.norm(v, axis=-1) for v in (ap, bp, cp))
        num = (ap * np.cross(bp, cp)).sum(-1)
        den = la * lb * lc + (ap * bp).sum(-1) * lc + (bp * cp).sum(-1) * la + (cp * ap).sum(-1) * lb
        tours = np.abs(np.arctan2(num, den).sum(1)) / (2 * np.pi)
        sortie[d:d + 20000] = np.where(tours > 0.5, -dist, dist)
    return sortie


def cellules(p, taille, hasard, relief, penche):
    """Des blocs de roche : chaque cellule a sa saillie et sa face penchée ; entre elles, une fente."""
    bas, haut = p.min(0) - taille * 2, p.max(0) + taille * 2
    n = np.ceil((haut - bas) / taille).astype(int)
    g = (np.stack(np.meshgrid(*[np.arange(k) for k in n], indexing='ij'), -1).reshape(-1, 3)
         + hasard.uniform(0.05, 0.95, (np.prod(n), 3))) * taille + bas
    d, q = cKDTree(g / taille).query(p / taille, k=2, workers=4)
    saillie = hasard.uniform(relief[0], relief[1], len(g))
    pente = hasard.normal(size=(len(g), 3)) * penche
    premier = q[:, 0]
    s = saillie[premier] + ((p - g[premier]) * pente[premier]).sum(1)
    return s, d[:, 1] - d[:, 0]


def distance_segment(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * ab, axis=-1), t


def une_ile(i, formes):
    ile = formes['iles'][i]
    centre, rayon = np.array(ile['centre']), ile['rayon']
    tri = np.array(ile['faces']).reshape(-1, 3, 3)
    fond = -tri[..., 1].min()
    hasard = np.random.default_rng(500 + i)
    demi, dessous = rayon + 1.8, fond + 5.2
    n = [int(2 * demi / PAS) + 1, int((dessous + 0.8) / PAS) + 1, int(2 * demi / PAS) + 1]
    origine = np.array([-demi, -dessous, -demi])
    # Un plan de cases tombe pile entre deux points : le dessus sort bien plat.
    origine[1] = -(n[1] - 4) * PAS + PAS / 2
    axes = [origine[k] + np.arange(n[k]) * PAS for k in range(3)]
    g = np.stack(np.meshgrid(*axes, indexing='ij'), -1)
    p = g.reshape(-1, 3)
    x, y, z = (g[..., k] for k in range(3))
    # La forme touchée, calculée tous les 0,6 m puis lissée entre.
    gros = [np.arange(axes[k][0], axes[k][-1] + 0.6, 0.6) for k in range(3)]
    gg = np.stack(np.meshgrid(*gros, indexing='ij'), -1)
    coque = distance_coque(gg.reshape(-1, 3), tri).reshape(gg.shape[:3])
    coque = ndimage.map_coordinates(coque, [(g[..., k] - gros[k][0]) / 0.6 for k in range(3)], order=1, mode='nearest')

    # La roche : de gros blocs couchés, de plus petits dedans, des bancs, du grain.
    gros_blocs, fente = cellules(p, np.array([2.3, 1.7, 2.3]), hasard, (-0.15, 0.95), 0.24)
    petits, fente2 = cellules(p, np.array([0.9, 0.7, 0.9]), hasard, (-0.1, 0.24), 0.25)
    onde = bruit(n, PAS, 3.0, hasard)
    bancs = ((y * 1.25 + onde * 0.9) % 1.0)
    relief = (gros_blocs - 0.35 * np.exp(-fente / 0.07) + petits - 0.08 * np.exp(-fente2 / 0.10)).reshape(n)
    relief += 0.14 * np.minimum(bancs, 1.0) - 0.05 + onde * 0.25 + bruit(n, PAS, 0.6, hasard) * 0.05
    # Sous l'herbe, une couche de terre lisse, puis la roche ressort peu à peu.
    haut = np.clip((-y - 0.15) / 1.5, 0, 1)
    relief = relief * (0.12 + 0.88 * haut) + 0.06 * (1 - haut)
    f = coque - relief

    # Sous l'île, la roche arrachée finit en pans brisés : quelques grandes masses au milieu, des
    # esquilles autour. Chaque pan est un éclat à facettes, pas une goutte.
    nombre = int(rayon * 1.3) + 3
    for k in range(nombre):
        grand = k < 3
        r, a = rayon * (0.3 if grand else 0.75) * np.sqrt(hasard.random()), hasard.random() * 2 * np.pi
        long = hasard.uniform(2.6, 4.4) if grand else hasard.uniform(0.9, 2.6) * (1.1 - 0.5 * r / rayon)
        large = long * hasard.uniform(0.55, 0.8) if grand else hasard.uniform(0.5, 1.0) * (0.6 + 0.2 * long)
        cx, cz = r * np.cos(a), r * np.sin(a)
        colonne = coque[int((cx + demi) / PAS), :, int((cz + demi) / PAS)]
        touche = axes[1][np.argmax(colonne < 0)] if (colonne < 0).any() else -1.0
        penche = hasard.normal(size=2) * 0.22
        t = np.clip((touche + 1.0 - y) / (long + 1.0), -0.6, 1.4)
        dx, dz = x - cx - penche[0] * t * long, z - cz - penche[1] * t * long
        tour = hasard.random() * 6
        pans = np.full(n, -9.0)
        for c in range(5):
            b = tour + c * 2 * np.pi / 5 + hasard.normal() * 0.25
            pans = np.maximum(pans, dx * np.cos(b) + dz * np.sin(b) - large * hasard.uniform(0.75, 1.15) * (1 - t * hasard.uniform(0.75, 1.1)))
        pans = np.maximum(pans * 0.85, np.maximum((t - hasard.uniform(0.85, 1.05)) * long * 0.8, -t - 0.3))
        f = np.minimum(f, pans - relief * 0.35)

    # Le dessus vient d'un chapeau à part, plat là où l'on marche ; la roche s'arrête juste dessous.
    apotheme = rayon * np.cos(np.pi / 16)
    au_dela = au_dela_de(np.stack([x, y, z], -1).reshape(-1, 3), apotheme).reshape(n)
    eaux = [(np.array(c['eau'][0]) - centre, np.array(c['eau'][1]) - centre, c['largeur'])
            for c in formes['cascades'] if c['ile'] == i]
    toit = -0.14 - np.clip(au_dela, 0, 9) * 1.3
    for q in eaux:
        toit = toit + 1.1 * lit(np.stack([x, y, z], -1), *q)
    # Le vide ne s'ouvre jamais sous les pieds : la roche garde toute sa largeur en haut, puis se creuse.
    f = np.minimum(f, coque - 0.1 + np.clip(-y - 0.7, 0, 3) * 0.25)
    f = np.maximum(f, y - toit)
    f[0], f[-1], f[:, 0], f[:, -1], f[:, :, 0], f[:, :, -1] = (1.0,) * 6

    plein, nombre = ndimage.label(f < 0)
    if nombre > 1:  # les miettes détachées du bloc
        tailles = ndimage.sum(f < 0, plein, range(1, nombre + 1))
        f[(plein > 0) & (plein != 1 + int(np.argmax(tailles)))] = 0.3
    m = M.surface(f, origine, PAS)
    m = M.simplifier(m, int(1800 + rayon * 420), 0.012)
    lire = lambda champ, q: ndimage.map_coordinates(champ, ((q - origine) / PAS).T, order=1, mode='nearest')
    m = M.aretes(m)
    P = m['P']
    # L'ombre des creux : combien de vide autour de chaque point.
    vrai = ndimage.distance_transform_edt(f > 0) * PAS - ndimage.distance_transform_edt(f <= 0) * PAS
    ombre = np.ones(len(P))
    for d, poids in ((0.4, 0.5), (0.9, 0.3), (2.0, 0.22), (4.0, 0.12)):
        ombre -= poids * np.clip(1 - lire(vrai, P + m['N'] * d) / d, 0, 1)
    sous = np.clip(m['N'][:, 1] * -0.5 + 0.1, 0, 0.45)
    ombre = np.clip(ombre - sous, 0.12, 1)
    ondule = lire(onde, P)
    terre = np.clip(1.3 + (P[:, 1] + ondule * 0.5) / 1.1, 0, 1)
    M.habiller(m, ombre, 0.0, terre, 1.0)
    morceaux = [m, chapeau(rayon, eaux, hasard)] + racines(P, m['N'], rayon, fond, hasard) + debris(formes, i, hasard)
    tout = M.reunir(morceaux)
    tout.pop('UV')
    tout['P'] = tout['P'] + centre
    return tout, len(m['F'])


def lit(P, source, bord, large):
    """Le creux du ruisseau (0 hors de l'eau, -0,2 m au fond)."""
    q = P * [1, 0, 1]
    d, t = distance_segment(q, source, bord + (bord - source) * 0.5)
    creux = np.clip((large * (0.36 + 0.16 * t) - d) / 0.45, 0, 1)
    creux = np.maximum(creux, np.clip((large * 0.72 - np.linalg.norm(q - source, axis=-1)) / 0.45, 0, 1))
    return -0.2 * creux


def chapeau(rayon, eaux, hasard):
    """Le dessus : exactement le contour que l'on touche, puis une lèvre de tourbe qui retombe."""
    tours = 96
    a = np.arange(tours) * 2 * np.pi / tours
    s = np.pi / 8
    contour = rayon * np.cos(s / 2) / np.cos(np.mod(a, s) - s / 2)
    flou = lambda ampl: ndimage.gaussian_filter1d(hasard.normal(size=tours), 1.6, mode='wrap') * ampl
    parts = [0.0, 0.25, 0.45, 0.62, 0.76, 0.87, 0.95, 1.0] if eaux else [0.0, 0.5, 0.85, 1.0]
    rangs = [(contour * p, np.zeros(tours)) for p in parts]
    levre = 0.17 + np.clip(flou(0.2), -0.1, 0.2)
    rangs.append((contour + levre, -0.08 + np.minimum(flou(0.05), 0.03)))
    rangs.append((contour + levre * 0.7, -0.3 + flou(0.18)))
    rangs.append((contour - 0.45, -0.75 + flou(0.12)))
    rangs.append((contour * 0.7, np.full(tours, -0.55)))  # le dessous de la motte, fermé
    P = np.concatenate([np.stack([r * np.cos(a), h, r * np.sin(a)], 1) for r, h in rangs])
    for q in eaux:
        P[:, 1] += lit(P, *q) * (P[:, 1] > -0.2)
    k = np.arange(tours)
    k2 = (k + 1) % tours
    F = [np.stack([k + n * tours, k2 + n * tours, k2 + (n + 1) * tours], 1) for n in range(1, len(rangs) - 1)] \
        + [np.stack([k + n * tours, k2 + (n + 1) * tours, k + (n + 1) * tours], 1) for n in range(len(rangs) - 1)]
    m = M.aretes(dict(P=P, F=np.concatenate(F)), 50)
    vert = (m['P'][:, 1] > -0.22) | (np.hypot(m['P'][:, 0], m['P'][:, 2]) < rayon * 0.9)
    bas = np.clip(-m['P'][:, 1] / 0.6, 0, 1) * ~vert
    return M.habiller(m, 1 - 0.65 * bas, vert.astype(float), 1.0 - vert, 1.0)


def au_dela_de(P, apotheme):
    secteur = np.pi / 8
    a = np.mod(np.arctan2(P[:, 2], P[:, 0]), secteur) - secteur / 2
    return np.hypot(P[:, 0], P[:, 2]) * np.cos(a) - apotheme


def racines(P, N, rayon, fond, hasard):
    """Des racines sortent de la terre, suivent la roche puis pendent dans le vide."""
    sortie = []
    possibles = np.where((P[:, 1] < -0.25) & (P[:, 1] > -1.7) & (N[:, 1] < 0.5))[0]
    dessous = np.where((P[:, 1] < -1.7) & (N[:, 1] < -0.3))[0]
    for k in range(int(rayon * 2.6)):
        groupe = possibles if k % 3 else dessous
        if not len(groupe):
            continue
        q = groupe[hasard.integers(len(groupe))]
        dehors = N[q] * [1, 0, 1]
        dehors /= max(np.linalg.norm(dehors), 0.1)
        gros = hasard.uniform(0.03, 0.12) if k % 5 else hasard.uniform(0.13, 0.2)
        long = hasard.uniform(1.2, 3.2) + gros * 14
        pas = max(5, int(long / 0.45))
        ou, cap = P[q] - N[q] * 0.25, N[q] * 0.8 + dehors * 0.3
        trace = [ou]
        for s in range(pas):
            cap = cap + np.array([0, -0.42, 0]) + hasard.normal(size=3) * 0.24
            cap /= np.linalg.norm(cap)
            ou = ou + cap * long / pas
            trace.append(ou)
        trace = np.array(trace)
        r = gros * np.linspace(1, 0.12, len(trace)) ** 0.8
        t = M.tube(trace, r, 5 if gros > 0.1 else 3, bouts=False)
        sortie.append(M.habiller(t, np.linspace(0.35, 0.8, len(trace)).repeat((5 if gros > 0.1 else 3) + 1), 0, 0.3, 0.0))
        for _ in range(hasard.integers(1, 4)):  # des radicelles
            d = hasard.integers(1, len(trace) - 1)
            fil = [trace[d]]
            cap = hasard.normal(size=3) * [1, 0.3, 1] * 0.7 + [0, -0.6, 0]
            for s in range(4):
                cap = cap + [0, -0.35, 0] + hasard.normal(size=3) * 0.3
                fil.append(fil[-1] + cap / np.linalg.norm(cap) * long * 0.12)
            t = M.tube(fil, r[d] * np.linspace(0.6, 0.1, 5), 3, bouts=False)
            sortie.append(M.habiller(t, 0.6, 0, 0.3, 0.0))
    return sortie


def debris(formes, i, hasard):
    """Des pierres restent suspendues sous l'île, loin des ponts et des cascades."""
    ile = formes['iles'][i]
    centre, rayon = np.array(ile['centre']), ile['rayon']
    fond = -np.array(ile['faces'])[:, 1].min()
    sortie, essais = [], 0
    while len(sortie) < int(6 + rayon * 1.1) and essais < 500:
        essais += 1
        a, bas = hasard.random() * 2 * np.pi, hasard.random()
        r = rayon * (1.18 - 0.85 * bas) + hasard.uniform(-0.8, 0.8)
        y = -1.8 - bas * (fond + 2.6)
        ou = np.array([r * np.cos(a), y, r * np.sin(a)])
        monde = ou + centre
        if any(distance_segment(monde[None], np.array(t[k]), np.array(t[k + 1]))[0][0] < 4.5
               for t in formes['trajets'] for k in range(3) if t[k] != t[k + 1]):
            continue
        if any(np.hypot(*(monde - np.array(c['eau'][1]))[[0, 2]]) < c['largeur'] + 3 for c in formes['cascades']):
            continue
        taille = hasard.uniform(0.35, 1.5) ** 1.3 * np.array([1.0, hasard.uniform(0.8, 1.7), hasard.uniform(0.7, 1.0)])
        c = M.placer(M.caillou(taille, hasard, 15), M.tourner(hasard.normal(size=3), hasard.random() * 6), ou)
        sortie.append(M.habiller(c, np.clip(0.75 + 0.35 * c['N'][:, 1], 0.3, 1), 0, hasard.choice([0, 0, 0.6]), 1.0,
                                 uv2=(hasard.random(), hasard.uniform(0.1, 0.3))))
    return sortie


def masques(formes):
    """r : chemin usé, v : herbe, b : terre humide au bord de l'eau. Une case par île."""
    from PIL import Image
    image = np.zeros((CASES[1] * COTE_CASE, CASES[0] * COTE_CASE, 3))
    for i, ile in enumerate(formes['iles']):
        centre, rayon = np.array(ile['centre']), ile['rayon']
        hasard = np.random.default_rng(80 + i)
        t = ((np.arange(COTE_CASE) + 0.5) / COTE_CASE - 0.5) * 2 * (rayon + 1)
        x, z = np.meshgrid(t, t)
        p = np.stack([x, np.zeros_like(x), z], -1)
        doux = bruit((COTE_CASE, COTE_CASE), 2 * (rayon + 1) / COTE_CASE, 1.6, hasard)
        fin = bruit((COTE_CASE, COTE_CASE), 2 * (rayon + 1) / COTE_CASE, 0.5, hasard)
        chemin = np.zeros_like(x)
        entrees = [np.array(q) - centre for t_ in formes['trajets'] for q in (t_[1], t_[2])
                   if np.hypot(*(np.array(q) - centre)[[0, 2]]) < rayon + 0.2 and abs(q[1] - centre[1]) < 0.1]
        if i == len(formes['iles']) - 1:
            entrees.append(np.array(formes['tremplin']) - centre)
        for e in entrees:
            coude = e * 0.5 + np.array([-e[2], 0, e[0]]) / max(np.linalg.norm(e), 1) * hasard.uniform(-1, 1)
            for a, b in ((e * 1.1 if e is not entrees[-1] or i < len(formes['iles']) - 1 else e, coude), (coude, e * 0.02)):
                d, _ = distance_segment(p, a * [1, 0, 1], b * [1, 0, 1] + 1e-6)
                chemin = np.maximum(chemin, np.clip(1.25 - (d + doux * 0.55 + fin * 0.2) / 1.35, 0, 1))
        eau = np.zeros_like(x)
        for c in formes['cascades']:
            if c['ile'] == i:
                a, b = (np.array(q) - centre for q in c['eau'])
                d, _ = distance_segment(p, a * [1, 0, 1], b * [1, 0, 1])
                eau = np.maximum(eau, np.clip(1.6 - (d + fin * 0.25) / (c['largeur'] * 0.62), 0, 1))
        herbe = np.clip(1.05 + doux * 0.75 + fin * 0.3 - chemin * 1.6 - eau * 1.3, 0, 1)
        herbe *= np.clip((rayon + 0.15 - np.hypot(x, z)) / 0.4, 0, 1)
        l, k = (i // CASES[0]) * COTE_CASE, (i % CASES[0]) * COTE_CASE
        image[l:l + COTE_CASE, k:k + COTE_CASE] = np.stack([chemin, herbe, eau], -1)
    return Image.fromarray((image * 255).astype(np.uint8))


def fabriquer(formes, dossier, seulement=None):
    masques(formes).save(dossier + '/masques.webp', lossless=True)
    for i in range(len(formes['iles'])):
        if seulement is None or i in seulement:
            m, roche = une_ile(i, formes)
            M.ecrire('%s/ile_%d.glb' % (dossier, i + 1), [('roche', m)])
            print('ile_%d : %d triangles (roche %d), de %.1f à %.1f m' % (i + 1, len(m['F']), roche,
                  *(m['P'][:, 1].min() - formes['iles'][i]['centre'][1], m['P'][:, 1].max() - formes['iles'][i]['centre'][1])), flush=True)
