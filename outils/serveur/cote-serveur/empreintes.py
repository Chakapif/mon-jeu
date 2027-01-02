"""empreintes.py : ne pas rejouer un test vert quand rien de ce qu'il lit n'a changé. Utilisé par jeu.py (preparer, finir).

Ce qu'un test lit, c'est ce qu'il a vraiment ouvert la dernière fois qu'il a fini vert : jeu-test le fait noter par
lectures.py (inotify) dans /tmp/lus.json, fichiers et dossiers. L'empreinte d'une version, pour ce test : la version
de Godot, puis l'objet git de chaque fichier lu (ou « absent »), puis la liste des noms de chaque dossier ouvert.
Même empreinte qu'un vert déjà vu : le test lirait les mêmes octets, il n'est pas rejoué, et sa sortie le dit.
Dans le doute, on rejoue : liste incomplète, test jamais vu vert, version qui ne vient pas tout droit de git, lot de
l'intégrateur (--priorite), passe complète (--tous), premier lancement, mise au point.
Ce que Godot n'ouvre pas mais qui compte aussi :
  - la source d'un fichier importé : Godot lit « x.glb.import » et l'image importée, pas « x.glb » ; pour chaque
    « x.import » lu, « x » entre dans l'empreinte ;
  - la façon de juger : chaque petit fichier de bin/dans-cage (jeu-test, lectures.py, une liste d'erreurs permises…)
    et, dans le dépôt, tout fichier dont le nom parle d'erreurs permises ;
  - ce dont le test demande seulement l'existence (file_exists, ResourceLoader.exists, DirAccess.dir_exists) : rien
    n'est ouvert, inotify ne voit rien. Chaque chemin « res://… » écrit dans un fichier lu (scripts, scènes, données)
    entre dans l'empreinte par sa partie fixe (avant le premier « % », ou la fin de la chaîne : « "res://d/" + carte »,
    « "res://d/%s.json" % nom », « D := "res://d" » puis path_join) : un fichier qui existe, son objet git ; sinon
    le dossier (ou le plus proche qui existe), avec les noms de tout ce qu'il contient, sous-dossiers compris. Un
    fichier ajouté plus tard sous un de ces chemins fait rejouer le test. Un « "res://" » seul : tout le dépôt. Un test sur vingt est rejoué
quand même ; s'il rougit alors que l'empreinte le disait vert, elle a menti : le test n'est plus jamais sauté
(fichier « ment »), et le journal le dit.
"""
import os, re, json, time, bisect, random, hashlib, subprocess

DOSSIER = 'file/empreintes'
CONTROLE = 20          # un test sur vingt rejoué quand même
GARDES = 30            # empreintes vertes gardées par test
GODOTS = ('bin/dans-cage/Godot_v4.8-stable_linux.x86_64', 'outils/godot/Godot_v4.8-stable_linux.x86_64')
JUGE = 'bin/dans-cage'           # jeu-test et ce qui l'accompagne : la façon de dire vert ou rouge
JUGE_TAILLE = 1 << 20            # les gros fichiers de ce dossier sont des programmes (Godot, Blender) : à part
PERMISES = re.compile(r'erreurs?[_-]?permises?', re.I)
TEXTES = ('.gd', '.tscn', '.tres', '.json', '.cfg', '.godot', '.txt', '.import', '.gdshader', '.csv')
CHEMIN = re.compile(rb'res://([^"\'\s<>()\[\]{},;:]*)')


def version_godot():
    """La version de Godot installée : sa taille et sa date. Une autre installation change toutes les empreintes."""
    for g in GODOTS:
        try: s = os.stat(g); return f'{s.st_size}-{int(s.st_mtime)}'
        except OSError: pass
    return None


def version_juge():
    """Le contenu de chaque petit fichier de bin/dans-cage : jeu-test changé, tous les verts d'avant sont à refaire."""
    h = hashlib.sha256()
    try: noms = sorted(os.listdir(JUGE))
    except OSError: return 'absent'
    for n in noms:
        p = os.path.join(JUGE, n)
        try:
            if not os.path.isfile(p) or os.path.getsize(p) > JUGE_TAILLE: continue
            with open(p, 'rb') as f: h.update(n.encode() + b'\0' + hashlib.sha256(f.read()).digest())
        except OSError: h.update(n.encode() + b'\0illisible')
    return h.hexdigest()


