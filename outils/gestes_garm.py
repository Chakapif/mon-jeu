#!/usr/bin/env python3
"""gestes_garm.py loup.glb garm.glb : ajoute au loup son collier de fer et les gestes de Garm qui lui manquent.

Le loup a déjà : idle, walk, trot, gallop, sniff, sit, lie, howl, snarl, bite. Chaque nouveau geste
est un mélange de ces poses-là, os par os, gardé au sol : rien n'est inventé, donc rien ne se tord.
"""
import json, struct, sys
import numpy as np
from scipy.spatial.transform import Rotation as R, Slerp

octets = open(sys.argv[1], 'rb').read()
n = struct.unpack('<I', octets[12:16])[0]
g = json.loads(octets[20:20 + n])
donnees = bytearray(octets[28 + n:28 + n + g['buffers'][0]['byteLength']])
noeuds = g['nodes']
pere = [-1] * len(noeuds)
for i, x in enumerate(noeuds):
    for c in x.get('children', []):
        pere[c] = i
RANG = {x.get('name'): i for i, x in enumerate(noeuds)}
IMAGES = 30


def lire(i):
    a = g['accessors'][i]
    v = g['bufferViews'][a['bufferView']]
    large = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4}[a['type']]
    assert a['componentType'] == 5126 and 'byteStride' not in v
    debut = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    return np.frombuffer(bytes(donnees), '<f4', a['count'] * large, debut).reshape(a['count'], large).astype(float)


GESTES = {}
for a in g['animations']:
    pistes = {}
    for c in a['channels']:
        s = a['samplers'][c['sampler']]
        pistes[c['target']['node'], c['target']['path']] = (lire(s['input']).ravel(), lire(s['output']))
    GESTES[a['name']] = pistes
PISTES = sorted({k for p in GESTES.values() for k in p if k[1] != 'scale'})
REPOS = {'translation': [0, 0, 0], 'rotation': [0, 0, 0, 1]}


def pose(nom, part):
    """La pose du geste à cette part de sa durée (0 à 1)."""
    pistes, dehors = GESTES[nom], {}
    fin = max(t[-1] for t, _ in pistes.values())
    for cle in PISTES:
        if cle not in pistes:
            dehors[cle] = np.array(noeuds[cle[0]].get(cle[1], REPOS[cle[1]]), float)
            continue
        t, v = pistes[cle]
        ici = np.clip(part * fin, t[0], t[-1])
        if len(t) == 1:
            dehors[cle] = v[0]
        elif cle[1] == 'rotation':
            dehors[cle] = Slerp(t, R.from_quat(v))(ici).as_quat()
        else:
            dehors[cle] = np.array([np.interp(ici, t, v[:, k]) for k in range(3)])
    return dehors


def melange(a, b, part):
    dehors = {}
    for cle in PISTES:
        if cle[1] == 'rotation':
            dehors[cle] = Slerp([0, 1], R.from_quat([a[cle], b[cle]]))(part).as_quat()
        else:
            dehors[cle] = a[cle] + (b[cle] - a[cle]) * part
    return dehors


def tourner(p, degres):
    """Tourne des os sur eux-mêmes, dans le repère du monde : {os: (x, y, z)}. x : baisser la tête."""
    p = dict(p)
    for nom, angles in degres.items():
        i = RANG[nom]
        haut = monde(p)[pere[i]][:3, :3]
        haut = R.from_matrix(haut / np.linalg.norm(haut, axis=0))
        cle = (i, 'rotation')
        p[cle] = (haut.inv() * R.from_euler('xyz', angles, degrees=True) * haut * R.from_quat(p[cle])).as_quat()
    return p


