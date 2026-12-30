#!/usr/bin/env python3
"""empreinte.py : ce qu'un test lit, d'après le dépôt git, et une empreinte de tout cela.

  python3 outils/tests_groupes/empreinte.py [--commit X] [--godot "4.8.stable"] test_a test_b   une empreinte par test
  python3 outils/tests_groupes/empreinte.py [--commit X] --lit test_a                       les fichiers que lit test_a
  python3 outils/tests_groupes/empreinte.py [--commit X] --touches fichier…                 les tests qui lisent ces fichiers

Lu sans rien lancer, dans git (aucune copie de travail) : chaque fichier texte du projet (.gd, .tscn, .tres, .json, .gltf,
nuanceurs, project.godot…) est relu pour ses chemins « res:// » et les « class_name » qu'il nomme. On suit tout, de proche en
proche, depuis le test, project.godot et les singletons. Un chemin écrit en morceaux (« res://scripts/debug_%s.gd »,
« "res://scenes/" + nom ») compte pour TOUS les fichiers qui commencent par sa partie fixe : dans le doute, le test lit plus.
Chaque fichier lu emmène son « .import » et son « .uid ». L'empreinte : la version de Godot, puis le contenu (l'objet git)
de chaque fichier lu. Même empreinte : le test lit exactement les mêmes octets.
"""
import os, re, sys, json, hashlib, subprocess

TEXTE = re.compile(r'\.(gd|tscn|tres|json|gltf|gdshader|gdshaderinc|cfg|godot|import|txt|csv)$')
RES = re.compile(rb'res://[^"\'\s\[\]{},;]*')
# « res:// » seul, quand le code ne fait que le comparer ou l'ôter d'un chemin : pas une lecture
COMPARE = re.compile(rb'(begins_with|trim_prefix|replace|contains|find|ends_with|is_valid_filename)\(\s*"res://"\s*[,)]|"res://"\s+(in|not in)\b|"res://"\s*[=!]=|[=!]=\s*"res://"')
CLASSE = re.compile(rb'^\s*class_name\s+(\w+)', re.M)
URI = re.compile(rb'"uri"\s*:\s*"([^"]+)"')
RELATIF = re.compile(rb'(?:preload|load)\(\s*"([^":]+\.(?:gd|tscn|tres|json|gdshader|gdshaderinc|png|glb|gltf))"')
INCLUS = re.compile(rb'#include\s+"([^":]+)"')   # un morceau de shader, à côté de celui qui l'inclut
VERSION_MOTEUR = 1   # à monter si la façon de calculer change : toutes les empreintes changent alors


