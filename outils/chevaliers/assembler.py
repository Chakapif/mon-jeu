"""assembler.py chevalier|statue entrée.glb sortie.glb : range un modèle fini pour qu'il coûte peu à dessiner.

chevalier : une seule matière au lieu de trois, des mesures en mètres, les os et les morceaux nommés comme ceux de KayKit : le jeu les réunit de près
(corps_reuni.gd) et les fait voler à sa mort (effets_os.gd). Son marteau est dans son dos ; il le prend pour frapper, et sa
main droite se ferme dessus. Le reste du temps, ses mains sont ouvertes. Puis la version simple, avec outils/squelettes/loin.py.
statue : un seul maillage, et la même version simple.
   python3 outils/chevaliers/assembler.py chevalier brouillon.glb origine.glb assets/creatures/chevaliers/chevalier-maudit.glb
Une fois Godot passé (fichier .import créé), « regler » écrit les images à côté et les distances dans l'import :
   python3 outils/chevaliers/assembler.py regler assets/creatures/chevaliers/*.glb
Brouillon : le modèle de l'auteur (License.txt), avec ses gestes, les poings fermés et l'arme en main. Origine : le même corps
avant cela, l'arme dans le dos et les mains ouvertes ; il donne aussi les images."""
import io, json, os, re, sys

arguments, sys.argv = sys.argv[1:], sys.argv[:1]   # loin.py traite tout ce qu'il trouve dans sys.argv
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'squelettes'))
import loin   # bpy d'abord : c'est lui qui apporte bmesh
import numpy as np
from PIL import Image

OS = {'_rootJoint': 'root', 'hips': 'hips', 'spine': 'spine', 'chest': 'chest', 'neck': 'neck', 'head': 'head', 'shoulder': 'shoulder',
      'arm': 'upperarm', 'elbow': 'lowerarm', 'wrist': 'wrist', 'leg': 'upperleg', 'knee': 'lowerleg', 'anke': 'foot', 'foot': 'toes'}
GARDES = ('head', 'handslot.r', 'handslot.l')   # le jeu les cherche par leur nom
MEMBRES = {'neck': 'Corps', 'head': 'Head', 'arme': 'Arme',
           **{m + '.' + c: nom + cote for c, cote in (('r', 'Droit'), ('l', 'Gauche'))
              for nom, l in (('Bras', ('upperarm', 'lowerarm', 'wrist')), ('Jambe', ('upperleg', 'lowerleg', 'foot', 'toes'))) for m in l}}
# Matière -> sa place dans l'image commune (x, y, côté, en pixels). Le corps garde sa finesse.
CASES, TAILLE = {'knight': (0, 0, 1024), 'weapons': (1024, 0, 512), 'cloth': (1024, 512, 512)}, (1536, 1024)
COUPS = '_Attack_'      # les gestes où il a le marteau en main
PRISE = .16            # s : le temps de le décrocher ou de le raccrocher
SOMBRE = .20           # ce que le métal garde de sa lumière ; le tissu ne change pas. C'est l'allure choisie, presque noire
ENVERS = .003          # m : l'étoffe se voit des deux côtés, son envers est une seconde couche
STATUE_LOIN = 3000     # triangles
STATUE_DISTANCE = 25.0  # m : plus grande qu'un ennemi, elle garde son détail plus longtemps


def matrice(n):
    if 'matrix' in n: return np.array(n['matrix'], float).reshape(4, 4).T
    x, y, z, w = n.get('rotation', (0, 0, 0, 1)); m = np.eye(4)
    m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * n.get('scale', (1, 1, 1))
    m[:3, 3] = n.get('translation', (0, 0, 0)); return m


def quaternion(m):
    k = np.array([[m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0], [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0],
                  [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0], [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], m.trace()]]) / 3
    v, q = np.linalg.eigh(k); return q[:, -1]


def mondes(N):
    pere = {c: i for i, n in enumerate(N) for c in n.get('children', [])}; M = {}
    def de(i):
        if i not in M: M[i] = de(pere[i]) @ matrice(N[i]) if i in pere else matrice(N[i])
        return M[i]
    return [de(i) for i in range(len(N))], pere