def monde(p):
    places = {}
    def une(i):
        if i in places:
            return places[i]
        x = noeuds[i]
        if 'matrix' in x:
            m = np.array(x['matrix'], float).reshape(4, 4).T
        else:
            m = np.eye(4)
            q = p.get((i, 'rotation'), np.array(x.get('rotation', [0, 0, 0, 1]), float))
            m[:3, :3] = R.from_quat(q).as_matrix() * np.array(x.get('scale', [1, 1, 1]), float)
            m[:3, 3] = p.get((i, 'translation'), np.array(x.get('translation', [0, 0, 0]), float))
        places[i] = m if pere[i] < 0 else une(pere[i]) @ m
        return places[i]
    for i in range(len(noeuds)):
        une(i)
    return places


PIEDS = [RANG[x] for x in ('fingers_L', 'fingers_R', 'toes_L', 'toes_R')]
SOL = np.median([monde(pose('idle', k / 5))[i][1, 3] for k in range(5) for i in PIEDS])


def au_sol(p):
    """Le bassin monte ou descend : la patte la plus basse touche le sol."""
    p, m, bassin = dict(p), monde(p), RANG['pelvis']
    ecart = SOL - min(m[i][1, 3] for i in PIEDS)
    p[bassin, 'translation'] = p[bassin, 'translation'] + np.linalg.inv(m[pere[bassin]])[:3, :3] @ np.array([0, ecart, 0])
    return p


def doux(x):
    return x * x * (3 - 2 * x)


def ecrire(vue, genre, bornes=False):
    while len(donnees) % 4:
        donnees.append(0)
    vue = np.ascontiguousarray(vue.astype('<f4'))
    g['bufferViews'].append({'buffer': 0, 'byteOffset': len(donnees), 'byteLength': vue.nbytes})
    donnees.extend(vue.tobytes())
    a = {'bufferView': len(g['bufferViews']) - 1, 'componentType': 5126, 'count': len(vue), 'type': genre}
    if bornes:
        a['min'], a['max'] = [float(vue.min())], [float(vue.max())]
    g['accessors'].append(a)
    return len(g['accessors']) - 1


def ajouter(nom, etapes):
    """etapes : [(seconde, pose)] ; entre deux, un mouvement doux."""
    temps = np.linspace(0, etapes[-1][0], max(2, round(etapes[-1][0] * IMAGES) + 1))
    suite = []
    for t in temps:
        k = max(i for i, (s, _) in enumerate(etapes) if s <= t + 1e-6)
        if k == len(etapes) - 1:
            suite.append(au_sol(etapes[k][1]))
            continue
        (s0, a), (s1, b) = etapes[k], etapes[k + 1]
        suite.append(au_sol(melange(a, b, doux((t - s0) / (s1 - s0)))))
    entree, pistes, canaux = ecrire(temps, 'SCALAR', True), [], []
    for cle in PISTES:
        valeurs = np.array([p[cle] for p in suite])
        if cle[1] == 'rotation':
            signe = np.sign((valeurs[1:] * valeurs[:-1]).sum(1)); signe[signe == 0] = 1
            valeurs[1:] *= np.cumprod(signe)[:, None]
        elif np.ptp(valeurs, 0).max() < 1e-6 and np.allclose(valeurs[0], noeuds[cle[0]].get(cle[1], REPOS[cle[1]]), atol=1e-5):
            continue
        canaux.append({'sampler': len(pistes), 'target': {'node': cle[0], 'path': cle[1]}})
        pistes.append({'input': entree, 'output': ecrire(valeurs, 'VEC4' if cle[1] == 'rotation' else 'VEC3'), 'interpolation': 'LINEAR'})
    g['animations'].append({'name': nom, 'channels': canaux, 'samplers': pistes})
    m = [monde(p) for p in suite]
    print('%-10s %.2f s, tête de %.2f à %.2f m, pattes à %.3f m du sol' % (nom, temps[-1], min(x[RANG['head']][1, 3] for x in m),
        max(x[RANG['head']][1, 3] for x in m), max(abs(min(x[i][1, 3] for i in PIEDS) - SOL) for x in m)))


