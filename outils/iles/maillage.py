"""maillage.py — Outils communs aux modèles des îles volantes : lire et écrire un .glb, tirer une
surface d'un champ de points, simplifier, fabriquer blocs, planches, cordes et racines.
Un maillage est un dictionnaire : P points, F triangles, N normales, C couleurs (4 nombres libres),
UV et UV2. Que numpy et scipy ; la simplification passe par gltfpack."""
import json, os, struct, subprocess, tempfile
import numpy as np
from scipy.spatial import ConvexHull

GLTFPACK = os.environ.get('GLTFPACK', os.path.expanduser('~/.local/share/mon-jeu-tools/gltfpack'))
TYPES = {5121: 'u1', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
NOMBRES = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def souder(m):
    """Un seul point pour les coins identiques en tout."""
    champs = [k for k in m if k != 'F']
    cle = np.concatenate([np.round(np.asarray(m[k], float) * 1000) for k in champs], 1).astype(np.int64)
    _, premier, rang = np.unique(cle, axis=0, return_index=True, return_inverse=True)
    r = {k: np.asarray(m[k])[premier] for k in champs}
    r['F'] = rang.reshape(-1)[np.asarray(m['F'])]
    return r


def ecrire(chemin, surfaces):
    """surfaces : [(nom de matière, maillage)] dans un seul modèle."""
    tas, vues, acces, prims = bytearray(), [], [], []

    def ranger(a, cible):
        tas.extend(b'\0' * (-len(tas) % 4))
        vues.append(dict(buffer=0, byteOffset=len(tas), byteLength=a.nbytes, target=cible))
        tas.extend(a.tobytes())
        return len(vues) - 1
    for i, (nom, m) in enumerate(surfaces):
        m, attributs = souder(m), {}
        for cle, champ, genre in (('POSITION', 'P', 'VEC3'), ('NORMAL', 'N', 'VEC3'), ('TEXCOORD_0', 'UV', 'VEC2'),
                                  ('TEXCOORD_1', 'UV2', 'VEC2'), ('COLOR_0', 'C', 'VEC4')):
            if champ not in m:
                continue
            a = np.ascontiguousarray(m[champ], np.float32)
            normal, type_ = {}, 5126
            if champ == 'C':  # huit bits suffisent
                a, normal, type_ = np.round(np.clip(a, 0, 1) * 255).astype(np.uint8), dict(normalized=True), 5121
            d = dict(bufferView=ranger(a, 34962), componentType=type_, count=len(a), type=genre, **normal)
            if cle == 'POSITION':
                d.update(min=a.min(0).tolist(), max=a.max(0).tolist())
            acces.append(d)
            attributs[cle] = len(acces) - 1
        f = np.asarray(m['F'], np.uint32).ravel()
        f, type_ = (f.astype(np.uint16), 5123) if len(m['P']) < 65535 else (f, 5125)
        acces.append(dict(bufferView=ranger(f, 34963), componentType=type_, count=len(f), type='SCALAR'))
        prims.append(dict(attributes=attributs, indices=len(acces) - 1, material=i))
    nom = os.path.splitext(os.path.basename(chemin))[0]
    j = json.dumps(dict(asset=dict(version='2.0', generator='outils/iles'), scene=0, scenes=[dict(nodes=[0])],
                        nodes=[dict(mesh=0, name=nom)], meshes=[dict(name=nom, primitives=prims)],
                        materials=[dict(name=n) for n, _ in surfaces], accessors=acces, bufferViews=vues,
                        buffers=[dict(byteLength=len(tas))])).encode()
    j += b' ' * (-len(j) % 4)
    tas.extend(b'\0' * (-len(tas) % 4))
    with open(chemin, 'wb') as s:
        s.write(struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(tas)) + struct.pack('<II', len(j), 0x4E4F534A) + j
                + struct.pack('<II', len(tas), 0x004E4942) + tas)


