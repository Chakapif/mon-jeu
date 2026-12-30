"""forger.py <ce qu'on forge> <entrée> <sortie>.glb : de la vraie ferronnerie, barre par barre.

    porte   la herse, les ferrures et la barre de la porte de guerre ; entrée : son modèle, qui n'est pas touché
    garm    un maillon et le collier de Garm ; entrée : le modèle de Garm, pour la place du cou

Rien n'est droit ni lisse : chaque barre est battue (sections et axes irréguliers), rivée, cerclée d'un collier à chaque
croisement. Les couleurs servent à fer_forge.gdshader : rouge, les creux ; vert, les arêtes usées ; bleu, un ton par pièce.
Coordonnées du jeu (y en haut) partout ; Blender ne sert qu'à lisser et à écrire le fichier."""
import sys, math, json, struct, random
import bpy
import numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

quoi, entree, sortie = sys.argv[-3:]
R = random.Random(7)
ARETE = .95
bruit = lambda p, e: np.array([noise.noise(Vector(np.asarray(p) / e + d)) for d in (0., 31.7, 77.3)])


class Tas:
    """Des morceaux de fer : points, faces, et un ton par morceau."""
    def __init__(s): s.P, s.F, s.T, s.U, s.n = [], [], [], [], 0
    def mettre(s, P, F, ton=None, use=None):
        """« use » : pour chaque face, ce que le frottement lui a pris, de 0 à 1."""
        s.U += list(use) if use is not None else [.08] * len(F); P = np.asarray(P, float); s.P.append(P); s.F += [tuple(i + s.n for i in f) for f in F]; s.T.append(np.full(len(P), R.random() if ton is None else ton)); s.n += len(P)
    def points(s): return np.concatenate(s.P)


def profil(l, h, coin):
    a, b, c = l / 2, h / 2, coin
    return [(-a + c, -b), (a - c, -b), (a, -b + c), (a, b - c), (a - c, b), (-a + c, b), (-a, b - c), (-a, -b + c)]


def rond(l, h, cotes=18):
    """Une section ronde de fer battu : jamais un cercle parfait."""
    return [(l / 2 * math.cos(6.28319 * k / cotes) * R.uniform(.97, 1.03), h / 2 * math.sin(6.28319 * k / cotes) * R.uniform(.97, 1.03)) for k in range(cotes)]


def le_long(tas, axe, cotes, coin=.02, battu=.006, ondule=.012, serre=lambda u: (1., 1.), haut=(0, 0, 1), ferme=False, ton=None, section=None, usure=None):
    """Une barre le long de « axe » (points), de section « cotes » ; « serre(u) » change sa section de u = 0 à 1.
    « section » : d'autres points de section (rond()) ; « usure(i, j) » : ce que le frottement a pris à chaque face."""
    axe = np.asarray(axe, float); n = len(axe); P, F = [], []; pr = section or profil(*cotes, coin); m = len(pr); g = R.uniform(0, 99)
    for i, c in enumerate(axe):
        d = axe[(i + 1) % n] - axe[i - 1] if ferme else axe[min(i + 1, n - 1)] - axe[max(i - 1, 0)]; d /= np.linalg.norm(d); w = np.asarray(haut, float); a = np.cross(w, d); a /= np.linalg.norm(a); b = np.cross(d, a)
        c = c + bruit(c + g, .8) * ondule; sx, sy = serre(i / (n - 1)); t = noise.noise(Vector((i * .23, g, 0))) * .05; ct, st = math.cos(t), math.sin(t)
        for x, y in pr:
            x, y = x * sx, y * sy; q = c + a * (x * ct - y * st) + b * (x * st + y * ct); P.append(q + bruit(q + g, .09) * battu)
    for i in range(n if ferme else n - 1):
        k = (i + 1) % n
        for j in range(m): F.append((i * m + j, i * m + (j + 1) % m, k * m + (j + 1) % m, k * m + j))
    U = [usure(i, j) if usure else ARETE * R.uniform(.55, 1.) if j % 2 else .06 for i in range(n if ferme else n - 1) for j in range(m)]   # une face sur deux est l'arête cassée
    if not ferme: F += [tuple(range(m))[::-1], tuple((n - 1) * m + j for j in range(m))]; U += [.3, .3]
    tas.mettre(P, F, ton, U)


