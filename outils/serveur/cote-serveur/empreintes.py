"""empreintes.py : ne pas rejouer un test vert quand rien de ce qu'il lit n'a changé. Utilisé par jeu.py (preparer, finir).

Ce qu'un test lit, c'est ce qu'il a vraiment ouvert la dernière fois qu'il a fini vert : jeu-test le fait noter par
lectures.py (inotify) dans /tmp/lus.json, fichiers et dossiers. L'empreinte d'une version, pour ce test : la version
de Godot, puis l'objet git de chaque fichier lu (ou « absent »), puis la liste des noms de chaque dossier ouvert.
Même empreinte qu'un vert déjà vu : le test lirait les mêmes octets, il n'est pas rejoué, et sa sortie le dit.
Dans le doute, on rejoue : liste incomplète, test jamais vu vert, version qui ne vient pas tout droit de git, lot de
l'intégrateur (--priorite), passe complète (--tous), premier lancement, mise au point. Un test sur vingt est rejoué
quand même ; s'il rougit alors que l'empreinte le disait vert, elle a menti : le test n'est plus jamais sauté
(fichier « ment »), et le journal le dit.
"""
import os, json, time, random, hashlib, subprocess

DOSSIER = 'file/empreintes'
CONTROLE = 20          # un test sur vingt rejoué quand même
GARDES = 30            # empreintes vertes gardées par test
GODOT = 'outils/godot/Godot_v4.8-stable_linux.x86_64'


def version_godot():
    """La version de Godot installée : sa taille et sa date. Une autre installation change toutes les empreintes."""
    try: s = os.stat(GODOT); return f'{s.st_size}-{int(s.st_mtime)}'
    except OSError: return None


def _fiche(test):
    try:
        with open(f'{DOSSIER}/{test}.json') as f: return json.load(f)
    except (OSError, ValueError): return {}


def _ecrire(test, f):
    os.makedirs(DOSSIER, exist_ok=True); p = f'{DOSSIER}/{test}.json'
    with open(p + '.tmp', 'w') as x: json.dump(f, x)
    os.replace(p + '.tmp', p)


_ARBRES = {}
def _arbre(G, c):
    if c not in _ARBRES:
        o = subprocess.run(G + ['ls-tree', '-r', '-t', '-z', c], capture_output=True).stdout; B = {}; D = {}
        for l in o.split(b'\0'):
            if not l: continue
            m, p = l.split(b'\t', 1); p = p.decode('utf-8', 'replace'); B[p] = m.split()[2].decode()
            D.setdefault(os.path.dirname(p) or '.', []).append(os.path.basename(p))
        _ARBRES.clear(); _ARBRES[c] = (B, D)
    return _ARBRES[c]


def calculer(G, c, lus, godot):
    B, D = _arbre(G, c); h = hashlib.sha256(f'empreinte 1\ngodot {godot}\n'.encode())
    for f in lus['fichiers']: h.update(f'f {f} {B.get(f, "absent")}\n'.encode())
    for d in lus['dossiers']: h.update(f'd {d} {"/".join(sorted(D.get(d, ["absent"])))}\n'.encode())
    return h.hexdigest()


def deja_vert(G, c, test, q):
    """(empreinte, vert déjà vu ou None, rejoué pour contrôle) ; (None, None, False) si on ne peut pas savoir.
    Chaque vert est rangé avec la liste de ce que CE lancement-là a lu : on compare la version neuve sur cette liste."""
    if q.get('priorite') or q.get('tous') or q.get('premiere') or q.get('mise_au_point') or q.get('rejouer_tout'): return None, None, False
    g = version_godot(); f = _fiche(test)
    if not g or f.get('ment') or not f.get('listes'): return None, None, False
    for k, lus in f['listes'].items():
        e = calculer(G, c, lus, g); v = f.get('verts', {}).get(e)
        if v and v.get('liste') == k:
            if random.randrange(CONTROLE) == 0: return e, None, True
            return e, v, False
    return None, None, False


def apres(G, test, d, code, T, noter):
    """À la fin d'un test : un vert retient ce qu'il a lu ; un contrôle rouge dit que l'empreinte a menti."""
    c = d.get('git_commit'); g = version_godot()
    if not c or not g: return
    if d.get('controle_empreinte') and code not in (0, 75, 76, 124, 130, 137, 143):
        f = _fiche(test); f.update(ment=dict(id=d['id'], commit=c, quand=int(time.time())), verts={}, listes={}); _ecrire(test, f)
        noter('EMPREINTE MENT', d['proprietaire'], test, f'rouge (code {code}) alors que rien de ce qu\'il lit n\'avait changé : il ne sera plus sauté', d['id'])
        return
    if code != 0: return
    try:
        with open(T + '/tmp/lus.json') as x: lus = json.load(x)
    except (OSError, ValueError): return
    if not lus.get('complet') or not lus.get('fichiers'): return
    lus = dict(fichiers=lus['fichiers'], dossiers=lus.get('dossiers', []))
    k = hashlib.sha256(json.dumps(lus, sort_keys=True).encode()).hexdigest()[:16]
    f = _fiche(test); L = f.setdefault('listes', {}); L[k] = lus; V = f.setdefault('verts', {})
    V[calculer(G, c, lus, g)] = dict(id=d['id'], commit=c, quand=int(time.time()), liste=k)
    for e in sorted(V, key=lambda e: V[e]['quand'])[:-GARDES]: del V[e]
    for x in [x for x in L if x not in {v['liste'] for v in V.values()}]: del L[x]
    _ecrire(test, f)