def lire(chemin):
    b = open(chemin, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    g, tas = json.loads(b[20:20 + n]), b[28 + n:]

    def acces(i):
        a = g['accessors'][i]
        v, k, t = g['bufferViews'][a['bufferView']], NOMBRES[a['type']], np.dtype(TYPES[a['componentType']])
        debut, pas = v.get('byteOffset', 0) + a.get('byteOffset', 0), v.get('byteStride', 0) or t.itemsize * k
        brut = np.frombuffer(tas, np.uint8, (a['count'] - 1) * pas + t.itemsize * k, debut)
        return np.stack([np.frombuffer(brut[i * pas:i * pas + t.itemsize * k].tobytes(), t) for i in range(a['count'])]) \
            if pas != t.itemsize * k else np.frombuffer(brut.tobytes(), t).reshape(-1, k)
    surfaces = []
    for p in g['meshes'][0]['primitives']:
        m = dict(F=acces(p['indices']).reshape(-1, 3).astype(int))
        for cle, champ in (('POSITION', 'P'), ('NORMAL', 'N'), ('TEXCOORD_0', 'UV'), ('TEXCOORD_1', 'UV2'), ('COLOR_0', 'C')):
            if cle in p['attributes']:
                m[champ] = acces(p['attributes'][cle]).astype(float) / (255.0 if champ == 'C' else 1.0)
        surfaces.append((g['materials'][p['material']]['name'], m))
    # gltfpack déplace parfois l'origine dans le nœud : on la rend.
    ou = np.array(g['nodes'][0].get('translation', (0, 0, 0)), float)
    for _, m in surfaces:
        m['P'] = m['P'] + ou
    return surfaces


def simplifier(m, triangles, erreur=0.02):
    part = min(1.0, triangles / len(m['F']))
    with tempfile.TemporaryDirectory() as d:
        ecrire(d + '/a.glb', [('m', dict(P=m['P'], F=m['F']))])
        subprocess.run([GLTFPACK, '-i', d + '/a.glb', '-o', d + '/b.glb', '-noq', '-si', '%.5f' % part, '-se', str(erreur)],
                       check=True, stdout=subprocess.DEVNULL)
        r = lire(d + '/b.glb')[0][1]
        r = dict(P=r['P'], F=r['F'])
    # gltfpack déplace parfois l'origine dans le nœud : on la rend.
    decalage = m['P'].min(0) - r['P'].min(0)
    if np.abs(decalage).max() > 0.5:
        r['P'] = r['P'] + decalage
    return r


def surface(f, origine, pas):
    """La surface où le champ f (négatif dedans) vaut zéro : « surface nets », un point par case traversée."""
    dedans = f < 0
    coins = [np.array(c) for c in np.ndindex(2, 2, 2)]
    n = np.array(f.shape) - 1
    val = [f[c[0]:c[0] + n[0], c[1]:c[1] + n[1], c[2]:c[2] + n[2]] for c in coins]
    somme, compte = np.zeros((*n, 3)), np.zeros(n)
    for a in range(8):
        for b in range(a + 1, 8):
            d = coins[b] - coins[a]
            if np.abs(d).sum() != 1:
                continue
            coupe = (val[a] < 0) != (val[b] < 0)
            t = np.where(coupe, val[a] / np.where(coupe, val[a] - val[b], 1), 0)
            somme += np.where(coupe[..., None], coins[a] + t[..., None] * d, 0)
            compte += coupe
    pleine = compte > 0
    rang = np.full(n, -1)
    rang[pleine] = np.arange(pleine.sum())
    cases = np.argwhere(pleine)
    P = (cases + somme[pleine] / compte[pleine][:, None]) * pas + origine
    F = []
    for axe in range(3):
        u, v = [k for k in range(3) if k != axe]
        a = [slice(1, -1)] * 3
        a[axe] = slice(0, -1)
        b = [slice(1, -1)] * 3
        b[axe] = slice(1, None)
        entre, sort = dedans[tuple(a)], dedans[tuple(b)]
        for sens, choix in ((1, entre & ~sort), (-1, ~entre & sort)):
            q = np.argwhere(choix)
            q[:, u] += 1
            q[:, v] += 1
            eu, ev = np.eye(3, dtype=int)[u], np.eye(3, dtype=int)[v]
            c = [rang[tuple((q - x * eu - y * ev).T)] for x, y in ((0, 0), (1, 0), (1, 1), (0, 1))]
            if (sens == 1) == (axe != 1):
                c = c[::-1]
            c = c[::-1]
            F.append(np.stack([c[0], c[1], c[2]], 1))
            F.append(np.stack([c[0], c[2], c[3]], 1))
    return dict(P=P, F=np.concatenate(F))


def normales(m):
    P, F = m['P'], m['F']
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    N = np.zeros_like(P)
    for k in range(3):
        np.add.at(N, F[:, k], n)
    m['N'] = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    return m


def facettes(m):
    """Des arêtes vives : chaque triangle a ses trois points."""
    F = m['F']
    r = {k: v[F.ravel()] for k, v in m.items() if k not in ('F', 'N')}
    r['F'] = np.arange(len(F) * 3).reshape(-1, 3)
    n = np.cross(r['P'][1::3] - r['P'][0::3], r['P'][2::3] - r['P'][0::3])
    r['N'] = np.repeat(n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9), 3, 0)
    return r


