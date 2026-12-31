#!/usr/bin/env python3
"""chaine.py fiche.json [--photo] : un chevalier trouvé, debout, sans os ni gestes, devient un personnage du jeu. Une seule chaîne pour tous.
   python3 outils/chevaliers/chaine.py outils/chevaliers/fiches/<nom>.json --photo
1. gltfpack : environ 20 000 triangles (« triangles »), images à 1024 (« image »).
2. chaine_blender.py preparer : un seul maillage, face à +Z (« tour » s'il regarde ailleurs), pieds à zéro, à sa hauteur (« hauteur », m) ;
   ses articulations devinées, puis corrigées par « articulations » de la fiche. Regarde la planche os.png avant d'aller plus loin.
3. outils/benkei/ossature.py : les os de nos humains (noms KayKit : hips, chest, upperarm.l…) et le poids de chaque point.
4. outils/benkei/transposer.py : les gestes de nos ennemis (GESTES), recalculés sur ses longueurs ; morts posées au sol.
5. Les prises « handslot.l/r », que le jeu cherche par leur nom, le squelette nommé « Rig », la tête à part (« Head ») et la version
   simple « Loin » (outils/squelettes/loin.py), comme nos autres ennemis.
6. --photo : une planche de quelques gestes (Cycles, sur le processeur), dans le dossier de travail.
Dossier de travail : $CHAINE/<nom> (/tmp/chaine/<nom> sinon). La fiche dit d'où vient le modèle (« source », $BANQUE permis), où il va
(« sortie », chemin du dépôt), et son auteur et sa licence pour les crédits. Rien de téléchargé ne s'exécute : on lit le maillage et ses images.
Il faut gltfpack ($GLTFPACK, ou ../outils/gltfpack/gltfpack à côté de la banque), bpy, numpy, Pillow."""
import json, os, re, shutil, subprocess, sys, zipfile
import numpy as np
ICI = os.path.dirname(os.path.abspath(__file__)); DEPOT = os.path.abspath(os.path.join(ICI, '..', '..')); BENKEI = os.path.join(ICI, '..', 'benkei')
sys.path.insert(0, BENKEI)
from au_sol import lire, acc, rot   # noqa: E402

# Les gestes que le jeu tire au sort pour un ennemi (outils/squelettes/exporter.py), ceux des coups à une et deux mains, du bouclier,
# et l'attente des PNJ (Idle_A, pour un mercenaire). Tous viennent du squelette guerrier de KayKit, sauf Idle_A.
KAYKIT = {'Skeleton_Warrior': 'assets/kaykit/skeletons/Characters/gltf/Skeleton_Warrior.glb',
          'Rig_Medium_General': 'assets/kaykit/adventurers/Animations/gltf/Rig_Medium/Rig_Medium_General.glb'}
COMMUN = ['Idle', 'Idle_B', 'Idle_Combat', 'Walking_A', 'Walking_Backwards', 'Running_A', 'Running_B', 'Running_C', 'Hit_A', 'Hit_B', 'Death_A', 'Death_B',
          'Death_C_Skeletons', 'Cheer', 'Taunt_Longer', '1H_Melee_Attack_Jump_Chop', 'Dodge_Backward', 'Running_Strafe_Left', 'Running_Strafe_Right']
COUPS = ['1H_Melee_Attack_Chop', '1H_Melee_Attack_Slice_Diagonal', '2H_Melee_Idle', '2H_Melee_Attack_Chop', '2H_Melee_Attack_Slice', '2H_Melee_Attack_Spin',
         'Blocking', 'Block_Attack', 'Block_Hit']
GESTES = [f'{g}=Skeleton_Warrior/{g}' for g in COMMUN + COUPS] + ['Idle_A=Rig_Medium_General/Idle_A']
PRISE = .55   # la prise d'une main, entre le poignet et le bout des doigts


def dire(*a): print('[chaine]', *a, flush=True)