def existences(G, c, fichiers):
    """La partie fixe de chaque chemin « res://… » écrit dans les fichiers lus (sans res://, coupée au premier %), triée."""
    T = [f for f in fichiers if f.endswith(TEXTES)]
    if not T: return []
    o = subprocess.run(G + ['cat-file', '--batch'], input=''.join(f'{c}:{f}\n' for f in T).encode(), capture_output=True).stdout
    E = set(); i = 0
    while i < len(o):
        j = o.index(b'\n', i); tete = o[i:j].split()
        if len(tete) < 3: i = j + 1; continue   # « … missing »
        n = int(tete[2]); E.update(m.decode('utf-8', 'replace').split('%')[0] for m in CHEMIN.findall(o[j + 1:j + 1 + n])); i = j + 2 + n
    return sorted(E)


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
        _ARBRES.clear(); _ARBRES[c] = (B, D); _ARBRES['tries'] = sorted(B); _ARBRES['sous'] = {}
    return _ARBRES[c]


def _sous(dossier):
    """Les noms de tout ce qui est sous ce dossier (sous-dossiers compris), en une empreinte ; '' : tout le dépôt."""
    S = _ARBRES['tries']; C = _ARBRES['sous']
    if dossier not in C:
        a = dossier + '/' if dossier else ''
        C[dossier] = hashlib.sha256('\n'.join(S[bisect.bisect_left(S, a):bisect.bisect_left(S, a + '\U0010ffff')]).encode()).hexdigest()
    return C[dossier]


def _chemin(e, B, D):
    """Une partie fixe de chemin : l'objet git du fichier qui existe ; sinon tout ce qui est sous son dossier."""
    p = e.rstrip('/')
    if not e.endswith('/') and p in B and p not in D: return f'fichier {B[p]}'
    d = p if (p in D or p == '') else os.path.dirname(p)
    while d and d not in D: d = os.path.dirname(d)
    return f'sous {d or "."} {_sous(d)}'


def calculer(G, c, lus, godot, juge=None):
    B, D = _arbre(G, c); h = hashlib.sha256(f'empreinte 3\ngodot {godot}\njuge {juge or version_juge()}\n'.encode())
    for f in sorted(p for p in B if PERMISES.search(os.path.basename(p)) and p not in D): h.update(f'p {f} {B[f]}\n'.encode())
    for f in lus['fichiers']:
        h.update(f'f {f} {B.get(f, "absent")}\n'.encode())
        if f.endswith('.import'): h.update(f's {f[:-7]} {B.get(f[:-7], "absent")}\n'.encode())
    for d in lus['dossiers']: h.update(f'd {d} {"/".join(sorted(D.get(d, ["absent"])))}\n'.encode())
    for e in lus.get('existe', []): h.update(f'e {e} {_chemin(e, B, D)}\n'.encode())
    return h.hexdigest()


def deja_vert(G, c, test, q):
    """(empreinte, vert déjà vu ou None, rejoué pour contrôle) ; (None, None, False) si on ne peut pas savoir.
    Chaque vert est rangé avec la liste de ce que CE lancement-là a lu : on compare la version neuve sur cette liste."""
    if q.get('priorite') or q.get('tous') or q.get('premiere') or q.get('mise_au_point') or q.get('rejouer_tout'): return None, None, False
    g = version_godot(); f = _fiche(test); j = version_juge()
    if not g or f.get('ment') or not f.get('listes'): return None, None, False
    for k, lus in f['listes'].items():
        e = calculer(G, c, lus, g, j); v = f.get('verts', {}).get(e)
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
    try: ex = existences(G, c, lus['fichiers'])
    except (OSError, ValueError): return   # dans le doute, ce vert ne servira pas
    lus = dict(fichiers=lus['fichiers'], dossiers=lus.get('dossiers', []), existe=ex)
    k = hashlib.sha256(json.dumps(lus, sort_keys=True).encode()).hexdigest()[:16]
    f = _fiche(test); L = f.setdefault('listes', {}); L[k] = lus; V = f.setdefault('verts', {})
    V[calculer(G, c, lus, g)] = dict(id=d['id'], commit=c, quand=int(time.time()), liste=k)
    for e in sorted(V, key=lambda e: V[e]['quand'])[:-GARDES]: del V[e]
    for x in [x for x in L if x not in {v['liste'] for v in V.values()}]: del L[x]
    _ecrire(test, f)