def aretes(m, angle=38.0):
    """Lisse les pentes douces, garde vives les arêtes de plus de « angle » degrés."""
    P, F = m['P'], m['F']
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    aire = np.linalg.norm(n, axis=1, keepdims=True)
    unite = n / np.maximum(aire, 1e-12)
    coins = F.ravel()
    tri = np.repeat(np.arange(len(F)), 3)
    ordre = np.argsort(coins, kind='stable')
    debut = np.searchsorted(coins[ordre], np.arange(len(P) + 1))
    N = np.empty((len(coins), 3))
    seuil = np.cos(np.radians(angle))
    for v in range(len(P)):
        c = ordre[debut[v]:debut[v + 1]]
        t = tri[c]
        proche = unite[t] @ unite[t].T > seuil
        N[c] = proche @ (unite[t] * aire[t])
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    # les coins pareils redeviennent un seul point
    cle = np.concatenate([coins[:, None], np.round(N * 50).astype(int)], 1)
    _, premier, rang = np.unique(cle, axis=0, return_index=True, return_inverse=True)
    r = {k: v[coins[premier]] for k, v in m.items() if k not in ('F', 'N')}
    r.update(N=N[premier], F=rang.reshape(-1, 3))
    return r


def reunir(liste):
    liste = [m for m in liste if len(m['P'])]
    champs = [k for k in liste[0] if k != 'F']
    r = {k: np.concatenate([m[k] for m in liste]) for k in champs}
    base = np.cumsum([0] + [len(m['P']) for m in liste[:-1]])
    r['F'] = np.concatenate([m['F'] + b for m, b in zip(liste, base)])
    return r


def tourner(axe, angle):
    x, y, z = np.asarray(axe, float) / np.linalg.norm(axe)
    c, s = np.cos(angle), np.sin(angle)
    K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + s * K + (1 - c) * K @ K


def placer(m, base=np.eye(3), ou=(0, 0, 0)):
    r = dict(m)
    r['P'] = m['P'] @ np.asarray(base).T + np.asarray(ou, float)
    if 'N' in m:
        r['N'] = m['N'] @ np.linalg.inv(base)
        r['N'] = r['N'] / np.maximum(np.linalg.norm(r['N'], axis=1, keepdims=True), 1e-9)
    return r


def habiller(m, ombre=1.0, vert=0.0, terre=0.0, roche=1.0, uv=(0, 0), uv2=(0, 0)):
    n = len(m['P'])
    m['C'] = np.stack([np.broadcast_to(np.asarray(v, float), (n,)) for v in (ombre, vert, terre, roche)], 1).copy()
    if 'UV' not in m:
        m['UV'] = np.tile(np.asarray(uv, float), (n, 1))
    m['UV2'] = np.tile(np.asarray(uv2, float), (n, 1))
    return m


# --- Pierres et bois ----------------------------------------------------------------------------

def bloc(taille, hasard, usure=0.12, jeu=0.05, sans=()):
    """Une pierre taillée et usée : ses angles sont abattus, ses coins un peu déplacés.
    sans : faces jamais vues, à ne pas dessiner, comme (1, -1) pour le dessous."""
    t = np.asarray(taille, float) / 2
    a = np.minimum(usure * (0.6 + hasard.random(3)), t * 0.45)
    P, rangs = [], {}
    for s in np.ndindex(2, 2, 2):
        signe = np.array(s) * 2 - 1
        coin = signe * t + hasard.uniform(-jeu, jeu, 3) * np.minimum(1.0, t * 2)
        for axe in range(3):  # un point par face qui touche ce coin
            p = coin - signe * a * (0.6 + 0.8 * hasard.random(3))
            p[axe] = coin[axe]
            rangs[(*signe, axe)] = len(P)
            P.append(p)
    P, F = np.array(P), []

    def face(r, dehors):
        c = P[r]
        if np.dot(np.cross(c[1] - c[0], c[2] - c[0]), dehors) < 0:
            r = r[::-1]
        F.extend([[r[0], r[k], r[k + 1]] for k in range(1, len(r) - 1)])
    for axe in range(3):
        u, v = [k for k in range(3) if k != axe]
        for s in (-1, 1):
            d = np.zeros(3)
            d[axe] = s
            if (axe, s) not in sans:
                r = []
                for cu, cv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    q = [0, 0, 0]
                    q[axe], q[u], q[v] = s, cu, cv
                    r.append(rangs[(*q, axe)])
                face(r, d)
        for cu, cv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):  # l'arête abattue le long de « axe »
            r = []
            for e, s in ((u, -1), (u, 1), (v, 1), (v, -1)):
                q = [0, 0, 0]
                q[axe], q[u], q[v] = s, cu, cv
                r.append(rangs[(*q, e)])
            d = np.zeros(3)
            d[u], d[v] = cu, cv
            face(r, d)
    for s in np.ndindex(2, 2, 2):
        signe = tuple(np.array(s) * 2 - 1)
        face([rangs[(*signe, axe)] for axe in range(3)], np.array(signe, float))
    # Des normales partagées : la grande face l'emporte, l'arête abattue s'arrondit.
    return normales(dict(P=P, F=np.array(F)))


