"""ilots_releves.py <dossier des sources> : les trois îlots du ciel, dans de la vraie roche.

Entrée : paroi-strates-1.glb et -loin.glb (une falaise relevée de Poly Haven), batis.glb (murs, dallage, nid,
sommets : ilots.py avec Blender, puis gltfpack -si 0.6 -kn -noq).
La falaise est enroulée quatre fois autour de chaque îlot, en se chevauchant, et resserrée vers le bas.
Rend assets/boss_final/monde/ : ilots.glb (Roc, Ruines, Nid : le dessus, au rayon exact ; …Flanc : la roche
qui pend ; Debris ; et les morceaux de batis.glb), strates.webp et strates_relief.webp.
"""
import io, json, os, struct, sys
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
import glb

SOURCES = sys.argv[1]
MONDE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/boss_final/monde/')
SORTES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}


def ouvrir(nom):
    b = open(f'{SOURCES}/{nom}', 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    j, t = json.loads(b[20:20 + n]), b[28 + n:]

    def acces(k):
        a, large = j['accessors'][k], {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[j['accessors'][k]['type']]
        v, sorte = j['bufferViews'][a['bufferView']], np.dtype(SORTES[a['componentType']])
        depart, pas = v.get('byteOffset', 0) + a.get('byteOffset', 0), v.get('byteStride', sorte.itemsize * large)
        brut = np.frombuffer(t, np.uint8, pas * (a['count'] - 1) + sorte.itemsize * large, depart)
        i = np.arange(a['count'])[:, None] * pas + np.arange(sorte.itemsize * large)
        return np.frombuffer(brut[i].tobytes(), sorte).reshape(a['count'], large)

    image = lambda k: Image.open(io.BytesIO(t[j['bufferViews'][j['images'][k]['bufferView']].get('byteOffset', 0):][:j['bufferViews'][j['images'][k]['bufferView']]['byteLength']]))
    return j, acces, image


def normales(p, f):
    # Les points doublés par les coutures de l'image partagent leur normale.
    _, i = np.unique(p.round(4), axis=0, return_inverse=True)
    i = i.reshape(-1)
    n, face = np.zeros((i.max() + 1, 3)), np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    for a in range(3):
        np.add.at(n, i[f[:, a]], face)
    return (n / (np.linalg.norm(n, axis=1)[:, None] + 1e-9))[i]


def creux(p, n):
    _, i = cKDTree(p).query(p, min(48, len(p) // 3))
    saillie = ((p[:, None] - p[i]) * n[:, None]).sum(-1).mean(1)
    return np.clip(0.8 + saillie / (np.abs(saillie).mean() * 5 + 1e-6), 0.35, 1.0)


def onde(a, graine, rangs=(1, 2, 3, 5)):
    """Bruit lisse sur un tour, de -1 à 1."""
    r = np.random.default_rng(graine)
    return sum(np.sin(a * k + r.uniform(0, 6.3)) * r.uniform(0.6, 1) / k ** 0.5 for k in rangs) / 2.2


def releve(nom):
    j, acces, image = ouvrir(nom)
    q = j['meshes'][0]['primitives'][0]
    p, uv, f = acces(q['attributes']['POSITION']).astype(float), acces(q['attributes']['TEXCOORD_0']), acces(q['indices']).reshape(-1, 3).astype(int)
    n = acces(q['attributes']['NORMAL'])
    if n[:, 2].mean() < 0:
        p = p * [-1, 1, -1]
    p -= [(p[:, 0].min() + p[:, 0].max()) / 2, p[:, 1].min(), np.median(p[:, 2])]
    m = j['materials'][q['material']]
    return p, uv, f, image(j['textures'][m['pbrMetallicRoughness']['baseColorTexture']['index']]['source']), image(j['textures'][m['normalTexture']['index']]['source'])


def fondre(x, a, b):
    x = np.clip((x - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


def profil(t, trapu):
    """Part du rayon à la descente t : le ventre rentre lentement, puis d'un coup."""
    return 0.985 - 0.80 * np.clip(t, 0, 1) ** (1 / trapu)


def redresser(p):
    """Place de chaque point entre les deux bords du relevé, de -1 à 1 : ses bords sont en biais."""
    y = np.linspace(p[:, 1].min(), p[:, 1].max(), 24)
    pas = y[1] - y[0]
    g, d = np.array([np.percentile(p[np.abs(p[:, 1] - v) < pas, 0], [3, 97]) for v in y]).T
    doux = np.array([0.25, 0.5, 0.25])
    for _ in range(3):
        g, d = (np.convolve(np.pad(b, 1, 'edge'), doux, 'valid') for b in (g, d))
    g, d = np.interp(p[:, 1], y, g), np.interp(p[:, 1], y, d)
    return np.clip(2 * (p[:, 0] - g) / (d - g) - 1, -1.15, 1.15)


def flanc(source, R, fond, graine, trapu, tours=4):
    p0, uv0, f0 = source
    large, haut = redresser(p0), p0[:, 1].max()
    r = np.random.default_rng(graine)
    P, U, F, k, pans = [], [], [], 0, []
    for c in range(tours):
        miroir = -1 if c % 2 else 1
        x, t = large * miroir, 1 - p0[:, 1] / haut                      # t : 0 en haut, 1 au bout
        a = 2 * np.pi * (c + r.uniform(-0.03, 0.03)) / tours + x * np.pi / tours * 1.16
        # Chaque pan étire le relevé à sa façon : deux voisins, même en miroir, ne se ressemblent pas.
        t = np.clip(np.clip(t, 0, 1) ** r.uniform(0.72, 1.4) + 0.07 * onde(a, graine + 9, (2, 3, 5)) * np.sin(np.pi * np.clip(t, 0, 1)), 0, 1)
        # Des pointes inégales, comme une racine de montagne arrachée.
        profond = fond * (0.78 + 0.22 * onde(a, graine, (1, 2, 3)) + 0.16 * t * onde(a, graine + 3, (4, 7, 9)))
        rayon = R * profil(t, trapu) * (1 + 0.16 * onde(a, graine + 1, (2, 3, 4)) * np.minimum(t * 3, 1))
        # Là où deux pans se croisent, leur relief s'efface au profit d'un relief commun : pas de fente.
        couture = fondre(np.abs(large), 0.5, 0.84)
        commun = 0.62 * onde(a + t * 1.7, graine + 5, (7, 11, 16)) + 0.3 * onde(a * 1.0 - t * 5.0, graine + 6, (13, 21))
        saillie = np.clip(p0[:, 2], -3.5, 4.5) * 0.52 * (1 - 0.55 * t) * (1 - couture) + commun * couture * np.minimum(t * 4, 1)
        saillie -= 0.07 * R * fondre(np.abs(large), 0.9, 1.1)      # le bord du pan rentre sous son voisin
        # Rien ne dépasse au ras du sol : on ne marcherait pas sur ce que l'on voit.
        bord = np.clip((t * fond - 0.15) / 2.2, 0, 1)
        rayon = np.where(bord < 1, np.minimum(rayon + saillie, R * 0.985 + bord * 1.6), rayon + saillie)
        glisse = t ** 1.6
        P.append(np.stack([np.cos(a) * rayon + glisse * 2.4 * np.cos(graine), -0.15 - t * profond, np.sin(a) * rayon + glisse * 2.4 * np.sin(graine)], 1))
        U.append(uv0)
        F.append((f0[:, ::-1] if miroir > 0 else f0) + k)
        pans.append(slice(k, k + len(p0)))
        k += len(p0)
    # Le cœur, derrière : on ne voit jamais à travers.
    C, L = 40, 14
    t, a = np.repeat(np.linspace(0, 1, L), C), np.tile(np.arange(C) * 2 * np.pi / C, L)
    coeur = R * profil(t, trapu) * (0.80 if tours > 3 else 0.55) * (1 - t ** 6)
    profond = fond * (0.80 + 0.2 * onde(a, graine, (1, 2, 3))) * 0.84
    P.append(np.stack([np.cos(a) * coeur + t ** 1.6 * 2.4 * np.cos(graine), -0.4 - t * profond, np.sin(a) * coeur + t ** 1.6 * 2.4 * np.sin(graine)], 1))
    U.append(np.stack([0.5 + 0.3 * np.cos(a), 0.3 + 0.4 * t], 1))
    F.append(np.array([(j * C + i, j * C + (i + 1) % C, (j + 1) * C + i, j * C + (i + 1) % C, (j + 1) * C + (i + 1) % C, (j + 1) * C + i)
                       for j in range(L - 1) for i in range(C)]).reshape(-1, 3) + k)
    p, uv, f = np.concatenate(P), np.concatenate(U), np.concatenate(F)
    n = normales(p, f)
    dehors = (n * (p * [1, 0, 1])).sum(1).mean()
    if dehors < 0:
        f, n = f[:, ::-1], -n
    ombre = np.full(len(p), 0.3)      # le cœur reste sombre
    for pan in pans:                  # pan par pan : un voisin qui passe devant n'assombrit pas
        ombre[pan] = np.clip(creux(p[pan], n[pan]), 0.5, 1.0)
    return p, n, uv, f, ombre


def dessus(R, graine, C=224):
    """Le sol : plat à 4 cm près, au bord brisé en dalles. Sous leurs brèches, un rebord de roche va
    jusqu'au rayon exact, 15 cm plus bas : on voit toujours de la pierre là où l'on tient."""
    r = np.random.default_rng(graine + 40)
    a = np.arange(C) * 2 * np.pi / C
    bout, bas, pente = np.zeros(C), np.zeros(C), np.zeros(C)
    k = 0
    while k < C:                                                    # une dalle après l'autre
        n = int(r.integers(4, 15))
        q = slice(k, min(k + n, C))
        bout[q] = 1 - 0.052 * r.random() ** 1.5 - 0.008 * r.random(C)[q]
        bas[q], pente[q] = -r.uniform(0.0, 0.05), r.uniform(0.0, 0.05)
        k += n
    P, O = [], []

    def tour(part, y, ombre):
        P.append(np.stack([np.cos(a) * R * part, np.broadcast_to(y, C), np.sin(a) * R * part], 1))
        O.append(np.full(C, ombre))

    plat = lambda part: 0.03 * np.sin(np.cos(a) * part * R * 0.9 + graine) * np.cos(np.sin(a) * part * R * 0.7 + graine * 2) - 0.012
    for part in (0.0, 0.22, 0.44, 0.64, 0.8, 0.9):
        tour(part, plat(part), 1.0)
    tour(bout - 0.03, plat(0.93) + bas * 0.5, 1.0)
    tour(bout - 0.006, plat(0.95) + bas, 1.0)
    tour(bout, bas - pente - 0.03, 0.9)                             # l'arête, ébréchée
    tour(bout - 0.004, -0.15, 0.5)
    tour(0.988 + 0.004 * onde(a, graine + 7, (9, 17, 29)), -0.16 - 0.02 * r.random(C), 0.85)
    tour(0.982 + 0.006 * onde(a, graine + 8, (11, 19, 31)), -0.5 - 0.3 * r.random(C), 0.7)
    tour(0.86, -0.9, 0.35)
    p, O = np.concatenate(P), np.concatenate(O)
    f = np.array([(k * C + i, k * C + (i + 1) % C, (k + 1) * C + i, k * C + (i + 1) % C, (k + 1) * C + (i + 1) % C, (k + 1) * C + i)
                  for k in range(len(P) - 1) for i in range(C)]).reshape(-1, 3)
    p[:C] = p[:C].mean(0)
    # Des arêtes vives au bord : chaque face y garde sa normale.
    dur = f.min(1) >= 7 * C
    p, O, f = np.concatenate([p, p[f[dur]].reshape(-1, 3)]), np.concatenate([O, O[f[dur]].reshape(-1)]), np.concatenate([f[~dur], np.arange(dur.sum() * 3).reshape(-1, 3) + len(p)])
    face = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    if face[(~dur).sum() // 2, 1] < 0:
        f, face = f[:, ::-1], -face
    n = np.zeros_like(p)
    for c in range(3):
        np.add.at(n, f[:, c], face)
    n /= np.linalg.norm(n, axis=1)[:, None] + 1e-9
    n[:C] = [0, 1, 0]
    return p, n, None, f, O


formes = {}
pres, loin = releve('paroi-strates-1.glb'), releve('paroi-strates-1-loin.glb')
for nom, R, fond, graine, trapu in (('Roc', 10.0, 21.0, 11, 0.62), ('Ruines', 11.0, 18.0, 23, 0.55), ('Nid', 9.0, 24.0, 37, 0.7)):
    formes[nom] = dessus(R, graine)
    formes[nom + 'Flanc'] = flanc(pres[:3], R, fond, graine, trapu)
formes['Debris'] = flanc(loin[:3], 4.0, 9.0, 51, 0.6, 3)
j, acces, _ = ouvrir('batis.glb')
for nd in j['nodes']:
    if nd.get('name') in ('Dallage', 'Murs', 'Paille', 'PlumesPosees', 'SommetA', 'SommetB'):
        morceaux = [(acces(q['attributes']['POSITION']).astype(float), acces(q['attributes']['NORMAL']).astype(float), acces(q['attributes']['COLOR_0']).astype(float),
                     acces(q['indices']).reshape(-1, 3).astype(int)) for q in j['meshes'][nd['mesh'] if 'mesh' in nd else j['nodes'][nd['children'][0]]['mesh']]['primitives']]
        p, n, c, f = morceaux[0]
        c = c / (255 if c.max() < 256 and c.max() > 1.01 else 65535 if c.max() > 256 else 1)
        # Les joints des murs : sombres, pas noirs. On y devine encore la pierre.
        ombre = np.clip(c[:, 0], 0, 1)
        formes[nd['name']] = (p, n, None, f, 0.62 + 0.38 * ombre if nd['name'] in ('Murs', 'Dallage') else ombre)
glb.ecrire_lisse(MONDE + 'ilots.glb', formes)
pres[3].convert('RGB').save(MONDE + 'strates.webp', quality=84, method=5)
pres[4].convert('RGB').save(MONDE + 'strates_relief.webp', quality=86, method=5)
print({f: os.path.getsize(MONDE + f) // 1024 for f in sorted(os.listdir(MONDE)) if f.endswith(('webp', 'glb'))})