class Arbre:
    def __init__(s, commit='HEAD', git=('git',), cwd=None):
        s.git = list(git); s.cwd = cwd
        s.commit = s._git('rev-parse', commit + '^{commit}').decode().strip()
        s.blobs = {}
        for l in s._git('ls-tree', '-r', '-z', s.commit).split(b'\0'):
            if not l: continue
            meta, p = l.split(b'\t', 1); m = meta.split()
            if m[1] == b'blob': s.blobs[p.decode('utf-8', 'replace')] = m[2].decode()
        s.chemins = sorted(s.blobs)
        s._textes = None; s._directes = {}; s._lus = {}

    def _git(s, *a, entree=None):
        r = subprocess.run(s.git + list(a), input=entree, capture_output=True, cwd=s.cwd)
        if r.returncode: raise RuntimeError('git ' + ' '.join(a[:2]) + ' : ' + r.stderr.decode()[-200:])
        return r.stdout

    def textes(s):
        if s._textes is None:
            L = [p for p in s.chemins if TEXTE.search(p)]; s._textes = {}
            o = s._git('cat-file', '--batch', entree=''.join(f'{s.blobs[p]}\n' for p in L).encode()); k = 0
            for p in L:
                f = o.index(b'\n', k); t = o[k:f].split(); k = f + 1
                if t[1] == b'missing': s._textes[p] = b''; continue
                n = int(t[2]); s._textes[p] = o[k:k + n]; k += n + 1
            s.classes = {}
            for p, b in s._textes.items():
                if p.endswith('.gd'):
                    for m in CLASSE.finditer(b): s.classes[m[1]] = p
            s._re_classes = re.compile(rb'\b(' + b'|'.join(re.escape(c) for c in sorted(s.classes, key=len, reverse=True)) + rb')\b') if s.classes else None
        return s._textes

    def prefixe(s, p):
        """Les fichiers dont le chemin commence par p (p lui-même compris)."""
        import bisect
        i = bisect.bisect_left(s.chemins, p); L = []
        while i < len(s.chemins) and s.chemins[i].startswith(p): L.append(s.chemins[i]); i += 1
        return L

    def directes(s, p):
        if p in s._directes: return s._directes[p]
        T = s.textes(); b = T.get(p, b''); D = set()
        if p == 'project.godot': b = re.sub(rb'(?m)^run/main_scene=.*$', b'', b)   # --script : la scène de départ n'est pas chargée
        b = COMPARE.sub(b'', b)
        for m in RES.finditer(b):
            c = m[0].decode('utf-8', 'replace')[6:]
            c = re.split(r'%|\{|\$', c)[0]   # un chemin écrit en morceaux : sa partie fixe
            if c in s.blobs: D.add(c)
            else: D.update(s.prefixe(c))
        d = os.path.dirname(p)
        for m in list(RELATIF.finditer(b)) + list(INCLUS.finditer(b)) + (list(URI.finditer(b)) if p.endswith('.gltf') else []):
            c = os.path.normpath(os.path.join(d, m[1].decode('utf-8', 'replace')))
            if c in s.blobs: D.add(c)
        if p.endswith('.gd') and s._re_classes:
            for m in s._re_classes.finditer(b): D.add(s.classes[m[1]])
        for x in list(D) + [p]:
            for suite in ('.import', '.uid'):
                if x + suite in s.blobs: D.add(x + suite)
        D.discard(p); s._directes[p] = D
        return D

    def racines(s):
        """Ce que tout Godot lit en démarrant ce projet : project.godot et ce qu'il nomme (singletons, thème, bus…)."""
        return {'project.godot'} | s.directes('project.godot') if 'project.godot' in s.blobs else set()

    def lit(s, test, avec=()):
        cle = (test, tuple(avec))
        if cle in s._lus: return s._lus[cle]
        vu = set(); a_voir = [test, *s.racines(), *avec]
        while a_voir:
            p = a_voir.pop()
            if p in vu or p not in s.blobs: continue
            vu.add(p); a_voir.extend(s.directes(p) - vu)
        s._lus[cle] = vu
        return vu

    def empreinte(s, test, godot='', avec=()):
        h = hashlib.sha256(f'empreinte {VERSION_MOTEUR}\ngodot {godot}\ntest {test}\n'.encode())
        for p in sorted(s.lit(test, avec)): h.update(f'{p} {s.blobs[p]}\n'.encode())
        return h.hexdigest()

    def tests(s):
        return [p for p in s.chemins if re.search(r'(^|/)test_\w+\.gd$', p)]

    def touches(s, fichiers, tests=None):
        """Les tests qui lisent au moins un de ces fichiers, dans cette version. Un fichier supprimé se cherche dans la version
        d'avant (là où il existait encore)."""
        F = set(fichiers)
        return [t for t in tests or s.tests() if F & s.lit(t)]


def trouver(a, nom):
    n = os.path.basename(nom).removesuffix('.gd') + '.gd'
    return nom if nom in a.blobs else next((p for p in a.chemins if os.path.basename(p) == n), None)


def main(argv):
    commit = 'HEAD'; godot = ''; mode = 'empreinte'; L = []
    while argv:
        x = argv.pop(0)
        if x == '--commit': commit = argv.pop(0)
        elif x == '--godot': godot = argv.pop(0)
        elif x in ('--lit', '--touches'): mode = x[2:]
        elif x in ('-h', '--help'): print(__doc__); return 0
        else: L.append(x)
    a = Arbre(commit)
    if mode == 'touches':
        for t in a.touches(L): print(t)
        return 0
    for n in L:
        t = trouver(a, n)
        if not t: print('introuvable :', n, file=sys.stderr); return 2
        if mode == 'lit': print('\n'.join(sorted(a.lit(t))))
        else: print(a.empreinte(t, godot), t, len(a.lit(t)), 'fichiers')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