def rivet(tas, c, n, r, h=.55, cotes=8, ton=None):
    """Une tête battue, jamais tout à fait ronde."""
    n = np.asarray(n, float) / np.linalg.norm(n); a = np.cross(n, (0, 1, 0) if abs(n[1]) < .9 else (1, 0, 0)); a /= np.linalg.norm(a); b = np.cross(n, a); P, F = [], []; el = R.uniform(.9, 1.12); d = R.uniform(0, 1)
    for k, (rr, hh) in enumerate(((1.12, -.15), (1., .22 * h), (.72, .72 * h))):
        for j in range(cotes): t = 6.2832 * (j + d) / cotes; P.append(c + (a * math.cos(t) * el + b * math.sin(t) / el) * rr * r * R.uniform(.94, 1.06) + n * hh * r)
    P.append(c + n * h * r)
    for k in range(2):
        for j in range(cotes): F.append((k * cotes + j, k * cotes + (j + 1) % cotes, (k + 1) * cotes + (j + 1) % cotes, (k + 1) * cotes + j))
    F += [(2 * cotes + j, 2 * cotes + (j + 1) % cotes, 3 * cotes) for j in range(cotes)]; tas.mettre(P, F, ton, [.1] * cotes + [.35] * cotes + [.75] * cotes)


def ligne(a, b, pas): n = max(2, int(np.linalg.norm(np.subtract(b, a)) / pas) + 1); return np.linspace(a, b, n)


def lire(f):
    b = open(f, 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; return json.loads(b[20:20 + n]), b[28 + n:]


def acces(j, o, i):
    a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]; t = {5126: '<f4', 5123: '<u2', 5125: '<u4', 5121: 'u1'}[a['componentType']]; c = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
    return np.frombuffer(o, t, a['count'] * c, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, c)


def morceaux(j, o, nom):
    """Les pièces séparées d'un maillage : (points, triangles) de chacune."""
    p = next(m for m in j['meshes'] if m['name'] == nom)['primitives'][0]; P = acces(j, o, p['attributes']['POSITION']).astype(float); F = acces(j, o, p['indices']).reshape(-1, 3).astype(int)
    _, un, q = np.unique(np.round(P, 3), axis=0, return_index=True, return_inverse=True); q = q.ravel(); P = P[un]; F = q[F]; pa = np.arange(len(P))
    def f(x):
        while pa[x] != x: pa[x] = pa[pa[x]]; x = pa[x]
        return x
    for a, b, c in F: pa[f(a)] = f(b); pa[f(c)] = f(b)
    r = np.array([f(x) for x in range(len(P))]); sortis = []
    for x in np.unique(r):
        i = np.where(r == x)[0]; ou = np.full(len(P), -1); ou[i] = np.arange(len(i)); g = F[r[F[:, 0]] == x]; g = g[(g[:, 0] != g[:, 1]) & (g[:, 1] != g[:, 2]) & (g[:, 0] != g[:, 2])]; sortis.append((P[i], ou[g]))
    return sortis


def coups(P, ou):
    """Des coups de bélier : le fer rentre, d'un seul côté, tout autour du point frappé."""
    P = P.copy()
    for x, y, r, creux in ou: P[:, 2] += creux * np.exp(-((P[:, 0] - x) ** 2 + (P[:, 1] - y) ** 2) / (r * r))
    return P