debout, assis, couche = pose('idle', .1), pose('sit', .1), pose('lie', .1)
gronde, hurle, flaire = pose('snarl', .5), pose('howl', .35), pose('sniff', .4)
tapi = tourner(melange(gronde, couche, .42), {'neck_01': (-14, 0, 0), 'head': (8, 0, 0)})
ajouter('ramasse', [(0, gronde), (.3, tapi), (.6, melange(tapi, couche, .12))])
ajouter('bond', [(0, tapi), (.12, pose('gallop', 0)), (.32, pose('gallop', .02)), (.5, pose('gallop', .25))])
arc = tourner(melange(gronde, assis, .4), {'neck_01': (16, 0, 0), 'neck_02': (10, 0, 0)})
ajouter('tire', [(0, arc), (.22, tourner(melange(arc, assis, .18), {'neck_01': (-10, 7, 0)})), (.45, arc),
    (.68, tourner(melange(arc, assis, .14), {'neck_01': (-8, -7, 0)})), (.9, arc)])
cou = melange(debout, hurle, .5)
ajouter('etrangle', [(0, cou), (.18, tourner(cou, {'neck_01': (-8, 16, 0), 'head': (0, 10, 12)})), (.36, melange(cou, assis, .15)),
    (.54, tourner(cou, {'neck_01': (6, -16, 0), 'head': (0, -10, -12)})), (.72, cou)])
las = melange(debout, flaire, .38)
ajouter('essouffle', [(0, las), (.4, melange(las, flaire, .1)), (.8, las)])
ajouter('mort', [(0, debout), (.35, melange(debout, couche, .4)), (.9, tourner(melange(debout, couche, .3), {'neck_01': (22, 0, 0), 'head': (12, 0, 0)}))])

