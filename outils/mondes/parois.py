"""parois.py <dossier des sources> : les parois du cratère et les blocs de sa rive, tirés de vrais relevés.

Entrée : paroi-ecailles.glb et paroi-loin.glb (le même relevé Poly Haven, en 6000 puis 999 triangles), ../rocs/*.npz (rocs Poly Haven,
points « p » et triangles « f »), roche-falaise-sombre_{couleur,relief,hauteur}.jpg (ambientCG).
Rend assets/boss_final/monde/ : parois.glb (Ecailles, Loin, Bloc1 à Bloc4, Caillou), ecailles et basalte en .webp.
Les parois regardent vers +Z, pied à y = 0. Couleur des sommets : rouge = ombre des creux.
"""
import glob, io, json, os, struct, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree, ConvexHull
import glb

SOURCES = sys.argv[1]
MONDE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/boss_final/monde/')


def lire(nom):
    """Points, normales, coordonnées d'image, triangles, et les images (couleur, relief)."""
    b = open(f'{SOURCES}/{nom}', 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    j, tampon = json.loads(b[20:20 + n]), b[28 + n:]
    vue = lambda k: tampon[j['bufferViews'][k].get('byteOffset', 0):][:j['bufferViews'][k]['byteLength']]
    sortes = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}

    def acces(k):
        a = j['accessors'][k]
        large = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}[a['type']]
        t = np.frombuffer(vue(a['bufferView'])[a.get('byteOffset', 0):], sortes[a['componentType']], a['count'] * large)
        return t.reshape(-1, large) if large > 1 else t

    p = j['meshes'][0]['primitives'][0]
    m = j['materials'][p['material']]
    image = lambda t: Image.open(io.BytesIO(vue(j['images'][j['textures'][t['index']]['source']]['bufferView'])))
    a = p['attributes']
    return acces(a['POSITION']), acces(a['NORMAL']), acces(a['TEXCOORD_0']), acces(p['indices']).reshape(-1, 3), \
        image(m['pbrMetallicRoughness']['baseColorTexture']), image(m['normalTexture'])


def creux(p, n):
    """Ombre des creux : un point plus bas que ses voisins, le long de sa normale, est sombre."""
    _, i = cKDTree(p).query(p, min(48, len(p) // 3))
    saillie = ((p[:, None] - p[i]) * n[:, None]).sum(-1).mean(1)
    return np.clip(0.78 + saillie / (np.abs(saillie).mean() * 5 + 1e-6), 0.35, 1.0)


def boule(finesse):
    """Directions d'une boule régulière, et ses triangles tournés vers l'extérieur."""
    t = (1 + 5 ** 0.5) / 2
    s = np.array([[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t],
                  [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]], float)
    s /= np.linalg.norm(s, axis=1)[:, None]
    for _ in range(finesse):
        f = ConvexHull(s).simplices
        s = np.concatenate([s] + [s[f[:, a]] + s[f[:, b]] for a, b in ((0, 1), (1, 2), (2, 0))])
        s /= np.linalg.norm(s, axis=1)[:, None]
        s = s[np.unique(s.round(5), axis=0, return_index=True)[1]]
    f = ConvexHull(s).simplices
    dehors = (np.cross(s[f[:, 1]] - s[f[:, 0]], s[f[:, 2]] - s[f[:, 0]]) * s[f[:, 0]]).sum(1) > 0
    return s, np.where(dehors[:, None], f, f[:, ::-1])


formes = {}
for nom, fichier in (('Ecailles', 'paroi-ecailles.glb'), ('Loin', 'paroi-loin.glb')):
    p, n, uv, f, couleur, relief = lire(fichier)
    print(nom, 'normale moyenne', n.mean(0).round(2), 'boîte', p.min(0).round(1), p.max(0).round(1), couleur.size)
    if n[:, 2].mean() < 0:  # la face visible vers +Z
        p, n = p * [-1, 1, -1], n * [-1, 1, -1]
    formes[nom] = (p, n, uv, f, creux(p, n))
    if nom == 'Ecailles':
        couleur.convert('RGB').save(MONDE + 'ecailles.webp', quality=82, method=5)
        relief.convert('RGB').save(MONDE + 'ecailles_relief.webp', quality=86, method=5)

# Les blocs : une boule tirée sur la surface d'un vrai roc. Le caillou : pareil, en plus simple.
rocs = sorted(glob.glob(f'{SOURCES}/../rocs/*.npz'))
for nom, chemin, finesse in [(f'Bloc{k + 1}', rocs[k], 3) for k in range(4)] + [('Caillou', rocs[1], 1)]:
    s, f = boule(finesse)
    q = np.load(chemin)['p'].astype(float)
    q -= (q.min(0) + q.max(0)) / 2
    q /= np.linalg.norm(q, axis=1).max()
    r = np.linalg.norm(q, axis=1)
    _, i = cKDTree(q / r[:, None]).query(s, 6)
    p = s * np.median(r[i], 1)[:, None]
    n = np.zeros_like(p)
    face = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    for a in range(3):
        np.add.at(n, f[:, a], face)
    n /= np.linalg.norm(n, axis=1)[:, None]
    formes[nom] = (p, n, None, f, creux(p, n))
glb.ecrire_lisse(MONDE + 'parois.glb', formes)

c = np.asarray(Image.open(f'{SOURCES}/roche-falaise-sombre_couleur.jpg').convert('RGB'), np.float32) / 255
gris = (c * [0.3, 0.55, 0.15]).sum(-1)
fond = gaussian_filter(gris, 70, mode='wrap')
# Le vert des lichens s'en va ; les grandes taches s'effacent : sinon le motif se répète à l'œil.
c = (gris[..., None] + (c - gris[..., None]) * 0.25) * (gris.mean() / fond)[..., None] ** 0.8
c = c.mean() + (c - c.mean()) * 0.6  # le relief fait le reste
h = np.asarray(Image.open(f'{SOURCES}/roche-falaise-sombre_hauteur.jpg').convert('L'), np.float32)
h = h - gaussian_filter(h, 60, mode='wrap')
bas, haut = np.percentile(h, [2, 98])
h = ((h - bas) / (haut - bas)).clip(0, 1)
Image.fromarray((np.dstack([c, h]).clip(0, 1) * 255).round().astype(np.uint8), 'RGBA').save(MONDE + 'basalte.webp', quality=78, alpha_quality=60, method=5, exact=True)
Image.open(f'{SOURCES}/roche-falaise-sombre_relief.jpg').convert('RGB').resize((512, 512), Image.LANCZOS).save(MONDE + 'basalte_relief.webp', quality=88, method=5)
print('basalte : clarté', round(float(c.mean()), 3), {f: os.path.getsize(MONDE + f) // 1024 for f in sorted(os.listdir(MONDE)) if f.endswith(('webp', 'glb'))})