def image(j, o, t):
    t = j['textures'][t['index']]; i = t.get('extensions', {}).get('EXT_texture_webp', {}).get('source', t.get('source'))
    v = j['bufferViews'][j['images'][i]['bufferView']]; d = v.get('byteOffset', 0); return Image.open(io.BytesIO(bytes(o[d:d + v['byteLength']]))).convert('RGB')


class Fichier:
    """Un .glb neuf, écrit morceau par morceau."""
    def __init__(self):
        self.o = bytearray(); self.j = dict(asset=dict(version='2.0', generator='outils/chevaliers/assembler.py'), scene=0, scenes=[dict(nodes=[0])], nodes=[], meshes=[],
                                            materials=[], textures=[], images=[], accessors=[], bufferViews=[], buffers=[{}])

    def vue(self, b, **plus):
        while len(self.o) % 4: self.o.append(0)
        self.j['bufferViews'].append(dict(buffer=0, byteOffset=len(self.o), byteLength=len(b), **plus)); self.o.extend(b); return len(self.j['bufferViews']) - 1

    def acces(self, x, t, genre, bornes=False, **plus):
        x = np.ascontiguousarray(x, t); q = dict(bufferView=self.vue(x.tobytes(), **plus), componentType={'<f4': 5126, 'u1': 5121, '<u2': 5123}[t], count=len(x), type=genre)
        if bornes: q.update(min=np.atleast_1d(x.min(0)).tolist(), max=np.atleast_1d(x.max(0)).tolist())
        self.j['accessors'].append(q); return len(self.j['accessors']) - 1

    def image(self, im, nom, qualite):
        b = io.BytesIO(); im.save(b, 'WEBP', quality=qualite, method=6); self.j['images'].append(dict(name=nom, mimeType='image/webp', bufferView=self.vue(b.getvalue())))
        self.j['textures'].append(dict(extensions=dict(EXT_texture_webp=dict(source=len(self.j['images']) - 1)))); self.j['extensionsUsed'] = self.j['extensionsRequired'] = ['EXT_texture_webp']
        return dict(index=len(self.j['textures']) - 1)

    def maillage(self, nom, P, N, U, F, J=None, W=None):
        a = dict(POSITION=self.acces(P, '<f4', 'VEC3', True, target=34962), NORMAL=self.acces(N, '<f4', 'VEC3', target=34962), TEXCOORD_0=self.acces(U, '<f4', 'VEC2', target=34962))
        if J is not None: a.update(JOINTS_0=self.acces(J, 'u1', 'VEC4', target=34962), WEIGHTS_0=self.acces(W, '<f4', 'VEC4', target=34962))
        assert len(P) < 65536
        self.j['meshes'].append(dict(name=nom, primitives=[dict(attributes=a, indices=self.acces(F.ravel(), '<u2', 'SCALAR', target=34963), material=0)])); return len(self.j['meshes']) - 1


def nom_os(n):
    m = re.match(r'(?:(L|R)_)?([A-Za-z]+?)(?:_?\d+)*$', n)
    return n if n in GARDES or n not in ('_rootJoint',) and (not m or m[2] not in OS) else 'root' if n == '_rootJoint' else OS[m[2]] + ('.' + m[1].lower() if m[1] else '')