def lancer(*c):
    dire(' '.join(os.path.basename(str(x)) if i < 2 else str(x) for i, x in enumerate(c))); r = subprocess.run([str(x) for x in c])
    if r.returncode: sys.exit('[chaine] ÉCHEC : %s (code %d)' % (os.path.basename(str(c[1])), r.returncode))


def source(f, dossier):
    """Le modèle de l'auteur : un .zip s'ouvre dans un dossier neuf, sans qu'aucun chemin n'en sorte."""
    f = os.path.expandvars(f)
    if not f.endswith('.zip'): return f
    d = os.path.join(dossier, 'source'); shutil.rmtree(d, ignore_errors=True); os.makedirs(d); z = zipfile.ZipFile(f); r = os.path.realpath(d)
    if not all(os.path.realpath(os.path.join(d, n)).startswith(r + os.sep) for n in z.namelist()): sys.exit('[chaine] zip refusé : un chemin sort du dossier')
    z.extractall(d)
    for n in z.namelist():
        if re.search(r'(?i)licen[cs]e', n): dire('licence de l\'archive :', ' '.join(open(os.path.join(d, n), errors='replace').read().split())[:300])
    return next(os.path.join(a, x) for a, _, F in sorted(os.walk(d)) for x in sorted(F) if x.lower().endswith(('.gltf', '.glb')))


