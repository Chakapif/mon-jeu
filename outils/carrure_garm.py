#!/usr/bin/env python3
"""carrure_garm.py garm.glb garm.glb : à passer une fois, après gestes_garm.py. Donne à Garm un poitrail et un
cou plus larges, le poil hérissé, et deux yeux qui luisent. Les os ne bougent pas, donc tous ses gestes restent bons.
"""
import json, struct, sys
import numpy as np

octets = open(sys.argv[1], 'rb').read()
n = struct.unpack('<I', octets[12:16])[0]
g = json.loads(octets[20:20 + n])
donnees = bytearray(octets[28 + n:28 + n + g['buffers'][0]['byteLength']])
corps = next(x for x in g['nodes'] if 'mesh' in x)
peau, morceaux = g['skins'][corps['skin']], g['meshes'][corps['mesh']]['primitives']
assert len(morceaux) == 2, 'déjà fait : partir du loup que rend gestes_garm.py'
NOMS = [g['nodes'][i].get('name') for i in peau['joints']]
LARGE = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
TYPES = {5121: 'u1', 5123: '<u2', 5125: '<u4', 5126: '<f4'}


def lire(i):
    a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]
    return np.frombuffer(bytes(donnees), TYPES[a['componentType']], a['count'] * LARGE[a['type']],
        v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(a['count'], -1)


def remplacer(i, vue):
    a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]
    debut = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    brut = np.ascontiguousarray(vue.astype('<f4')).tobytes()
    donnees[debut:debut + len(brut)] = brut
    if 'min' in a:
        a['min'], a['max'] = vue.min(0).tolist(), vue.max(0).tolist()


def ajouter(vue, type_, genre, cible):
    while len(donnees) % 4:
        donnees.append(0)
    vue = np.ascontiguousarray(vue)
    g['bufferViews'].append({'buffer': 0, 'byteOffset': len(donnees), 'byteLength': vue.nbytes, 'target': cible})
    donnees.extend(vue.tobytes())
    g['accessors'].append({'bufferView': len(g['bufferViews']) - 1, 'componentType': type_, 'count': len(vue), 'type': genre})
    return len(g['accessors']) - 1