def objet(nom, tas, mat, abri=()):
    """Le maillage, ses arêtes vives, et ses couleurs : creux (rayons lancés autour), usure (arêtes qui sortent), ton."""
    P = tas.points(); me = bpy.data.meshes.new(nom); me.from_pydata([(x, -z, y) for x, y, z in P], [], tas.F); me.validate()
    import bmesh
    b = bmesh.new(); b.from_mesh(me); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.normal_update(); arbre = BVHTree.FromBMesh(b); b.verts.ensure_lookup_table()
    dirs = [Vector((math.cos(k * 2.39996) * math.sqrt(1 - ((k + .5) / 20) ** 2), math.sin(k * 2.39996) * math.sqrt(1 - ((k + .5) / 20) ** 2), (k + .5) / 20)) for k in range(20)]; col = []
    for v in b.verts:
        n = v.normal; q = n.to_track_quat('Z', 'Y'); o = v.co + n * .006; pris = 0
        for d in dirs:
            h = arbre.ray_cast(o, q @ d, .35)
            if h[0] is not None: pris += 1 - h[3] / .35
        col.append(1 - min(1, pris / 20 * 1.7))
    b.to_mesh(me); b.free(); T = np.concatenate(tas.T); assert len(me.polygons) == len(tas.U); c = me.color_attributes.new('Color', 'BYTE_COLOR', 'CORNER')
    for f in me.polygons:
        for li, vi in zip(f.loop_indices, f.vertices): c.data[li].color = (col[vi], tas.U[f.index], float(T[vi]), 1)
    me.color_attributes.active_color = c; me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.set_sharp_from_angle(angle=math.radians(38)); me.materials.append(mat); ob = bpy.data.objects.new(nom, me); bpy.context.scene.collection.objects.link(ob)
    print('FORGE', nom, sum(len(p.vertices) - 2 for p in me.polygons), 'triangles', np.round(P.min(0), 2).tolist(), np.round(P.max(0), 2).tolist()); return ob


bpy.ops.wm.read_factory_settings(use_empty=True); fer = bpy.data.materials.new('acier'); j, o = lire(entree)

if quoi == 'porte':
    BELIER = ((.55, 1.7, .8, .15), (-1.3, 2.6, .55, .08), (2.6, 1.1, .5, .06))
    h = Tas(); X = [-3.80, -3.34, -2.88, -2.41, -1.95, -1.49, -1.02, -.56, -.10, .10, .56, 1.02, 1.49, 1.95, 2.41, 2.88, 3.34, 3.80]; X = [x for x in X if abs(x) != .10] + [0.]; X.sort()
    Y = [1.14, 1.88, 2.62, 3.37, 4.11, 4.85, 5.59, 6.33]
    for x in X:   # un montant carré, épais, et sa pointe en feuille, battue d'une pièce avec lui
        g = R.uniform(-.03, .03); le_long(h, ligne((x, .62 + g, -.07), (x, 6.5, -.07), .13), (.165, .165), .026, .007, .011, haut=(0, 0, 1), ton=(t := R.random()))
        f = R.uniform(.93, 1.08); le_long(h, np.array([(x, y + g, -.07) for y in (.66, .6, .53, .42, .28, .12, .0)]), (.165, .165), .022, .006, .006, haut=(0, 0, 1), ton=t, serre=lambda u: ((1.0, 1.3, 1.62, 1.5, 1.05, .5, .06)[round(u * 6)] * f, (1.0, 1.05, .9, .74, .56, .34, .06)[round(u * 6)]))
        le_long(h, ligne((x, .60 + g, -.07), (x, .72 + g, -.07), .06), (.225, .225), .03, .006, 0, haut=(0, 0, 1))
    for y in Y:   # deux plates par rang, qui se recouvrent au milieu
        for c in (-1, 1): d = R.uniform(-.02, .02); le_long(h, ligne((c * 3.93, y + d, .062), (-c * .16, y - d, .066 if c > 0 else .074), .15), (.23, .072), .018, .006, .010, haut=(0, 0, 1))
        for x in X:
            z = .105 if abs(x) > .2 else .118; a = R.uniform(-.05, .05); s = .30
            # le collier : une bande battue en travers, repliée derrière le montant, et sa tête de rivet
            le_long(h, np.array([(x - .135, y + a * .3, -.10), (x - .128, y + a * .2, .03), (x - .10, y, z), (x, y, z + .012), (x + .10, y, z), (x + .128, y - a * .2, .03), (x + .135, y - a * .3, -.10)]), (.032, .115), .010, .004, .002, haut=(0, 1, 0))
            rivet(h, np.array((x + R.uniform(-.012, .012), y + R.uniform(-.012, .012), z + .026)), (0, 0, 1), .052 * R.uniform(.92, 1.1), .8)
    h.P = [coups(p, BELIER) for p in h.P]; objet('herse_acier', h, fer)
    for cote in ('gauche', 'droit'):
        t = Tas(); s = 1 if cote == 'gauche' else -1
        for P, F in morceaux(j, o, f'battant_{cote}_acier'):
            e = P.max(0) - P.min(0); c = (P.max(0) + P.min(0)) / 2
            if abs(e[0] - e[1]) < .02 and e[0] < .2 and abs(e[2] - e[0]) < .03: rivet(t, np.array((c[0], c[1], c[2] - e[2] * .28)), (0, 0, 1 if c[2] > 0 else -1), e[0] * .62, .8); continue
            if e[0] > 3 and e[1] < .7 or e[1] > 8:   # une plate : refaite, battue
                if e[1] > 8: le_long(t, ligne((c[0], c[1] - e[1] / 2, c[2]), (c[0], c[1] + e[1] / 2, c[2]), .16), (e[0], e[2]), .02, .006, .008, haut=(0, 0, 1))
                else: le_long(t, ligne((c[0] - e[0] / 2, c[1], c[2]), (c[0] + e[0] / 2, c[1], c[2]), .14), (e[1], e[2]), .02, .007, .008, haut=(0, 0, 1))
                continue
            m = bpy.data.meshes.new('x'); m.from_pydata(P.tolist(), [], F.tolist()); import bmesh; b = bmesh.new(); b.from_mesh(m)
            for _ in range(2):
                longues = [q for q in b.edges if q.calc_length() > .16]
                if longues: bmesh.ops.subdivide_edges(b, edges=longues, cuts=1); bmesh.ops.triangulate(b, faces=b.faces)
            b.verts.ensure_lookup_table(); b.verts.index_update(); Q = np.array([v.co for v in b.verts]); G = [tuple(v.index for v in q.verts) for q in b.faces]; b.free()
            t.mettre([q + bruit(q, .1) * .007 for q in Q], G)
        dx = -3.9 * s; t.P = [coups(p + (dx, 0, 0), [(x, y, r, k * .45) for x, y, r, k in BELIER]) - (dx, 0, 0) for p in t.P]; objet(f'battant_{cote}_acier', t, fer)