def triangles(f):
    if f.endswith('.glb'): j = lire(f)[0]
    else: j = json.load(open(f))
    A = j['accessors']; return sum((A[p['indices']]['count'] if 'indices' in p else A[p['attributes']['POSITION']]['count']) // 3 for m in j['meshes'] for p in m['primitives'])


def gltfpack():
    for p in (os.environ.get('GLTFPACK'), os.path.join(os.environ.get('BANQUE', '/nulle/part'), '..', 'outils', 'gltfpack', 'gltfpack'), shutil.which('gltfpack')):
        if p and os.path.isfile(p): return p
    sys.exit('[chaine] gltfpack introuvable : GLTFPACK=<chemin>')


def kaykit(dossier):
    """Les fichiers de gestes de KayKit : ceux du dépôt, sinon ceux de origin/main (copie légère)."""
    d = os.path.join(dossier, '..', 'kaykit'); os.makedirs(d, exist_ok=True)
    for nom, chemin in KAYKIT.items():
        f = os.path.join(d, nom + '.glb')
        if os.path.isfile(f): continue
        if os.path.isfile(os.path.join(DEPOT, chemin)): shutil.copy(os.path.join(DEPOT, chemin), f)
        else: open(f, 'wb').write(subprocess.run(['git', '-C', DEPOT, 'show', 'origin/main:' + chemin], capture_output=True, check=True).stdout)
    return d


def ecrire(f, j, B):
    B = bytearray(B)
    while len(B) % 4: B.append(0)
    j['buffers'][0]['byteLength'] = len(B); t = json.dumps(j, ensure_ascii=False, separators=(',', ':')).encode(); t += b' ' * (-len(t) % 4)
    open(f, 'wb').write(b'glTF' + (2).to_bytes(4, 'little') + (28 + len(t) + len(B)).to_bytes(4, 'little') + len(t).to_bytes(4, 'little') + b'JSON' + t + len(B).to_bytes(4, 'little') + b'BIN\0' + bytes(B))


def matrice(n):
    if 'matrix' in n: return np.array(n['matrix'], float).reshape(4, 4).T
    m = np.eye(4); m[:3, :3] = rot(np.array(n.get('rotation', (0, 0, 0, 1)), float)) * n.get('scale', (1, 1, 1)); m[:3, 3] = n.get('translation', (0, 0, 0)); return m


def finir(entree, sortie, mesures, fiche):
    """Les prises des mains, comme chez KayKit (le jeu y accroche une arme), et le squelette nommé « Rig »."""
    F = json.load(open(fiche)); j, B = lire(entree); N = j['nodes']; pere = {c: i for i, n in enumerate(N) for c in n.get('children', [])}
    def monde(i): return monde(pere[i]) @ matrice(N[i]) if i in pere else matrice(N[i])
    nom = {n.get('name'): i for i, n in enumerate(N)}; sk = j['skins'][0]; M = json.load(open(mesures)); H = M['hauteur']
    for n in N:
        if n.get('name') == 'Squelette' and 'mesh' not in n: n['name'] = 'Rig'
    I = acc(j, B, sk['inverseBindMatrices']).reshape(-1, 16).tolist()
    for c, s in (('l', 1), ('r', -1)):
        if 'handslot.' + c in nom: continue
        m = nom['hand.' + c]; W = monde(m); d = np.array(M['articulations']['doigts']) * [s, 1, 1] * H; p = W[:3, 3] + (d - W[:3, 3]) * PRISE
        loc = np.linalg.inv(W) @ np.r_[p, 1]; N.append({'name': 'handslot.' + c, 'translation': [float(x) for x in loc[:3]]}); N[m].setdefault('children', []).append(len(N) - 1)
        Wp = W.copy(); Wp[:3, 3] = p; sk['joints'].append(len(N) - 1); I.append(np.linalg.inv(Wp).T.ravel().tolist())
    a = np.array(I, '<f4'); B = bytearray(B)
    while len(B) % 4: B.append(0)
    j['bufferViews'].append({'buffer': 0, 'byteOffset': len(B), 'byteLength': a.nbytes}); B += a.tobytes()
    j['accessors'].append({'bufferView': len(j['bufferViews']) - 1, 'componentType': 5126, 'count': len(a), 'type': 'MAT4'}); sk['inverseBindMatrices'] = len(j['accessors']) - 1
    fixer(j, B, F.get('fixes', []), H, F.get('sans', []))
    miettes(j, B, F.get('miettes', 60))
    tete(j, B)
    j['asset']['generator'] = 'outils/chevaliers/chaine.py'
    j['asset']['copyright'] = '%s, %s (%s)' % (F.get('auteur', '?'), F.get('licence', '?'), F.get('lien', '?'))
    ecrire(sortie, j, B); dire('FINI', sortie, os.path.getsize(sortie) // 1024, 'Ko,', triangles(sortie), 'triangles,', len(j.get('animations', [])), 'gestes')


def fixer(j, B, fixes, H, sans=()):
    """« fixes » de la fiche : [{"os": "hand.r", "boite": [x0, x1, y0, y1, z0, z1]}, …], en parts de la hauteur (x vers sa gauche, y en haut,
    z devant). Ce qui est dans la boîte suit cet os seul : une épée soudée à la main reste droite, un bouclier suit l'avant-bras.
    « sans » : [{"os": ["upperarm", "lowerarm", "hand"], "boite": […]}, …] : dans la boîte, ces os (des deux côtés) ne tirent plus rien ;
    les tassettes près des mains ne s'envolent plus avec elles. Passe avant « fixes »."""
    if not fixes and not sans: return
    n = next(x for x in j['nodes'] if 'mesh' in x and 'skin' in x); p = j['meshes'][n['mesh']]['primitives'][0]; sk = j['skins'][n['skin']]
    noms = [j['nodes'][x].get('name') for x in sk['joints']]; P = acc(j, B, p['attributes']['POSITION']) / H
    for nom in ('JOINTS_0', 'WEIGHTS_0'):   # écrits à leur place dans le fichier, au même format
        a = j['accessors'][p['attributes'][nom]]; assert 'byteStride' not in j['bufferViews'][a['bufferView']] and a['componentType'] in (5121, 5123, 5126), nom
    J, W = acc(j, B, p['attributes']['JOINTS_0']), acc(j, B, p['attributes']['WEIGHTS_0'])
    def dans(b): x0, x1, y0, y1, z0, z1 = b; return (P[:, 0] >= x0) & (P[:, 0] <= x1) & (P[:, 1] >= y0) & (P[:, 1] <= y1) & (P[:, 2] >= z0) & (P[:, 2] <= z1)
    W = W.astype(float).copy()
    for f in sans:
        m = dans(f['boite']); interdit = np.isin(np.array(noms)[J.astype(int)], [o + c for o in f['os'] for c in ('', '.l', '.r')]) & m[:, None]
        W[interdit] = 0; vide = m & (W.sum(1) < 1e-6); J[vide] = 0; J[vide, 0] = noms.index('hips'); W[vide] = 0; W[vide, 0] = 1
        W[m] /= W[m].sum(1, keepdims=True); dire('sans', '/'.join(f['os']), ':', int(interdit.any(1).sum()), 'points')
    for f in fixes:
        x0, x1, y0, y1, z0, z1 = f['boite']; m = (P[:, 0] >= x0) & (P[:, 0] <= x1) & (P[:, 1] >= y0) & (P[:, 1] <= y1) & (P[:, 2] >= z0) & (P[:, 2] <= z1)
        J[m] = 0; J[m, 0] = noms.index(f['os']); W[m] = 0; W[m, 0] = 1; dire('fixé à', f['os'], ':', int(m.sum()), 'points')
        # L'arme est soudée au reste (la pointe au soleret, la lame à la tassette) : les triangles entre elle et ce qui ne suit pas
        # la main s'étireraient en grandes voiles. Ils partent ; on ne les voyait pas, collés au corps.
        T = acc(j, B, p['indices']).reshape(-1, 3); w = (W * (J == noms.index(f['os']))).sum(1)[T]
        voile = m[T].any(1) & (w.min(1) < .3); a = T[~voile].ravel().astype('<u4'); o = len(B)
        while o % 4: B.append(0); o += 1
        B += a.tobytes(); j['bufferViews'].append({'buffer': 0, 'byteOffset': o, 'byteLength': a.nbytes, 'target': 34963})
        j['accessors'].append({'bufferView': len(j['bufferViews']) - 1, 'componentType': 5125, 'count': len(a), 'type': 'SCALAR'}); p['indices'] = len(j['accessors']) - 1
        dire('détaché :', int(voile.sum()), 'triangles entre l\'arme et le corps')
    for nom, x in (('JOINTS_0', J), ('WEIGHTS_0', W)):
        a = j['accessors'][p['attributes'][nom]]; v = j['bufferViews'][a['bufferView']]; o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        b = x.astype({5121: 'u1', 5123: '<u2', 5126: '<f4'}[a['componentType']]).tobytes() if not a.get('normalized') else (x * {5121: 255, 5123: 65535}[a['componentType']]).round().astype({5121: 'u1', 5123: '<u2'}[a['componentType']]).tobytes()
        B[o:o + len(b)] = b


def miettes(j, B, seuil=60):
    """Les éclats : un morceau détaché de moins de « seuil » points (soudés à 1 mm près, les coutures d'image ne coupent pas) part.
    La simplification laisse au sol un bout de pointe ou de cape, qui flotte en noir dès que le corps bouge."""
    n = next(x for x in j['nodes'] if 'mesh' in x and 'skin' in x); p = j['meshes'][n['mesh']]['primitives'][0]
    P = acc(j, B, p['attributes']['POSITION']); T = acc(j, B, p['indices']).reshape(-1, 3).astype(int)
    _, s = np.unique(np.round(P / .001).astype(np.int64), axis=0, return_inverse=True); s = s.ravel(); pere = np.arange(s.max() + 1)
    def racine(a):
        while pere[a] != a: pere[a] = pere[pere[a]]; a = pere[a]
        return a
    for a, b, c in s[T]:
        for u, v in ((a, b), (a, c)):
            ru, rv = racine(u), racine(v)
            if ru != rv: pere[ru] = rv
    r = np.array([racine(x) for x in range(len(pere))]); taille = np.bincount(r, minlength=len(pere))
    eclat = (taille[r[s[T[:, 0]]]] < seuil)
    if not eclat.any(): return
    a = T[~eclat].ravel().astype('<u4'); o = len(B)
    while o % 4: B.append(0); o += 1
    B += a.tobytes(); j['bufferViews'].append({'buffer': 0, 'byteOffset': o, 'byteLength': a.nbytes, 'target': 34963})
    j['accessors'].append({'bufferView': len(j['bufferViews']) - 1, 'componentType': 5125, 'count': len(a), 'type': 'SCALAR'}); p['indices'] = len(j['accessors']) - 1
    dire('éclats ôtés :', len(set(r[s[T[eclat, 0]]])), 'morceaux,', int(eclat.sum()), 'triangles')


def tete(j, B):
    """Le maillage en deux, « Head » et « Corps », comme nos autres ennemis : la version simple garde ainsi plus de finesse à la tête.
    Les deux morceaux se partagent les mêmes points ; seuls leurs triangles diffèrent."""
    i = next(k for k, n in enumerate(j['nodes']) if 'mesh' in n and 'skin' in n); n = j['nodes'][i]; m = j['meshes'][n['mesh']]; p = m['primitives'][0]
    sk = j['skins'][n['skin']]; noms = [j['nodes'][x].get('name') for x in sk['joints']]
    J, W = acc(j, B, p['attributes']['JOINTS_0']).astype(int), acc(j, B, p['attributes']['WEIGHTS_0']); dom = J[np.arange(len(J)), W.argmax(1)]
    F = acc(j, B, p['indices']).reshape(-1, 3); h = (np.array(noms)[dom[F]] == 'head').sum(1) >= 2
    if h.sum() < 50 or (~h).sum() < 50: n['name'] = m['name'] = 'Corps'; return
    for nom, garde in (('Corps', ~h), ('Head', h)):
        a = F[garde].ravel().astype('<u4'); o = len(B)
        while o % 4: B.append(0); o += 1
        B += a.tobytes(); j['bufferViews'].append({'buffer': 0, 'byteOffset': o, 'byteLength': a.nbytes, 'target': 34963})
        j['accessors'].append({'bufferView': len(j['bufferViews']) - 1, 'componentType': 5125, 'count': len(a), 'type': 'SCALAR'})
        q = dict(p, indices=len(j['accessors']) - 1)
        if nom == 'Corps': m['primitives'] = [q]; m['name'] = n['name'] = 'Corps'
        else:
            j['meshes'].append({'name': 'Head', 'primitives': [q]}); j['nodes'].append({'name': 'Head', 'mesh': len(j['meshes']) - 1, 'skin': n['skin']})
            pere = next(x for x in j['nodes'] if i in x.get('children', [])) if any(i in x.get('children', []) for x in j['nodes']) else None
            (pere.setdefault('children', []) if pere else j['scenes'][0]['nodes']).append(len(j['nodes']) - 1)
    dire('tête à part :', int(h.sum()), 'triangles')


def qmul(a, b):
    """Produit de deux quaternions (x, y, z, w), comme glTF."""
    x1, y1, z1, w1 = a; x2, y2, z2, w2 = b
    return np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2, w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])