def chevalier(entree, origine, sortie):
    j0, o0 = loin.lire(origine); M0, pere0 = mondes(j0['nodes']); la = {n.get('name'): i for i, n in enumerate(j0['nodes'])}
    j, o = loin.lire(entree); N = j['nodes']; M, pere = mondes(N); peau = j['skins'][0]; os_ = set(peau['joints']); s = Fichier()
    # Les os utiles : ceux qu'un geste bouge, ceux que le jeu cherche, et tous leurs parents.
    animes = {c['target']['node'] for a in j['animations'] for c in a['channels']}; assert animes <= os_
    assert {c['target']['path'] for a in j['animations'] for c in a['channels']} <= {'rotation', 'translation'}
    # Les doigts de la main droite se ferment sur le manche ; ceux de la gauche restent ouverts, comme chez l'auteur.
    doigts = {i: (np.array(j0['nodes'][la[n['name']]].get('rotation', (0, 0, 0, 1)), float), np.array(n.get('rotation', (0, 0, 0, 1)), float))
              for i, n in enumerate(N) if re.match(r'[LR]_(pink|ring|middle|point|thumb)', n.get('name') or '')}
    main, chest, im = (next(i for i, n in enumerate(N) if re.match(m, n.get('name') or '')) for m in (r'handslot\.r$', r'chest_', r'masse$'))
    serre = M[im].copy()   # le marteau, tenu
    for i, (ouvert, _) in doigts.items(): N[i]['rotation'] = ouvert.tolist()
    doigts = {i: q for i, q in doigts.items() if N[i]['name'].startswith('R_') and np.abs(q[0] - q[1]).max() > 1e-3}; print('doigts qui se ferment :', len(doigts))
    M, pere = mondes(N); serre = np.linalg.inv(M[main]) @ serre
    arme0 = next(i for i, n in enumerate(j0['nodes']) if 'mesh' in n and (n.get('name') or '').startswith('Maul')); chest0 = la[N[chest]['name']]
    dos = M[chest] @ np.linalg.inv(M0[chest0]) @ M0[arme0]   # le marteau, dans le dos
    utiles = animes | set(doigts) | {i for i, n in enumerate(N) if n.get('name') in GARDES}
    for i in list(utiles):
        while i in pere and pere[i] in os_: i = pere[i]; utiles.add(i)
    ordre = []
    def descendre(i):
        if i in utiles: ordre.append(i)
        for c in N[i].get('children', []): descendre(c)
    for r in j['scenes'][0]['nodes']: descendre(r)
    def tenu(i):   # l'os gardé qui porte ce nœud
        while i not in utiles: i = pere[i]
        return ordre.index(i)
    noms = [nom_os(N[i]['name']) for i in ordre]; assert len(set(noms)) == len(noms), noms; print('os :', len(os_), '->', len(noms), noms)
    echelle = np.cbrt(np.linalg.det(M[ordre[0]][:3, :3])); droits = {}
    for i in ordre:
        e = np.linalg.norm(M[i][:3, :3], axis=0); assert np.abs(e / echelle - 1).max() < .01, N[i]['name']; m = M[i].copy(); m[:3, :3] /= e; droits[i] = m
    s.j['nodes'].append(dict(name='Rig', children=[]))
    for k, i in enumerate(ordre):
        p = pere.get(i); p = p if p in utiles else None; m = (np.linalg.inv(droits[p]) if p is not None else np.eye(4)) @ droits[i]
        s.j['nodes'].append(dict(name=noms[k], translation=m[:3, 3].tolist(), rotation=quaternion(m[:3, :3]).tolist()))
        s.j['nodes'][1 + ordre.index(p) if p is not None else 0].setdefault('children', []).append(k + 1)
    # L'os du marteau, pendu à la poitrine ; les gestes le déplacent.
    kc = ordre.index(chest); m = dos.copy(); m[:3, :3] /= np.linalg.norm(m[:3, :3], axis=0); au_dos = np.linalg.inv(droits[chest]) @ m; os_arme = len(ordre)
    s.j['nodes'].append(dict(name='arme', translation=au_dos[:3, 3].tolist(), rotation=quaternion(au_dos[:3, :3]).tolist())); s.j['nodes'][1 + kc].setdefault('children', []).append(os_arme + 1); noms.append('arme')
    s.j['skins'] = [dict(joints=list(range(1, len(noms) + 1)), inverseBindMatrices=s.acces(np.array([np.linalg.inv(x).T for x in [*(droits[i] for i in ordre), m]]).reshape(-1, 16), '<f4', 'MAT4'))]
    # Une image commune à la place de trois.
    couleur, relief, matiere = (Image.new('RGB', TAILLE, f) for f in ((0, 0, 0), (128, 128, 255), (255, 242, 0)))
    for m in j0['materials']:
        x, y, c = CASES[m['name']]; p = m['pbrMetallicRoughness']; assert p.get('baseColorFactor', [1] * 4) == [1] * 4
        for toile, t in ((couleur, p['baseColorTexture']), (relief, m['normalTexture']), (matiere, p.get('metallicRoughnessTexture'))):
            if t: toile.paste(image(j0, o0, t).resize((c, c), Image.LANCZOS), (x, y))
            else: toile.paste((255, round(255 * p['roughnessFactor']), round(255 * p['metallicFactor'])), (x, y, x + c, y + c))
    metal = np.asarray(matiere, float)[..., 2:] / 255; k = 1 - (1 - SOMBRE) * metal   # la couleur est rangée pour l'œil : on assombrit la vraie lumière
    couleur = Image.fromarray((255 * (np.asarray(couleur, float) / 255) * k ** (1 / 2.2)).round().astype('u1'))
    t = [s.image(couleur, 'chevalier_couleur', 90), s.image(relief, 'chevalier_relief', 92), s.image(matiere, 'chevalier_matiere', 90)]
    s.j['materials'].append(dict(name='chevalier', normalTexture=t[1], pbrMetallicRoughness=dict(baseColorTexture=t[0], metallicRoughnessTexture=t[2])))
    # Les points, dans la pose de repos : les doigts sont déjà fermés sur le manche.
    IB = loin.acces(j, o, peau['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float); pose = np.array([M[x] @ b for x, b in zip(peau['joints'], IB)]); vers = [tenu(x) for x in peau['joints']]
    tout = []; k = 0
    for i, n in enumerate(N):
        if 'mesh' not in n: continue
        for p in j['meshes'][n['mesh']]['primitives']:
            a = p['attributes']; V, Q, U = (loin.acces(j, o, a[c]).astype(float) for c in ('POSITION', 'NORMAL', 'TEXCOORD_0')); W = np.zeros((len(V), len(noms))); F = loin.acces(j, o, p['indices']).reshape(-1, 3).astype(int)
            if 'skin' in n:
                G = loin.acces(j, o, a['JOINTS_0']).astype(int); w = loin.acces(j, o, a['WEIGHTS_0']).astype(float); w /= w.sum(1, keepdims=True); T = np.einsum('vk,vkab->vab', w, pose[G])
                for c in range(4): np.add.at(W, (np.arange(len(V)), np.array(vers)[G[:, c]]), w[:, c])
            else:
                T = np.broadcast_to(dos if i == im else M[i], (len(V), 4, 4)); W[:, os_arme if i == im else tenu(i)] = 1
            V = np.einsum('vab,vb->va', T[:, :3, :3], V) + T[:, :3, 3]; Q = np.einsum('vab,vb->va', T[:, :3, :3], Q); Q /= np.linalg.norm(Q, axis=1, keepdims=True)
            mat = j['materials'][p['material']]; x, y, c = CASES[mat['name']]; assert U.min() >= 0 and U.max() <= 1; U = (U * c + (x, y)) / TAILLE
            nom = 'Fourreau' if n['name'].startswith('dagger') else 'Arme' if i == im else None; L = [(V, Q, F)]
            if mat.get('doubleSided'): L.append((V - Q * ENVERS, -Q, F[:, ::-1]))
            for v, q, f in L: tout.append((v, q, U, W, f, nom, mat['name'] == 'cloth')); k += len(f)
    # Chaque triangle va au morceau de l'os qui le tient le plus.
    morceaux = {}
    for V, Q, U, W, F, nom, _ in tout:
        fort = W[F].sum(1).argmax(1); part = np.array([nom or MEMBRES.get(x, 'BrasDroit' if x.startswith('R_') else 'Corps') for x in noms])[fort]
        for q in np.unique(part):
            f = F[part == q]; un, r = np.unique(f, return_inverse=True); morceaux.setdefault(str(q), []).append((V[un], Q[un], U[un], W[un], r.reshape(-1, 3)))
    for nom in sorted(morceaux):
        L = morceaux[nom]; d = np.cumsum([0] + [len(x[0]) for x in L]); V, Q, U, W = (np.concatenate([x[c] for x in L]) for c in range(4)); F = np.concatenate([x[4] + e for x, e in zip(L, d)])
        J = np.argsort(-W, axis=1)[:, :4]; w = np.take_along_axis(W, J, 1); w /= w.sum(1, keepdims=True); J[w <= 0] = 0
        s.j['nodes'].append(dict(name=nom, mesh=s.maillage(nom, V, Q, U, F, J, w), skin=0)); s.j['nodes'][0]['children'].append(len(s.j['nodes']) - 1); print(' ', nom, len(F), 'triangles, de', V.min(0).round(2), 'à', V.max(0).round(2))
    s.j['animations'] = []; faits = {}
    def copie(i, fois, genre):
        if (i, fois) not in faits: faits[i, fois] = s.acces(loin.acces(j, o, i).astype(float) * fois, '<f4', genre, genre == 'SCALAR')
        return faits[i, fois]
    for a in j['animations']:
        q = dict(name=a['name'], channels=[], samplers=[])
        for c in a['channels']:
            t = a['samplers'][c['sampler']]; i = c['target']['node']; place = c['target']['path'] == 'translation'; assert not place or pere.get(i) in utiles
            q['samplers'].append(dict(input=copie(t['input'], 1, 'SCALAR'), output=copie(t['output'], float(echelle) if place else 1, 'VEC3' if place else 'VEC4'), interpolation=t.get('interpolation', 'LINEAR')))
            q['channels'].append(dict(sampler=len(q['samplers']) - 1, target=dict(node=ordre.index(i) + 1, path=c['target']['path'])))
        prendre(s, j, o, a, q, N, main, chest, serre, au_dos, ordre, doigts, os_arme, float(echelle)); s.j['animations'].append(q)
    coucher(s, [(v, w) for v, _, _, w, _, nom, etoffe in tout if not etoffe and nom != 'Arme'], ordre.index(next(i for i in ordre if N[i]['name'].startswith('hips'))) + 1)
    for c in ('min', 'max'):   # les temps se lisent en nombres seuls
        for x in s.j['accessors']:
            if x['type'] == 'SCALAR' and c in x: x[c] = np.ravel(x[c]).tolist()
    loin.ecrire(sortie, s.j, s.o); print('CHEVALIER', k, 'triangles,', len(morceaux), 'morceaux,', len(s.j['animations']), 'gestes,', os.path.getsize(sortie) // 1024, 'Ko')


def pose_a(j, o, a, N, t):
    """Les nœuds à cet instant du geste."""
    G = [dict(n) for n in N]
    for c in a['channels']:
        x = a['samplers'][c['sampler']]; x, y = loin.acces(j, o, x['input']).ravel().astype(float), loin.acces(j, o, x['output']).astype(float)
        k = int(np.clip(np.searchsorted(x, t), 0, len(x) - 1)); b = max(k - 1, 0); f = 0 if k == b else np.clip((t - x[b]) / (x[k] - x[b]), 0, 1); u, v = y[b], y[k]
        v = u * (1 - f) + (-v if len(u) == 4 and u @ v < 0 else v) * f; G[c['target']['node']][c['target']['path']] = v / np.linalg.norm(v) if len(u) == 4 else v
    return G


def coucher(s, points, bassin):
    """Mort, il repose sur le sol. Son étoffe pend sous lui et tenait son corps en l'air : on mesure donc sans elle."""
    V, W = (np.concatenate(x) for x in zip(*points)); V = np.c_[V, np.ones(len(V))]; N = s.j['nodes']; os_ = s.j['skins'][0]['joints']
    IB = loin.acces(s.j, s.o, s.j['skins'][0]['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float); pere = mondes(N)[1][bassin]
    for a in s.j['animations']:
        if not a['name'].startswith('Death_'): continue
        c = next(c for c in a['channels'] if c['target'] == dict(node=bassin, path='translation')); t = a['samplers'][c['sampler']]; Y = loin.acces(s.j, s.o, t['output']).astype(float); haut = 0
        for z, x in enumerate(loin.acces(s.j, s.o, t['input']).ravel().astype(float)):
            M, _ = mondes(pose_a(s.j, s.o, a, N, x)); H = np.array([M[i] for i in os_]) @ IB; bas = np.einsum('vo,oc,vc->v', W, H[:, 1], V).min()
            if bas > 0: Y[z] -= np.linalg.inv(M[pere][:3, :3]) @ (0, bas, 0); haut = max(haut, bas)
        t['output'] = s.acces(Y, '<f4', 'VEC3'); print('  ', a['name'], ': corps descendu de', round(float(haut), 2), 'm au plus')


def prendre(s, j, o, a, q, N, main, chest, serre, au_dos, ordre, doigts, os_arme, echelle):
    """Où est le marteau à chaque image du geste, et la main qui se ferme dessus. Dans les autres gestes, il est dans le dos :
    c'est écrit aussi, sinon il resterait en main après un coup interrompu."""
    fin = max(float(np.max(loin.acces(j, o, t['input']))) for t in a['samplers']); frappe = COUPS in a['name']
    T = np.arange(int(round(fin * 30)) + 1) / 30 if frappe else np.zeros(1); P, Q, part = [], [], np.zeros(len(T))
    if frappe:
        en_main = []
        for t in T:
            W, _ = mondes(pose_a(j, o, a, N, t)); m = np.linalg.inv(W[chest]) @ W[main] @ serre; m[:3, 3] *= echelle; m[:3, :3] /= np.linalg.norm(m[:3, :3], axis=0); en_main.append(m)
        # Il le décroche au moment où sa main passe le plus près du dos, avant la moitié du geste ; il le raccroche à la fin.
        loin_du_dos = np.array([np.linalg.norm(m[:3, 3] - au_dos[:3, 3]) for m in en_main]); prise = min(T[:max(2, len(T) // 2)][loin_du_dos[:max(2, len(T) // 2)].argmin()].clip(.1, .2), .2)
        part = np.clip(np.minimum((T - prise) / PRISE + .5, (fin - T) / PRISE), 0, 1); part[0] = 0; part = part * part * (3 - 2 * part); print('  ', a['name'], ': marteau pris à', round(float(prise), 2), 's, main à', loin_du_dos.min().round(2), 'm du dos')
    q0 = quaternion(au_dos[:3, :3])
    for z, w in enumerate(part):
        b = quaternion(en_main[z][:3, :3]) if frappe else q0; b = -b if b @ q0 < 0 else b; r = q0 * (1 - w) + b * w; r /= np.linalg.norm(r)
        Q.append(-r if Q and Q[-1] @ r < 0 else r); P.append(au_dos[:3, 3] * (1 - w) + (en_main[z][:3, 3] if frappe else 0) * w)
    temps = s.acces(T[:, None], '<f4', 'SCALAR', True)
    def piste(noeud, chemin, v):
        q['samplers'].append(dict(input=temps, output=s.acces(np.array(v), '<f4', 'VEC3' if chemin == 'translation' else 'VEC4'), interpolation='LINEAR')); q['channels'].append(dict(sampler=len(q['samplers']) - 1, target=dict(node=noeud, path=chemin)))
    piste(os_arme + 1, 'translation', P); piste(os_arme + 1, 'rotation', Q)
    for i, (ouvert, ferme) in doigts.items():
        f = -ferme if ferme @ ouvert < 0 else ferme; v = [ouvert * (1 - w) + f * w for w in part]; piste(ordre.index(i) + 1, 'rotation', [x / np.linalg.norm(x) for x in v])


def statue(entree, sortie):
    j, o = loin.lire(entree); N = j['nodes']; M, _ = mondes(N); s = Fichier(); L = []; k = 0; assert len(j['materials']) == 1
    for i, n in enumerate(N):
        for p in j['meshes'][n['mesh']]['primitives'] if 'mesh' in n else []:
            a = p['attributes']; V, Q, U = (loin.acces(j, o, a[c]).astype(float) for c in ('POSITION', 'NORMAL', 'TEXCOORD_0')); R = M[i][:3, :3]; Q = Q @ np.linalg.inv(R)
            L.append((V @ R.T + M[i][:3, 3], Q / np.linalg.norm(Q, axis=1, keepdims=True), U, loin.acces(j, o, p['indices']).reshape(-1, 3).astype(int) + k)); k += len(V)
    V, Q, U, F = (np.concatenate(x) for x in zip(*L)); m = j['materials'][0]; p = m['pbrMetallicRoughness']; s.j['materials'].append(m); faites = {}
    for ou, cle, nom, q in ((p, 'baseColorTexture', 'couleur', 90), (p, 'metallicRoughnessTexture', 'matiere', 90), (m, 'normalTexture', 'relief', 92), (m, 'occlusionTexture', 'ombre', 90)):
        if cle not in ou: continue
        i = json.dumps(j['textures'][ou[cle]['index']])   # la même image sert parfois deux fois
        if i not in faites: faites[i] = s.image(image(j, o, ou[cle]), 'statue_' + nom, q)
        ou[cle] = {**ou[cle], **faites[i]}
    m['name'] = 'statue'; s.j['nodes'].append(dict(name='Statue', mesh=s.maillage('Statue', V, Q, U, F)))
    v, f, u, n, _ = loin.simplifier(V, F, U, np.ones((len(V), 1)), STATUE_LOIN, True); assert max(np.abs(V.min(0) - v.min(0)).max(), np.abs(V.max(0) - v.max(0)).max()) < .1, 'une partie a disparu'
    simple = s.maillage('Loin', v, n, u, f); s.j['nodes'] += [dict(name=x, mesh=simple) for x in ('Loin', 'Ombre')]; s.j['scenes'][0]['nodes'] = [0, 1, 2]
    loin.ecrire(sortie, s.j, s.o); print('STATUE', len(F), '->', len(f), 'triangles,', os.path.getsize(sortie) // 1024, 'Ko')


def regler(f):
    """Les mêmes réglages d'import que loin.py ; la statue n'a pas d'os, et sa limite est plus loin."""
    j, o = loin.lire(f)
    for i in j['images']:   # Godot lit les images à côté du modèle : elles suivent chaque fabrication
        v = j['bufferViews'][i['bufferView']]; d = v['byteOffset']; open(f'{f[:-4]}_{i["name"]}.webp', 'wb').write(o[d:d + v['byteLength']])
    if 'skins' in j:
        loin.regler_l_import(f, j); s = open(f + '.import').read(); assert 'remove_immutable_tracks=' in s
        # Garder les gestes où le marteau ne bouge pas : ils le remettent dans le dos.
        open(f + '.import', 'w').write(s.replace('remove_immutable_tracks=true', 'remove_immutable_tracks=false')); return
    s = open(f + '.import').read(); D = STATUE_DISTANCE
    r = {'Statue': (0, {'end': D}), 'Loin': (1, {'begin': D - loin.ENSEMBLE}), 'Ombre': (3, {'end': D})}
    t = {'PATH:' + n: {'mesh_instance/cast_shadow': o, **{'mesh_instance/visibility_range_' + b: v for b, v in d.items()}} for n, (o, d) in r.items()}
    s, k = re.subn(r'^_subresources=.*?(?=^\w[\w/]*=|\Z)', lambda _: '_subresources=' + json.dumps({'nodes': t}, indent=0) + '\n', s, flags=re.M | re.S); assert k == 1, f
    open(f + '.import', 'w').write(s)


if arguments[0] == 'regler':
    for f in arguments[1:]: regler(f)
else: {'chevalier': chevalier, 'statue': statue}[arguments[0]](*arguments[1:])