if quoi == 'garm':
    # D574 : le collier faisait jouet. Moins de pièces, plus lourdes et plus sales : une sangle de cuir épaisse, une seule bande
    # de fer battu rivée dessus et fermée sur la nuque par un recouvrement, l'attache sous la gorge. Plus de bourrelets,
    # de cercles d'ornement ni de plaques en rang. Garm fait 17,5 m au garrot : tout est en mètres de Garm géant (K).
    # SERRE : le collier rentre dans le poil. Choix provisoire.
    SERRE = .88
    # Le collier d'avant dit où est son cou : son milieu, son plan, ses deux rayons. En unités du modèle (le loup fait 0,85 au garrot).
    j, o = lire(entree); p = next(p for m in j['meshes'] for p in m['primitives'] if j['materials'][p['material']]['name'] == 'fer'); P = acces(j, o, p['attributes']['POSITION']).astype(float)
    C = (P.min(0) + P.max(0)) / 2; _, _, V = np.linalg.svd(P - P.mean(0), full_matrices=False); axe = V[2] * np.sign(V[2][2]); u = np.cross((0, 1, 0), axe); u /= np.linalg.norm(u); v = np.cross(axe, u)
    ru, rv = np.abs((P - C) @ u).max() * SERRE, np.abs((P - C) @ v).max() * SERRE; print('FORGE cou', C.round(3), axe.round(3), round(ru, 3), round(rv, 3)); K = .85 / 17.5   # K : un mètre de Garm géant
    sur = lambda t, plus=0., large=0.: C + u * math.cos(t) * (ru + plus) + v * math.sin(t) * (rv + plus) + axe * large
    dehors = lambda t: (u * math.cos(t) * rv + v * math.sin(t) * ru) / math.hypot(math.cos(t) * rv, math.sin(t) * ru)
    n = 128; T = [6.28319 * i / n for i in range(n)]
    def bande(tas, large, epais, plus, battu, coin, ton=None, decale=0., tord=0., bosses=0., use=.75):
        """Un cercle large : anneau de section plate, dont le plat suit l'axe du cou. « tord » : la bande ondule, mal tendue ;
        « bosses » : les coups reçus, larges d'un mètre ou deux ; « use » : ce que le frottement prend aux arêtes, par plaques."""
        Q, F, U = [], [], []; pr = profil(epais, large, coin); m = len(pr); g = R.uniform(0, 99)
        for i, t in enumerate(T):
            d = dehors(t); w = Vector((math.cos(t) * 1.3, math.sin(t) * 1.3, g)); c = sur(t, plus, decale + noise.noise(w) * tord * K)
            ld = 1 + noise.noise(Vector((math.cos(t) * 2.1, math.sin(t) * 2.1, g + 5))) * .05   # sa largeur n'est jamais tout à fait la même
            for x, y in pr:
                q = c + d * x + axe * y * ld; q = q + bruit(q / K + g, 1.0) * battu * K
                Q.append(q - d * (noise.noise(Vector(q / K / 1.6 + g)) + .5) * max(0., x / epais + .5) * bosses * K)
        for i in range(n):
            for z in range(m):
                F.append((i * m + z, i * m + (z + 1) % m, (i + 1) % n * m + (z + 1) % m, (i + 1) % n * m + z))
                plaque = max(0., noise.noise(Vector((math.cos(T[i]) * 4, math.sin(T[i]) * 4, g + z))) + .15)   # usé par endroits, pas d'un bout à l'autre
                U.append(min(1., ARETE * use * plaque * 2.2 * R.uniform(.7, 1.)) if z % 2 else .05 + .06 * R.random())
        tas.mettre(Q, F, ton, U)
    # Le cuir déborde de la bande de fer de chaque côté : c'est lui qui touche le poil. Choix provisoire.
    HAUT, FER, BORD = 1.45, .92, .34
    cuir = Tas(); bande(cuir, HAUT * K, .26 * K, -.10 * K, .11, .08 * K, .5, tord=.07, bosses=.03, use=.5)
    f = Tas(); bande(f, FER * K, .13 * K, .09 * K, .09, .025 * K, .45, tord=.03, bosses=.07)
    nuque = max(T, key=lambda t: sur(t)[1])
    # La fermeture, sur la nuque : un bout de la bande passe sur l'autre, quatre rivets
    le_long(f, [sur(nuque + k * .03, .20 * K, .015 * K) for k in range(-4, 5)], (FER * 1.02 * K, .11 * K), .025 * K, .02 * K, .006 * K, haut=dehors(nuque))
    for k in (-1.8, 1.8):
        for c in (-1, 1): rivet(f, sur(nuque + k * .03, .27 * K, c * BORD * .8 * K), dehors(nuque + k * .03), .085 * K * R.uniform(.92, 1.1), .7, 9)
    # Deux rangs de rivets, posés à la main : pas réguliers, têtes inégales, quelques-uns perdus
    N = 36
    for i in range(N):
        for c in (-1, 1):
            t = 6.28319 * (i + .5 + R.uniform(-.18, .18)) / N
            if abs(math.remainder(t - nuque, 6.28319)) < .16 or R.random() < .06: continue
            rivet(f, sur(t, .155 * K, c * (BORD + R.uniform(-.025, .025)) * K), dehors(t), .068 * K * R.uniform(.85, 1.15), R.uniform(.5, .75), 9)
    # l'attache de la chaîne, sous la gorge : une platine, deux oreilles, un axe, un anneau épais
    bas = min(T, key=lambda t: sur(t)[1]); d = dehors(bas); tg = np.cross(axe, d); base = sur(bas, .22 * K)
    le_long(f, [sur(bas + k * .05, .25 * K) for k in range(-4, 5)], (1.25 * K, .22 * K), .05 * K, .05 * K, .012 * K, haut=d)
    for c in (-1, 1): le_long(f, [base + axe * c * .37 * K + d * x * K for x in (0, .25, .5, .75, 1.0)], (.66 * K, .20 * K), .05 * K, .04 * K, 0, haut=axe, serre=lambda q: (1.15 - .4 * q, 1.))
    le_long(f, [base + d * .66 * K + axe * x * K for x in (-.64, -.45, 0, .45, .64)], (.34 * K, .34 * K), .09 * K, .03 * K, 0, haut=d, section=rond(.34 * K, .34 * K, 16))
    RA, FA = .92, .44   # l'anneau : son rayon, l'épaisseur de son fer (un peu plus que les maillons, il tire tout)
    A = base + d * (.66 + RA) * K; le_long(f, [A + (d * math.cos(t) + tg * math.sin(t)) * RA * K for t in T[::2]], (FA * K, FA * K), .10 * K, .05 * K, .02 * K, haut=axe, ferme=True, section=rond(FA * K, FA * K, 22),
                                                                                                          usure=lambda i, j: .05 + ARETE * abs(math.cos(6.28319 * i / len(T[::2]))) ** 6 * (.3 + .7 * max(0., -math.cos(6.28319 * (j + .5) / 22)) ** 1.5))   # mangé en bas, où tire le premier maillon, et en haut, sur l'axe
    print('FORGE anneau', (A + d * RA * K).round(4)); objet('collier_fer', f, fer); objet('collier_cuir', cuir, bpy.data.materials.new('cuir'))
    # Trois maillons de fer forgé, en mètres du jeu : 2,7 m de long, 1,7 de large, fil de 0,44 (proportions d'une vraie chaîne).
    # Ovales, pas en stade ; chacun un peu tordu, soudé à la forge sur un côté (bourrelet), mangé aux deux bouts où il frotte.
    LONG, LARGE, FIL = 2.7, 1.7, .44
    for k in range(3):
        m = Tas(); L, B = (LONG - FIL) / 2 * R.uniform(.97, 1.03), (LARGE - FIL) / 2 * R.uniform(.95, 1.04); pts = []; na = 72; g = R.uniform(0, 99)
        for i in range(na):
            t = 6.28319 * i / na; x, z = math.cos(t), math.sin(t)
            q = (L * np.sign(x) * abs(x) ** .82, .06 * math.sin(t * 2 + g) + .05 * noise.noise(Vector((x, z, g))), B * np.sign(z) * abs(z) ** .9 * (1 + .06 * x))   # un bout plus large que l'autre, le plan gauchi
            pts.append(q)
        pts = np.array(pts); ou = R.randrange(10, 26) if R.random() < .5 else R.randrange(46, 62)
        cotes = 24; bouts = lambda i: abs(math.cos(6.28319 * i / na)) ** 8   # 1 aux deux bouts, là où passe le maillon voisin
        frotte = lambda i, j: .05 + ARETE * R.uniform(.8, 1.) * bouts(i) * max(0., -math.cos(6.28319 * (j + .5) / cotes)) ** 1.2 + .10 * noise.noise(Vector((i * .4, j * .7, g))) ** 2
        sec = [(FIL / 2 * math.cos(6.28319 * c / cotes) * (1 + .025 * noise.noise(Vector((c * .5, g, 1.)))), FIL / 2 * .94 * math.sin(6.28319 * c / cotes) * (1 + .025 * noise.noise(Vector((c * .5, g, 2.))))) for c in range(cotes)]
        le_long(m, pts, (FIL, FIL), .1, .022, .02, haut=(0, 1, 0), ferme=True, ton=.5, section=sec, usure=frotte,
                serre=lambda q: (1 + .16 * math.exp(-((q * na - ou) / 2.6) ** 2) - .16 * bouts(q * na),) * 2); objet(f'maillon_{k + 1}', m, fer)
bpy.ops.export_scene.gltf(filepath=sortie, export_format='GLB', export_yup=True, export_texcoords=False, export_vertex_color='ACTIVE', export_all_vertex_colors=False)