def qaxe(axe, deg):
    axe = np.asarray(axe, float) / np.linalg.norm(axe); a = np.radians(deg) / 2; return np.r_[axe * np.sin(a), np.cos(a)]


def qmat(m):
    """Quaternion (x, y, z, w) d'une matrice de rotation."""
    w = np.sqrt(max(0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2; x = np.sqrt(max(0, 1 + m[0, 0] - m[1, 1] - m[2, 2])) / 2
    y = np.sqrt(max(0, 1 - m[0, 0] + m[1, 1] - m[2, 2])) / 2; z = np.sqrt(max(0, 1 - m[0, 0] - m[1, 1] + m[2, 2])) / 2
    return np.array([np.copysign(x, m[2, 1] - m[1, 2]), np.copysign(y, m[0, 2] - m[2, 0]), np.copysign(z, m[1, 0] - m[0, 1]), w])


def garde(f, duree=4.0, angle=1.2, poses=None):
    """« Garde » : la pose de l'auteur, qui respire à peine (le buste penche de 1,2° et revient en 4 s).
    Pour une figure immobile : l'arme reste dans la main où l'auteur l'a mise. « poses » de la fiche : {"upperarm.l": [[x, y, z], degrés], …},
    une rotation autour d'un axe du monde (x vers sa gauche, y en haut, z devant), du haut vers le bas du bras, pour cacher une main."""
    j, B = lire(f); N = j['nodes']; nom = {n.get('name'): i for i, n in enumerate(N)}; pere = {c: i for i, n in enumerate(N) for c in n.get('children', [])}
    if any(a['name'] == 'Garde' for a in j.get('animations', [])): return
    B = bytearray(B); t = np.linspace(0, duree, 41)
    def ajoute(a, typ, mm=False):
        while len(B) % 4: B.append(0)
        a = np.asarray(a, '<f4'); j['bufferViews'].append({'buffer': 0, 'byteOffset': len(B), 'byteLength': a.nbytes}); B.extend(a.tobytes())
        d = {'bufferView': len(j['bufferViews']) - 1, 'componentType': 5126, 'count': len(a), 'type': typ}
        if mm: d.update(min=[float(a.min())], max=[float(a.max())])
        j['accessors'].append(d); return len(j['accessors']) - 1
    # La pose de l'auteur est celle où le maillage a été lié (l'inverse de chaque « inverseBindMatrices ») : le repos des nœuds,
    # lui, a les bras écartés pour les gestes de KayKit (« ecart »), et l'arme y sort de la main.
    sk = j['skins'][0]; I = acc(j, B, sk['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    lie = {o: np.linalg.inv(m) for o, m in zip(sk['joints'], I)}
    q = {i: np.array(n.get('rotation', (0, 0, 0, 1)), float) for i, n in enumerate(N)}; tr = {}
    def m4(i): return matrice(N[i])
    def repos(i): return (repos(pere[i]) if i in pere else np.eye(4)) @ m4(i)
    for i in sk['joints']:
        P = lie[pere[i]] if pere.get(i) in lie else (repos(pere[i]) if i in pere else np.eye(4)); L = np.linalg.inv(P) @ lie[i]
        R = L[:3, :3] / np.linalg.norm(L[:3, :3], axis=0); q[i] = qmat(R); tr[i] = L[:3, 3]
    def monde(i): return (monde(pere[i]) if i in pere else np.eye(3)) @ rot(q[i])
    for os_, (axe, deg) in (poses or {}).items():
        i = nom[os_]; Rp = monde(pere[i]) if i in pere else np.eye(3); Rw = rot(qaxe(axe, deg))
        q[i] = qmat(Rp.T @ Rw @ Rp @ rot(q[i]))
    A = {'name': 'Garde', 'channels': [], 'samplers': []}; ti = ajoute(t, 'SCALAR', True)
    souffle = {'chest': 1.0, 'spine': .5}; un = np.array([0., duree], '<f4'); ui = ajoute(un, 'SCALAR', True)
    for i in sk['joints']:
        o = N[i].get('name'); part = souffle.get(o, 0)
        if part: Q, ent = [qmul(q[i], qaxe([1, 0, 0], angle * part * .5 * (1 - np.cos(2 * np.pi * u / duree)))) for u in t], ti
        else: Q, ent = [q[i], q[i]], ui
        A['samplers'].append({'input': ent, 'output': ajoute(Q, 'VEC4'), 'interpolation': 'LINEAR'}); A['channels'].append({'sampler': len(A['samplers']) - 1, 'target': {'node': i, 'path': 'rotation'}})
        A['samplers'].append({'input': ui, 'output': ajoute([tr[i], tr[i]], 'VEC3'), 'interpolation': 'LINEAR'}); A['channels'].append({'sampler': len(A['samplers']) - 1, 'target': {'node': i, 'path': 'translation'}})
    j['animations'].append(A); ecrire(f, j, B); dire('geste Garde : la pose de l\'auteur, qui respire' + (', ' + ', '.join(poses) + ' tournés' if poses else ''))


def loin(f):
    """La version simple vue de loin et qui fait l'ombre (outils/squelettes/loin.py), pour les morceaux qu'il a."""
    garde, sys.argv[:] = sys.argv[:], sys.argv[:1]
    sys.path.insert(0, os.path.join(ICI, '..', 'squelettes')); import loin as L
    sys.argv[:] = garde; L.PARTS['corps'] = 2200   # sans arme à part, le corps prend sa part
    j, o = L.lire(f); L.enlever(j, o); morceaux, k, avant = [], 0, 0
    for nom, voulu in L.PARTS.items():
        try: P, F, U, W = L.corps(j, o, nom)
        except ValueError: continue
        V, G, uv, N, X = L.simplifier(P, F, U, W, voulu, nom == 'corps'); morceaux.append((V, G + k, uv, N, X)); k += len(V); avant += len(F)
    V, G, uv, N, X = (np.concatenate(x) for x in zip(*morceaux)); L.ajouter(j, o, V, G, uv, N, X); L.ecrire(f, j, o); dire('loin :', avant, '->', len(G), 'triangles')


def main():
    a = [x for x in sys.argv[1:] if not x.startswith('--')]
    if len(a) != 1: sys.exit(__doc__)
    fiche = os.path.abspath(a[0]); F = json.load(open(fiche)); nom = os.path.splitext(os.path.basename(fiche))[0]
    T = os.path.join(os.environ.get('CHAINE', '/tmp/chaine'), nom); os.makedirs(T, exist_ok=True); py = sys.executable; dire('dossier de travail', T)
    f = source(F['source'], T); t = triangles(f); voulu = int(F.get('triangles', 20000)); dire('source', os.path.basename(f), t, 'triangles')
    leger = os.path.join(T, 'leger.glb')
    lancer(gltfpack(), '-i', f, '-o', leger, '-noq', '-tw', '-tl', str(F.get('image', 1024)), *(['-si', '%.4f' % (voulu / t)] if t > voulu else []))
    prep, mes = os.path.join(T, 'prep.glb'), os.path.join(T, 'mesures.json')
    lancer(py, os.path.join(ICI, 'chaine_blender.py'), 'preparer', leger, prep, fiche, mes, os.path.join(T, 'os.png'))
    rig = os.path.join(T, 'rig.glb'); lancer(py, os.path.join(BENKEI, 'ossature.py'), '--', prep, rig, mes)
    gestes = os.path.join(T, 'gestes.glb'); lancer(py, os.path.join(BENKEI, 'transposer.py'), rig, gestes, kaykit(T), *GESTES, *(['ecart=%s' % F['ecart']] if 'ecart' in F else []))
    sortie = os.path.join(T, nom + '.glb'); finir(gestes, sortie, mes, fiche); garde(sortie, poses=F.get('garde')); loin(sortie)
    if F.get('sortie'): d = os.path.join(DEPOT, F['sortie']); os.makedirs(os.path.dirname(d), exist_ok=True); shutil.copy(sortie, d); dire('posé dans le dépôt :', F['sortie'])
    if '--photo' in sys.argv:
        lancer(py, os.path.join(ICI, 'chaine_blender.py'), 'photo', sortie, os.path.join(T, 'gestes.jpg'), 'Idle@0.5', 'Running_A@0.3', '1H_Melee_Attack_Chop@0.45', 'Death_A@3')


if __name__ == '__main__':
    main()
