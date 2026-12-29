"""La vieille bête, tirée de l'éléphant sauvage : la peau nue, les yeux et les défenses, cassées.
    python3 -I vieillir.py <dossier elephant_sauvage> <Leather007_1K-JPG.zip> <sortie>
Mêmes os et mêmes gestes. Aucune image dans le GLB : assets/creatures/vieille_bete/*.tres.
Chaque sommet de la peau garde sa place au repos (TEXCOORD_1 : x et z, en mètres) et ce que
la mousse y prend (COLOR_0, rouge) : elle suit la peau quand la bête bouge."""
import io, json, struct, sys, zipfile
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, binary_dilation

SOURCE, CUIR, SORTIE = sys.argv[1:4]
COMP = {5121: 'u1', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
LARGE = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
GRIS = np.array([93.0, 82.0, 68.0])       # sa peau, terne et sombre
COUPES = {1: 0.74, -1: 0.45}              # où casse chaque défense, de la racine (0) à la pointe (1)


def doux(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --- Lire -------------------------------------------------------------------------------
brut = open(SOURCE + '/elephant_sauvage.glb', 'rb').read()
n = struct.unpack('<I', brut[12:16])[0]
doc, corps = json.loads(brut[20:20 + n]), brut[28 + n:]


def lire(i):
    a = doc['accessors'][i]
    v = doc['bufferViews'][a['bufferView']]
    k, t = LARGE[a['type']], np.dtype(COMP[a['componentType']])
    o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    assert v.get('byteStride', t.itemsize * k) == t.itemsize * k, 'données entrelacées'
    return np.frombuffer(corps, t, a['count'] * k, o).reshape(-1, k).copy()


noeuds = {x['name']: x for x in doc['nodes']}
prim = lambda nom: doc['meshes'][noeuds[nom]['mesh']]['primitives'][0]
charger = lambda p: ({k: lire(i) for k, i in p['attributes'].items()}, lire(p['indices']).reshape(-1, 3).astype(int))
os_ = [doc['nodes'][j]['name'] for j in doc['skins'][0]['joints']]
maitre = lambda A: np.array(os_)[A['JOINTS_0'][np.arange(len(A['WEIGHTS_0'])), A['WEIGHTS_0'].argmax(1)]]

# --- La peau : ce que la mousse y prend ---------------------------------------------------
peau, peau_t = charger(prim('Elephant'))
P, N = peau['POSITION'], peau['NORMAL']
mousse = doux(N[:, 1], 0.25, 0.85) * doux(P[:, 1], 2.7, 3.9)
mousse *= np.where(np.char.startswith(maitre(peau), 'Oreille'), 0.5, 1.0)
mousse *= np.where(np.char.startswith(maitre(peau), 'Trompe'), 0.35, 1.0)
peau['TEXCOORD_1'] = P[:, [0, 2]].astype('<f4')
couleur = np.ones((len(P), 4), '<f4')
couleur[:, 0] = mousse
peau['COLOR_0'] = couleur

# --- Les yeux et les défenses, pris dans le harnais ------------------------------------------
harnais, harnais_t = charger(prim('Harnais'))
H = harnais['POSITION']
AVANT = H.copy()
_, soude = np.unique(np.round(H, 4), axis=0, return_inverse=True)
soude = soude.ravel()
pere = np.arange(soude.max() + 1)


def racine(a):
    while pere[a] != a:
        pere[a] = pere[pere[a]]
        a = pere[a]
    return a


for t in harnais_t:
    for k in t[1:]:
        pere[racine(soude[k])] = racine(soude[t[0]])
morceau = np.array([racine(i) for i in soude])
garde, defenses = [], {}
for c in np.unique(morceau):
    m = np.flatnonzero(morceau == c)
    bas, haut = H[m].min(0), H[m].max(0)
    if np.allclose(haut - bas, 0.145, atol=0.02) and 3.7 < bas[1] < 4.0:
        garde.append(c)
    elif len(np.unique(soude[m])) == 228 and haut[2] > 4.0:
        garde.append(c)
        defenses[int(np.sign(H[m, 0].mean()))] = c
assert len(garde) == 4 and set(defenses) == {1, -1}, (garde, defenses)

hasard = np.random.default_rng(634)
for cote, c in defenses.items():
    m = np.flatnonzero(morceau == c)
    places = {}
    for i in m:
        places.setdefault(soude[i], H[i].astype(float))
    ids = list(places)
    X = np.array([places[i] for i in ids])
    # Les anneaux, comptés de proche en proche depuis la pointe (ses 12 points se touchent).
    proches = [np.argsort(np.linalg.norm(X - x, axis=1))[:12] for x in X]
    pointe = min(proches, key=lambda q: np.linalg.norm(X[q] - X[q].mean(0), axis=1).max())
    voisins = {i: set() for i in ids}
    for t in harnais_t[morceau[harnais_t[:, 0]] == c]:
        s = soude[t]
        for a, b in ((0, 1), (1, 2), (2, 0)):
            voisins[s[a]].add(s[b])
            voisins[s[b]].add(s[a])
    rang, front, r = {}, {ids[i] for i in pointe}, 0
    while front:
        for i in front:
            rang[i] = r
        front = {v for i in front for v in voisins[i]} - set(rang)
        r += 1
    tailles = [sum(1 for v in rang.values() if v == q) for q in range(r)]
    assert tailles == [12] * 19, tailles
    anneaux = [[i for i in ids if rang[i] == 18 - q] for q in range(19)]   # 0 : dans la tête
    centre = np.array([np.mean([places[i] for i in a], 0) for a in anneaux])
    q = round(COUPES[cote] * 18)
    axe = centre[q + 1] - centre[q - 1]
    axe /= np.linalg.norm(axe)
    rayon = np.mean([np.linalg.norm(places[i] - centre[q]) for i in anneaux[q]])
    neuf = {}
    for tour, (part, avance) in enumerate(((0.93, 0.55), (0.55, 0.35), (0.2, 0.75))):
        for i in anneaux[q + 1 + tour]:
            d = places[i] - centre[q + 1 + tour]
            d -= axe * d.dot(axe)
            d /= np.linalg.norm(d)
            neuf[i] = centre[q] + d * rayon * part + axe * rayon * (avance + hasard.uniform(-0.45, 0.45))
    fond = np.mean([neuf[i] for i in anneaux[q + 3]], 0)
    for a in anneaux[q + 4:]:
        for i in a:
            neuf[i] = fond
    for i in m:
        if soude[i] in neuf:
            H[i] = neuf[soude[i]]
    print('défense', cote, "coupée à l'anneau", q, 'rayon %.3f' % rayon)

garder_t = harnais_t[np.isin(morceau[harnais_t[:, 0]], garde)]
travers = np.cross(H[garder_t[:, 1]] - H[garder_t[:, 0]], H[garder_t[:, 2]] - H[garder_t[:, 0]])
bonnes = np.linalg.norm(travers, axis=1) > 1e-8
garder_t, travers = garder_t[bonnes], travers[bonnes]
# La cassure est à facettes : ses faces ne partagent aucun sommet.
casse = np.linalg.norm(H - AVANT, axis=1) > 1e-5
franches = casse[garder_t].any(1)
sommets, faces, vu = [], [], {}
for t, franche in zip(garder_t, franches):
    f = []
    for i in map(int, t):
        if franche or i not in vu:
            sommets.append(i)
            if not franche:
                vu[i] = len(sommets) - 1
            f.append(len(sommets) - 1)
        else:
            f.append(vu[i])
    faces.append(f)
faces = np.array(faces)
dures = {k: v[sommets].copy() for k, v in harnais.items()}
for f, x in zip(faces[franches], travers[franches]):
    dures['NORMAL'][f] = x / np.linalg.norm(x)

# --- Écrire -----------------------------------------------------------------------------
gardes = [i for i, x in enumerate(doc['nodes']) if x['name'] != 'NacelleBois']
place = {v: k for k, v in enumerate(gardes)}
blob, vues, acces, deja = bytearray(), [], [], {}


def ajouter(a, type_, comp, cible=None, bornes=False):
    blob.extend(b'\0' * (-len(blob) % 4))
    v = {'buffer': 0, 'byteOffset': len(blob), 'byteLength': a.nbytes}
    if cible:
        v['target'] = cible
    blob.extend(a.tobytes())
    vues.append(v)
    x = {'bufferView': len(vues) - 1, 'componentType': comp, 'count': a.size // LARGE[type_], 'type': type_}
    if bornes:
        b = a.reshape(-1, LARGE[type_])
        x['min'], x['max'] = b.min(0).tolist(), b.max(0).tolist()
    acces.append(x)
    return len(acces) - 1


def recopier(i):
    if i not in deja:
        a = doc['accessors'][i]
        deja[i] = ajouter(lire(i), a['type'], a['componentType'], bornes='min' in a)
    return deja[i]


def maillage(nom, A, F):
    types = {2: 'VEC2', 3: 'VEC3', 4: 'VEC4'}
    comps = {'|u1': 5121, '<u2': 5123, '<f4': 5126}
    attributs = {k: ajouter(v, types[v.shape[1]], comps[v.dtype.str], 34962, k == 'POSITION') for k, v in A.items()}
    return {'name': nom, 'primitives': [{'attributes': attributs, 'indices': ajouter(F.astype('<u4').ravel(), 'SCALAR', 5125, 34963)}]}


sorti = {'asset': {'version': '2.0', 'generator': 'outils/elephant/vieillir.py'}, 'scene': 0,
         'scenes': [{**s, 'nodes': [place[i] for i in s['nodes'] if i in place]} for s in doc['scenes']], 'nodes': []}
for i in gardes:
    x = dict(doc['nodes'][i])
    if 'children' in x:
        x['children'] = [place[c] for c in x['children'] if c in place]
    if x['name'] == 'Elephant':
        x['mesh'] = 0
    elif x['name'] == 'Harnais':
        x['name'], x['mesh'] = 'Defenses', 1
    sorti['nodes'].append(x)
sorti['meshes'] = [maillage('Peau', peau, peau_t), maillage('Defenses', dures, faces)]
sorti['skins'] = [{**s, 'joints': [place[j] for j in s['joints']], 'inverseBindMatrices': recopier(s['inverseBindMatrices'])} for s in doc['skins']]
for s in sorti['skins']:
    if 'skeleton' in s:
        s['skeleton'] = place[s['skeleton']]
sorti['animations'] = [{'name': a['name'],
    'samplers': [{**s, 'input': recopier(s['input']), 'output': recopier(s['output'])} for s in a['samplers']],
    'channels': [{**c, 'target': {**c['target'], 'node': place[c['target']['node']]}} for c in a['channels']]} for a in doc['animations']]
sorti['accessors'], sorti['bufferViews'] = acces, vues
blob.extend(b'\0' * (-len(blob) % 4))
sorti['buffers'] = [{'byteLength': len(blob)}]
texte = json.dumps(sorti, separators=(',', ':')).encode()
texte += b' ' * (-len(texte) % 4)
with open(SORTIE + '/vieille_bete.glb', 'wb') as f:
    f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(texte) + len(blob)))
    f.write(struct.pack('<I4s', len(texte), b'JSON') + texte + struct.pack('<I4s', len(blob), b'BIN\0') + blob)
print('glb', 28 + len(texte) + len(blob), 'octets ;', len(peau_t), 'faces de peau,', len(faces),
      "de défenses et d'yeux ;", [a['name'] for a in sorti['animations']])

# --- Les images : la peau et l'ivoire, sans l'ombre du fer ----------------------------------
def morceaux(uv, faces_, taille):
    im_ = Image.new('1', taille)
    trait = ImageDraw.Draw(im_)
    for t in uv[faces_] * taille:
        trait.polygon([tuple(x) for x in t], fill=1)
    return np.asarray(im_).astype(float)


def clarte(im_):
    return im_ @ [0.3, 0.59, 0.11]


def autour(a, masque, s):
    return gaussian_filter(a * masque, s) / np.maximum(gaussian_filter(masque, s), 1e-3)


def sans_ombre(im_, masque, teinte, s, bas, haut):
    """Chaque point, comparé à ce qui l'entoure : les plis restent, les grandes ombres s'en vont."""
    gris = clarte(im_)
    neuve = teinte * np.clip((gris + 2) / (autour(gris, masque, s) + 2), bas, haut)[..., None]
    # Une seconde fois, plus large : les bords de l'armure.
    neuve *= np.clip(clarte(teinte).mean() / np.maximum(autour(clarte(neuve), masque, s * 2), 1), 0.7, 1.5)[..., None] ** 0.8
    # Hors des morceaux, la couleur moyenne : aucun liseré aux coutures.
    return np.where(binary_dilation(masque > 0)[..., None], neuve, teinte.reshape(-1, 3).mean(0))


def ecrire(im_, nom, taille=None):
    im_ = Image.fromarray(np.clip(im_, 0, 255).astype('u1'))
    if taille:
        im_ = im_.resize(taille, Image.LANCZOS)
    im_.save(SORTIE + '/' + nom, quality=88, method=6)


ouvrir = lambda nom: np.asarray(Image.open(SOURCE + '/' + nom).convert('RGB')).astype(float)
im = ouvrir('elephant_sauvage_peau_couleur.webp')
ilots = morceaux(peau['TEXCOORD_0'], peau_t, im.shape[1::-1])
gris = clarte(im)
# Là où sa couleur se lit encore (oreilles, ongles, trompe), on en garde un peu.
clair = 0.35 * doux(autour(gris, ilots, 14), 26, 48)[..., None]
teinte = GRIS * (1 - clair) + im / np.maximum(gris, 1)[..., None] * GRIS.mean() * clair
ecrire(sans_ombre(im, ilots, teinte, 14, 0.55, 1.3), 'vieille_bete_peau.webp')

im = ouvrir('elephant_sauvage_harnais_couleur.webp')
est_dent = np.isin(morceau[harnais_t[:, 0]], list(defenses.values()))
est_oeil = np.isin(morceau[harnais_t[:, 0]], [c for c in garde if c not in defenses.values()])
dents = morceaux(harnais['TEXCOORD_0'], harnais_t[est_dent], im.shape[1::-1])
yeux = binary_dilation(morceaux(harnais['TEXCOORD_0'], harnais_t[est_oeil], im.shape[1::-1]) > 0, iterations=3)
taches = gaussian_filter(hasard.normal(size=dents.shape), 22)
taches = doux(taches / taches.std(), -0.3, 1.6)[..., None]
ivoire = np.array([139.0, 122.0, 92.0]) * (1 - taches) + np.array([88.0, 70.0, 46.0]) * taches
ecrire(np.where(yeux[..., None], im, sans_ombre(im, dents, ivoire, 12, 0.7, 1.2)), 'vieille_bete_defenses.webp', (1024, 1024))

z = zipfile.ZipFile(CUIR)
nom = next(x for x in z.namelist() if 'NormalGL' in x)
Image.open(io.BytesIO(z.read(nom))).convert('RGB').resize((512, 512), Image.LANCZOS).save(SORTIE + '/cuir_relief.webp', quality=92, method=6)