def caillou(taille, hasard, points=13):
    """Un éclat de roche : l'enveloppe de quelques points."""
    p = hasard.normal(size=(points, 3))
    p = p / np.linalg.norm(p, axis=1, keepdims=True) * hasard.uniform(0.75, 1.0, (points, 1)) * np.asarray(taille) / 2
    e = ConvexHull(p)
    F = e.simplices.copy()
    n = np.cross(p[F[:, 1]] - p[F[:, 0]], p[F[:, 2]] - p[F[:, 0]])
    envers = (n * e.equations[:, :3]).sum(1) < 0
    F[envers] = F[envers][:, ::-1]
    return facettes(dict(P=p, F=F))


def tube(trace, rayons, cotes=5, metres=1.0, bande=(0.0, 1.0), bouts=True):
    """Corde, racine ou barre le long d'un tracé. UV.x court le long (un tour d'image tous les « metres »),
    UV.y fait le tour dans la bande de l'image."""
    trace = np.asarray(trace, float)
    rayons = np.broadcast_to(np.asarray(rayons, float), (len(trace),))
    sens = np.gradient(trace, axis=0)
    sens /= np.maximum(np.linalg.norm(sens, axis=1, keepdims=True), 1e-9)
    appui = np.array([0, 1.0, 0]) if abs(sens[0][1]) < 0.9 else np.array([1.0, 0, 0])
    P, N, UV = [], [], []
    long = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(trace, axis=0), axis=1))]) / metres
    for i, c in enumerate(trace):
        x = np.cross(sens[i], appui)
        x /= max(np.linalg.norm(x), 1e-9)
        y = np.cross(x, sens[i])
        appui = y
        for k in range(cotes + 1):
            a = 2 * np.pi * k / cotes
            d = np.cos(a) * x + np.sin(a) * y
            P.append(c + d * rayons[i])
            N.append(d)
            UV.append((long[i], bande[0] + (bande[1] - bande[0]) * k / cotes))
    F = []
    t = cotes + 1
    for i in range(len(trace) - 1):
        for k in range(cotes):
            a, b = i * t + k, (i + 1) * t + k
            F += [[a, a + 1, b + 1], [a, b + 1, b]]
    if bouts:
        for i, s in ((0, 1), (len(trace) - 1, -1)):
            for k in range(1, cotes - 1):
                f = [i * t, i * t + k + 1, i * t + k]
                F.append(f if s == 1 else f[::-1])
    F = np.array(F)
    P, N = np.array(P), np.array(N)
    # le bon sens pour chaque triangle : celui des normales
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    corps = len(F) - (2 * (cotes - 2) if bouts else 0)
    envers = (n[:corps] * N[F[:corps, 0]]).sum(1) < 0
    F[:corps][envers] = F[:corps][envers][:, ::-1]
    return dict(P=P, F=F, N=N, UV=np.array(UV))


def de_loin(chemin, sortie, part=0.2):
    """La même silhouette avec peu de triangles : la pierre est refondue, le reste est gardé."""
    surfaces = lire(chemin)
    with tempfile.TemporaryDirectory() as d:
        ecrire(d + '/a.glb', [('roche', dict(surfaces)['roche'])])
        subprocess.run([GLTFPACK, '-i', d + '/a.glb', '-o', d + '/b.glb', '-noq', '-kv', '-km', '-sa', '-si', str(part)],
                       check=True, stdout=subprocess.DEVNULL)
        roche = lire(d + '/b.glb')[0][1]
    # Les pierres refondues mêlent dessus et joints : ni creux noirs, ni reflets au hasard.
    roche['C'][:, 0] = np.maximum(roche['C'][:, 0], 0.62 if 'ile_' in chemin else 0.85)
    roche = facettes(roche)
    ecart = np.abs(roche['P'].mean(0) - dict(surfaces)['roche']['P'].mean(0)).max()
    assert ecart < 2.0, 'modèle lointain décalé de %.1f m' % ecart
    ecrire(sortie, [(nom, roche if nom == 'roche' else m) for nom, m in surfaces])
    print('%s : %d triangles au lieu de %d' % (os.path.basename(sortie), len(roche['F']) + sum(len(m['F']) for n, m in surfaces if n != 'roche'),
                                               sum(len(m['F']) for _, m in surfaces)))