lies = lire(peau['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
os_a = lambda nom: np.linalg.inv(lies[NOMS.index(nom)])[:3, 3]
for nom in ('pelvis', 'spine_03', 'spine_05', 'chest', 'neck_01', 'neck_02', 'neck_03', 'head', 'eye_L', 'eye_R', 'upperarm_L', 'forearm_L'):
    print('%-11s' % nom, os_a(nom).round(3))

# --- La carrure : tout s'écarte de son axe, selon la place le long du corps -----------------
AXE = [os_a(nom) for nom in ('pelvis', 'spine_03', 'spine_05', 'neck_01', 'neck_02', 'neck_03', 'head')]
LE_LONG = np.array([p[2] for p in AXE])
ORDRE = np.argsort(LE_LONG)
LARGEUR = np.array([1.08, 1.18, 1.42, 1.48, 1.42, 1.28, 1.06])   # sur les côtés
HAUTEUR = np.array([1.0, 1.04, 1.12, 1.18, 1.2, 1.14, 1.03])     # et de haut en bas


def doux(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def carrure(p):
    z = p[:, 2]
    axe = np.stack([np.interp(z, LE_LONG[ORDRE], np.array(AXE)[ORDRE, k]) for k in range(2)], 1)
    large = np.interp(z, LE_LONG[ORDRE], LARGEUR[ORDRE])
    haut = np.interp(z, LE_LONG[ORDRE], HAUTEUR[ORDRE])
    # Les pattes : elles s'écartent avec l'épaule, puis reviennent à leur place au sol.
    corps_ici = doux((p[:, 1] - .12) / .38)
    dehors = p.copy()
    dehors[:, 0] = axe[:, 0] + (p[:, 0] - axe[:, 0]) * (1 + (large - 1) * corps_ici)
    dehors[:, 1] = axe[:, 1] + (p[:, 1] - axe[:, 1]) * (1 + (haut - 1) * doux((p[:, 1] - .3) / .2))
    return dehors


def normales(p, n_):
    pas = 1e-3
    j = np.stack([(carrure(p + pas * e) - carrure(p - pas * e)) / (2 * pas) for e in np.eye(3)], 2)
    dehors = np.einsum('nji,nj->ni', np.linalg.inv(j), n_)
    return dehors / np.linalg.norm(dehors, axis=1, keepdims=True)


for m in morceaux:
    a = m['attributes']
    p, n_ = lire(a['POSITION']).astype(float), lire(a['NORMAL']).astype(float)
    remplacer(a['POSITION'], carrure(p)); remplacer(a['NORMAL'], normales(p, n_))
poitrail = lambda p: np.ptp(p[(np.abs(p[:, 2] - os_a('spine_05')[2]) < .03) & (p[:, 1] > .45), 0])

# --- Le poil hérissé : des mèches, surtout sur l'échine, le cou et les épaules ----------------
a = morceaux[0]['attributes']
P, N, J, W = (lire(a[k]) for k in ('POSITION', 'NORMAL', 'JOINTS_0', 'WEIGHTS_0'))
P, N = P.astype(float), N.astype(float)
print('poitrail : %.2f m de large' % poitrail(P))
collier = lire(morceaux[1]['attributes']['POSITION']).astype(float)
hasard = np.random.default_rng(7)
z0, z1, z2 = os_a('pelvis')[2], os_a('spine_05')[2], os_a('head')[2]
le_long = np.interp(P[:, 2], [z0 - .12, z0 + .05, z1, os_a('neck_02')[2], z2 - .02, z2 + .03], [.25, .55, 1, 1, .55, 0])
dos = doux((N[:, 1] - .25) / .6)
cotes = .35 * doux((P[:, 1] - .5) / .12) * doux((P[:, 2] - z1 + .12) / .15)
envie = le_long * np.maximum(dos, cotes) * (P[:, 1] > .42)
envie[np.min(np.linalg.norm(P[:, None] - collier[None, ::12], axis=2), 1) < .035] = 0  # le fer reste dégagé
choisis = hasard.choice(len(P), 420, replace=False, p=envie / envie.sum())
Q, M, K, V, F = [], [], [], [], []
for i in choisis:
    for _ in range(3):
        sens = N[i] * hasard.uniform(.45, .95) + np.array([0, .12, -1.0]) * hasard.uniform(.45, .8) + hasard.normal(0, .16, 3)
        sens /= np.linalg.norm(sens)
        long = (.035 + .06 * dos[i] * le_long[i]) * hasard.uniform(.65, 1.25)
        gros = hasard.uniform(.007, .012)
        u = np.cross(sens, N[i] + 1e-3); u /= np.linalg.norm(u); v = np.cross(sens, u)
        pied = P[i] - N[i] * .008 + u * hasard.normal(0, .008)
        debut = len(Q)
        for etage, epais in ((0, 1.0), (.5, .75)):
            for k in range(3):
                cote = u * np.cos(k * 2 * np.pi / 3) * 1.3 + v * np.sin(k * 2 * np.pi / 3) * .7
                Q.append(pied + sens * long * etage + cote * gros * epais); M.append(N[i] * .6 + cote * .6)
        Q.append(pied + sens * long + np.array([0, -.2, -.25]) * long * .5); M.append(N[i] + sens * .4)
        K += [J[i]] * 7; V += [W[i]] * 7
        for k in range(3):
            l = (k + 1) % 3
            F += [(debut + k, debut + l, debut + 3 + l), (debut + k, debut + 3 + l, debut + 3 + k), (debut + 3 + k, debut + 3 + l, debut + 6)]


def poser(Q, M, K, V, F, matiere):
    Q, M, F = np.array(Q), np.array(M), np.array(F)
    M /= np.linalg.norm(M, axis=1, keepdims=True)
    dedans = (np.cross(Q[F[:, 1]] - Q[F[:, 0]], Q[F[:, 2]] - Q[F[:, 0]]) * M[F].mean(1)).sum(1) < 0
    if matiere['name'] == 'yeux':
        F[dedans] = F[dedans][:, [0, 2, 1]]
    ou = ajouter(Q.astype('<f4'), 5126, 'VEC3', 34962)
    g['accessors'][ou]['min'], g['accessors'][ou]['max'] = Q.min(0).tolist(), Q.max(0).tolist()
    g['materials'].append(matiere)
    morceaux.append({'attributes': {'POSITION': ou, 'NORMAL': ajouter(M.astype('<f4'), 5126, 'VEC3', 34962),
        'JOINTS_0': ajouter(np.array(K, 'u1'), 5121, 'VEC4', 34962), 'WEIGHTS_0': ajouter(np.array(V, '<f4'), 5126, 'VEC4', 34962)},
        'indices': ajouter(F.ravel().astype('<u4'), 5125, 'SCALAR', 34963), 'material': len(g['materials']) - 1})
    print(matiere['name'], ':', len(F), 'triangles')


poser(Q, M, K, V, F, {'name': 'poil', 'doubleSided': True, 'pbrMetallicRoughness': {'baseColorFactor': [.012, .011, .012, 1], 'metallicFactor': 0, 'roughnessFactor': 1}})

# --- Les yeux : une braise pâle dans chaque orbite ---------------------------------------------
Q, M, K, V, F = [], [], [], [], []
milieu = (os_a('eye_L') + os_a('eye_R')) / 2
for nom in ('eye_L', 'eye_R'):
    centre = os_a(nom)
    cote = np.sign(centre[0] - milieu[0])
    regard = np.array([cote * .75, .12, .65]); regard /= np.linalg.norm(regard)
    pres = P[np.linalg.norm(P - centre, axis=1) < .02]
    if len(pres):
        centre = centre + regard * max(np.quantile((pres - centre) @ regard, .8) - .004, 0)
    print(nom, centre.round(3), len(pres), 'points autour')
    debut, tours, etages = len(Q), 12, 7
    for e in range(etages + 1):
        for t in range(tours):
            h, r = np.cos(np.pi * e / etages), np.sin(np.pi * e / etages)
            d = np.array([r * np.cos(t * 2 * np.pi / tours), h, r * np.sin(t * 2 * np.pi / tours)])
            Q.append(centre + d * np.array([.0085, .0065, .0095])); M.append(d + 1e-6)
            K.append([NOMS.index(nom), 0, 0, 0]); V.append([1, 0, 0, 0])
    for e in range(etages):
        for t in range(tours):
            i, j = debut + e * tours + t, debut + e * tours + (t + 1) % tours
            F += [(i, j, j + tours), (i, j + tours, i + tours)]
poser(Q, M, K, V, F, {'name': 'yeux', 'pbrMetallicRoughness': {'baseColorFactor': [.9, .55, .2, 1], 'metallicFactor': 0, 'roughnessFactor': .4}, 'emissiveFactor': [1, .55, .18]})

while len(donnees) % 4:
    donnees.append(0)
g['buffers'][0]['byteLength'] = len(donnees)
texte = json.dumps(g, separators=(',', ':')).encode()
texte += b' ' * (-len(texte) % 4)
with open(sys.argv[2], 'wb') as f:
    f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(texte) + len(donnees)) + struct.pack('<II', len(texte), 0x4E4F534A) + texte
        + struct.pack('<II', len(donnees), 0x004E4942) + bytes(donnees))
print('écrit', sys.argv[2], round((len(texte) + len(donnees)) / 1e6, 1), 'Mo')
