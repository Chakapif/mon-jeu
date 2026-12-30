#!/usr/bin/env python3
"""chaine.py fiche.json [--photo] : un chevalier trouvé, debout, sans os ni gestes, devient un personnage du jeu. Une seule chaîne pour tous.
   python3 outils/chevaliers/chaine.py outils/chevaliers/fiches/<nom>.json --photo
1. gltfpack : environ 20 000 triangles (« triangles »), images à 1024 (« image »).
2. chaine_blender.py preparer : un seul maillage, face à +Z (« tour » s'il regarde ailleurs), pieds à zéro, à sa hauteur (« hauteur », m) ;
   ses articulations devinées, puis corrigées par « articulations » de la fiche. Regarde la planche os.png avant d'aller plus loin.
3. outils/benkei/ossature.py : les os de nos humains (noms KayKit : hips, chest, upperarm.l…) et le poids de chaque point.
4. outils/benkei/transposer.py : les gestes de nos ennemis (GESTES), recalculés sur ses longueurs ; morts posées au sol.
5. Les prises « handslot.l/r », que le jeu cherche par leur nom, et le squelette nommé « Rig » comme les autres ennemis.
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
    j, B = lire(entree); N = j['nodes']; pere = {c: i for i, n in enumerate(N) for c in n.get('children', [])}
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
    F = json.load(open(fiche)); j['asset']['generator'] = 'outils/chevaliers/chaine.py'
    j['asset']['copyright'] = '%s, %s (%s)' % (F.get('auteur', '?'), F.get('licence', '?'), F.get('lien', '?'))
    ecrire(sortie, j, B); dire('FINI', sortie, os.path.getsize(sortie) // 1024, 'Ko,', triangles(sortie), 'triangles,', len(j.get('animations', [])), 'gestes')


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
    sortie = os.path.join(T, nom + '.glb'); finir(gestes, sortie, mes, fiche)
    if F.get('sortie'): d = os.path.join(DEPOT, F['sortie']); os.makedirs(os.path.dirname(d), exist_ok=True); shutil.copy(sortie, d); dire('posé dans le dépôt :', F['sortie'])
    if '--photo' in sys.argv:
        lancer(py, os.path.join(ICI, 'chaine_blender.py'), 'photo', sortie, os.path.join(T, 'gestes.jpg'), 'Idle@0.5', 'Running_A@0.3', '1H_Melee_Attack_Chop@0.45', 'Death_A@3')


if __name__ == '__main__':
    main()