def forger_le_collier():
    """Un cercle de fer à la mesure du cou, avec ses rivets, tenu par le même os."""
    corps = next(x for x in noeuds if 'mesh' in x)
    peau, morceaux = g['skins'][corps['skin']], g['meshes'][corps['mesh']]['primitives']
    def tableau(i, types={5121: 'u1', 5123: '<u2', 5126: '<f4'}):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]
        large = {'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
        return np.frombuffer(bytes(donnees), types[a['componentType']], a['count'] * large, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(a['count'], large)
    lies = tableau(peau['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    place = lambda nom: np.linalg.inv(lies[peau['joints'].index(RANG[nom])])[:3, 3]
    milieu = (place('neck_01') * .35 + place('neck_02') * .65)
    axe = place('neck_03') - place('neck_01'); axe /= np.linalg.norm(axe)
    cote = np.array([1.0, 0, 0]); haut = np.cross(axe, cote); haut /= np.linalg.norm(haut); cote = np.cross(haut, axe)
    points = np.concatenate([tableau(m['attributes']['POSITION']) for m in morceaux]).astype(float) - milieu
    tranche = points[(np.abs(points @ axe) < .03) & (np.linalg.norm(points, axis=1) < .3)]
    x, y = tranche @ cote, tranche @ haut
    cx, cy = (np.quantile(x, .02) + np.quantile(x, .98)) / 2, (np.quantile(y, .02) + np.quantile(y, .98)) / 2
    milieu = milieu + cote * cx + haut * cy
    rx, ry = np.ptp(np.quantile(x, [.02, .98])) / 2 * 1.02, np.ptp(np.quantile(y, [.02, .98])) / 2 * 1.02
    print('collier : %.2f x %.2f m, à %.2f m du sol' % (rx * 2, ry * 2, milieu[1]))
    profil = [(-.03, .0), (-.03, .011), (-.024, .015), (.024, .015), (.03, .011), (.03, .0)]   # le long du cou, et l'épaisseur
    P, N, F = [], [], []
    tours = 48
    for a, b in zip(profil, profil[1:]):
        debut = len(P); d = np.array(b) - a; nl, nr = -d[1], d[0]; nl, nr = np.array([nl, nr]) / np.hypot(nl, nr)
        for k in range(tours + 1):
            ang = k * 2 * np.pi / tours
            dehors = cote * np.cos(ang) + haut * np.sin(ang)
            martele = 1 + .012 * np.sin(ang * 13) * np.cos(ang * 7)
            for l, e in (a, b):
                P.append(milieu + axe * l + (cote * np.cos(ang) * rx + haut * np.sin(ang) * ry) * martele + dehors * e)
                N.append(axe * nl + dehors * nr)
        for k in range(tours):
            i = debut + 2 * k; F += [(i, i + 1, i + 3), (i, i + 3, i + 2)]
    for k in range(9):   # les rivets
        ang = (k + .5) * 2 * np.pi / 9
        dehors = cote * np.cos(ang) + haut * np.sin(ang)
        ici = milieu + cote * np.cos(ang) * rx + haut * np.sin(ang) * ry + dehors * .014
        u, debut = np.cross(dehors, axe), len(P)
        for r, e in ((.011, 0), (.009, .007), (.004, .010)):
            for q in range(8):
                v = u * np.cos(q * np.pi / 4) + axe * np.sin(q * np.pi / 4)
                P.append(ici + v * r + dehors * e); n_ = v * (.8 if e < .01 else .3) + dehors * (.6 if e < .01 else 1); N.append(n_ / np.linalg.norm(n_))
        P.append(ici + dehors * .0105); N.append(dehors)
        for c in range(2):
            for q in range(8):
                i, j = debut + c * 8 + q, debut + c * 8 + (q + 1) % 8; F += [(i, j, j + 8), (i, j + 8, i + 8)]
        F += [(debut + 16 + q, debut + 16 + (q + 1) % 8, debut + 24) for q in range(8)]
    P, N, F = np.array(P), np.array(N), np.array(F)
    dos = (np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]) * N[F[:, 0]]).sum(1) < 0
    F[dos] = F[dos][:, [0, 2, 1]]
    def brut(vue, type_, genre, cible):
        while len(donnees) % 4: donnees.append(0)
        g['bufferViews'].append({'buffer': 0, 'byteOffset': len(donnees), 'byteLength': vue.nbytes, 'target': cible}); donnees.extend(vue.tobytes())
        g['accessors'].append({'bufferView': len(g['bufferViews']) - 1, 'componentType': type_, 'count': len(vue), 'type': genre})
        return len(g['accessors']) - 1
    ou = brut(np.ascontiguousarray(P.astype('<f4')), 5126, 'VEC3', 34962)
    g['accessors'][ou]['min'], g['accessors'][ou]['max'] = P.min(0).tolist(), P.max(0).tolist()
    os_ = np.zeros((len(P), 4), 'u1'); os_[:, 0] = peau['joints'].index(RANG['neck_02'])
    poids = np.zeros((len(P), 4), '<f4'); poids[:, 0] = 1
    g['materials'].append({'name': 'fer', 'pbrMetallicRoughness': {'baseColorFactor': [.085, .075, .07, 1], 'metallicFactor': .75, 'roughnessFactor': .62}})
    morceaux.append({'attributes': {'POSITION': ou, 'NORMAL': brut(np.ascontiguousarray(N.astype('<f4')), 5126, 'VEC3', 34962),
        'JOINTS_0': brut(os_, 5121, 'VEC4', 34962), 'WEIGHTS_0': brut(poids, 5126, 'VEC4', 34962)},
        'indices': brut(F.ravel().astype('<u4'), 5125, 'SCALAR', 34963), 'material': len(g['materials']) - 1})


forger_le_collier()
while len(donnees) % 4:
    donnees.append(0)
g['buffers'][0]['byteLength'] = len(donnees)
g['materials'][0]['name'] = 'Garm'
texte = json.dumps(g, separators=(',', ':')).encode()
texte += b' ' * (-len(texte) % 4)
with open(sys.argv[2], 'wb') as f:
    f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(texte) + len(donnees)) + struct.pack('<II', len(texte), 0x4E4F534A) + texte
        + struct.pack('<II', len(donnees), 0x004E4942) + bytes(donnees))
print('écrit', sys.argv[2], round((len(texte) + len(donnees)) / 1e6, 1), 'Mo')
