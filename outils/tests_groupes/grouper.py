#!/usr/bin/env python3
"""grouper.py : plusieurs tests courts dans un seul Godot, avec les mêmes preuves qu'un test lancé seul.

  python3 outils/tests_groupes/grouper.py test_a test_b scripts/test_c.gd …
  python3 outils/tests_groupes/grouper.py --liste outils/tests_groupes/liste.txt
  options : --paralleles N (Godot à la fois, FILS sinon, 4 au plus)   --par-groupe 15 (tests par Godot)
            --sortie dossier (resultats-groupes)   --delai 300 (s sans fin d'un test en groupe : bloqué)
            --delai-seul 900   --seul-aussi (preuve : chaque test joué aussi seul, et les deux comparés)
            --branches fichier.json ({"scripts/x.gd": ["chantier-y", …]} : qui a touché le fichier de l'erreur)
            --tous-seuls (aucun groupe : la référence, pour mesurer)

Un test est vert comme pour jeu-test (outils/serveur/cote-serveur/dans-cage/jeu-test) : code 0 et aucune ligne
« SCRIPT ERROR: » ni « Invalid call » dans son journal. En groupe, son journal est la part de la sortie entre sa
marque de début et celle du test suivant (son retour à zéro compris). Tout ce qui n'est pas vert en groupe (rouge,
panne de Godot, blocage, erreur pendant le retour à zéro) est rejoué SEUL, exactement comme jeu-test, et c'est ce
résultat-là qui compte. Les tests qui n'avaient pas encore commencé quand Godot est tombé repartent dans un autre Godot.

Sortie : <sortie>/resume.txt, une ligne par test, les rouges en haut ; <sortie>/journaux/<test>.log (sa part du
groupe) et <test>.seul.log (s'il a été rejoué seul) ; <sortie>/journaux/brut-<n>.log.gz, la sortie complète de chaque Godot.
Code de sortie : 0 tout vert, 1 au moins un rouge, 2 demande illisible.
"""
import os, re, sys, gzip, json, time, queue, shutil, signal, tempfile, threading, subprocess, resource

RACINE = os.getcwd()
LANCEUR = 'res://outils/tests_groupes/lanceur.gd'
ERREUR = re.compile(r'SCRIPT ERROR:|Invalid call')
ROUGE_TEXTE = re.compile(r'SCRIPT ERROR:|Invalid call|\[(ECHEC|ÉCHEC)\]|\bECHEC\b|\bÉCHEC\b')
LIEU = re.compile(r'(res://[^\s:()\'"]+\.(?:gd|tscn|tres|gdshader)):(\d+)')
FPS = re.compile(r'^##.*godot .*--fixed-fps +([0-9]+)', re.M)
MARQUE = re.compile(r'^@@GROUPE (DEBUT|FIN|PRET|NOTE|TOUT FINI)\s*(.*)$')
VERROU = threading.Lock()


def non(m):
    print('grouper :', m, file=sys.stderr); sys.exit(2)


def godot():
    g = os.environ.get('GODOT_BIN') or shutil.which('godot')
    return g or non('aucun Godot : mets GODOT_BIN=/chemin/vers/godot')


INDEX = {}
def trouver(nom):
    """test_x, test_x.gd ou chemin/test_x.gd -> chemin relatif à la racine du projet."""
    if os.path.isfile(nom): return os.path.relpath(nom, RACINE)
    if not INDEX:
        for d, ds, fs in os.walk(RACINE):
            ds[:] = [x for x in ds if not x.startswith('.')]
            for f in fs:
                if f.endswith('.gd'): INDEX.setdefault(f, os.path.relpath(os.path.join(d, f), RACINE))
    return INDEX.get(os.path.basename(nom).removesuffix('.gd') + '.gd') or non('test introuvable : ' + nom)


def fps(src):
    m = FPS.search(src); return m[1] if m else ''


def groupable(src):
    """Le lanceur sait jouer un test qui descend directement de SceneTree et ne finit pas par le retour de _process."""
    if not re.search(r'(?m)^extends\s+SceneTree\b', src): return False, 'ne descend pas directement de SceneTree'
    if re.search(r'(?m)^func\s+_(physics_)?process\s*\(', src): return False, 'finit peut-être par le retour de _process'
    if re.search(r'(?m)^func\s+_init\s*\(', src): return False, 'agit dans _init, avant les singletons quand il est seul'
    if re.search(r'get_main_loop\(\)\s*\.\s*quit|get_tree\(\)\s*\.\s*quit', src): return False, 'arrête Godot par un autre chemin que quit()'
    return True, ''


def lire_liste(p):
    return [l.split('#')[0].strip() for l in open(p, encoding='utf-8') if l.split('#')[0].strip()]


class Passage:
    def __init__(s, o):
        s.o = o; s.r = {}; s.journaux = os.path.join(o.sortie, 'journaux'); os.makedirs(s.journaux, exist_ok=True)
        s.file = queue.Queue(); s.en_cours = 0; s.n_godot = 0; s.n_groupes = 0; s.fin = threading.Event()

    # ---------- un Godot ----------
    def godot(s, args, env_en_plus, journal_brut, delai, suivre=None):
        """Lance Godot, rend (code, [(t, ligne)…], raison) ; suivre(t, ligne) peut demander l'arrêt en rendant une raison."""
        with tempfile.TemporaryDirectory(prefix='donnees-') as d:
            env = dict(os.environ, XDG_DATA_HOME=d, **env_en_plus); env.pop('GODOT_DUREE_MAX', None)
            with VERROU: s.n_godot += 1
            p = subprocess.Popen([godot(), '--headless', *args], cwd=RACINE, env=env, stdin=subprocess.DEVNULL,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
            q = queue.Queue()
            def lire():
                for b in iter(p.stdout.readline, b''): q.put((time.time(), b.decode('utf-8', 'replace').rstrip('\n')))
                q.put(None)
            threading.Thread(target=lire, daemon=True).start()
            lignes = []; raison = None; t0 = time.time(); limite = t0 + delai
            while True:
                try: x = q.get(timeout=1)
                except queue.Empty: x = 0
                if x is None: break
                if x:
                    lignes.append(x)
                    if suivre:
                        r = suivre(*x)
                        if r == 'relance': limite = time.time() + delai
                        elif r: raison = r
                if not raison and time.time() > limite: raison = 'bloqué'
                if raison:
                    try: os.killpg(p.pid, signal.SIGKILL)
                    except ProcessLookupError: pass
                    break
            try: c = p.wait(30)
            except subprocess.TimeoutExpired: os.killpg(p.pid, signal.SIGKILL); c = p.wait()
            if journal_brut:
                with gzip.open(journal_brut, 'wt', encoding='utf-8') as f: f.write('\n'.join(l for _, l in lignes) + '\n')
            return c, lignes, raison

    def seul(s, t):
        """Exactement jeu-test : code de Godot, 99 s'il finit à 0 avec des erreurs de script, 124 bloqué."""
        src = open(os.path.join(RACINE, t), encoding='utf-8', errors='replace').read(); f = fps(src)
        n = os.path.basename(t)[:-3]; t0 = time.time()
        c, lignes, raison = s.godot([*(['--fixed-fps', f] if f else []), '--path', '.', '--script', 'res://' + t], {},
                                    None, s.o.delai_seul)
        texte = [l for _, l in lignes]
        if raison == 'bloqué': c = 124; texte.append(f'grouper : arrêté, aucune fin après {s.o.delai_seul} s')
        e = sum(bool(ERREUR.search(l)) for l in texte)
        if c == 0 and e: texte.append(f'jeu-test : {e} erreur(s) de script'); c = 99
        open(os.path.join(s.journaux, n + '.seul.log'), 'w', encoding='utf-8').write('\n'.join(texte) + '\n')
        return dict(code=c, erreurs=e, duree=time.time() - t0, texte=texte)

    def groupe(s, tests, f):
        """Un Godot pour plusieurs tests : rend {test: résultat} pour ceux qui ont commencé, et ceux à relancer."""
        with VERROU: s.n_groupes += 1; k = s.n_groupes
        liste = tempfile.NamedTemporaryFile('w', suffix='.txt', delete=False)
        liste.write('\n'.join('res://' + t for t in tests) + '\n'); liste.close()
        etat = dict(courant=None, debut=0, morceaux={}, fins={}, debuts={}, notes=[], tout_fini=False)
        def suivre(t, l):
            m = MARQUE.match(l)
            if not m:
                if etat['courant']: etat['morceaux'][etat['courant']].append(l)
                return None
            quoi, reste = m[1], m[2]
            if quoi == 'DEBUT':
                c = reste.removeprefix('res://'); etat.update(courant=c); etat['debuts'][c] = t; etat['morceaux'][c] = [l]
                return 'relance'
            if quoi == 'FIN':
                x = reste.split(' ', 2); c = x[0].removeprefix('res://'); etat['fins'][c] = (int(x[1]), t)
                if etat['courant']: etat['morceaux'][etat['courant']].append(l)
                return 'relance'
            if etat['courant']: etat['morceaux'][etat['courant']].append(l)
            if quoi == 'NOTE': etat['notes'].append(reste)
            if quoi == 'TOUT FINI': etat['tout_fini'] = True
            return None
        try:
            c, lignes, raison = s.godot([*(['--fixed-fps', f] if f else []), '--path', '.', '--script', LANCEUR],
                                        {'TESTS_GROUPES': liste.name}, os.path.join(s.journaux, f'brut-{k}.log.gz'), s.o.delai, suivre)
        finally: os.unlink(liste.name)
        res = {}; commences = [t for t in tests if t in etat['debuts']]
        for i, t in enumerate(commences):
            n = os.path.basename(t)[:-3]; texte = etat['morceaux'][t]; fin = etat['fins'].get(t)
            suivant = etat['debuts'].get(commences[i + 1]) if i + 1 < len(commences) else (lignes[-1][0] if lignes else time.time())
            if fin: code, pourquoi = fin[0], ''
            elif raison == 'bloqué': code, pourquoi = 124, f'bloqué en groupe : aucune fin après {s.o.delai} s'
            else: code, pourquoi = (c if c else 1), f'Godot est tombé pendant ce test (code {c})'
            # Godot tombé, bloqué ou sorti en erreur après la fin de ce test (retour à zéro, sortie) : il est rejoué seul
            if fin and t == commences[-1] and (not etat['tout_fini'] or c != 0):
                code = fin[0] or 1
                pourquoi = 'bloqué pendant le retour à zéro qui suit ce test' if raison == 'bloqué' else f'Godot est tombé ou sorti en erreur (code {c}) après la fin de ce test'
            if pourquoi: texte = texte + ['grouper : ' + pourquoi]
            e = sum(bool(ERREUR.search(l)) for l in texte)
            open(os.path.join(s.journaux, n + '.log'), 'w', encoding='utf-8').write('\n'.join(texte) + '\n')
            res[t] = dict(code=code, erreurs=e, duree=max(0, suivant - etat['debuts'][t]), texte=texte, pourquoi=pourquoi)
        reste = [t for t in tests if t not in etat['debuts']]
        return res, reste, etat['notes']

    # ---------- la file ----------
    def travailler(s):
        while True:
            j = s.file.get()
            if j is None: return
            try: s.faire(*j)
            except Exception as e:   # une erreur de l'outil : les tests de ce travail sont joués seuls
                print('grouper : erreur de l\'outil,', repr(e), file=sys.stderr, flush=True)
                if j[0] != 'seul':
                    for t in j[1]: s.ajouter('seul', [t], None)
            finally:
                with VERROU:
                    s.en_cours -= 1
                    if s.en_cours == 0: s.fin.set()

    def ajouter(s, genre, tests, f):
        with VERROU: s.en_cours += 1
        s.file.put((genre, tests, f))

    def faire(s, genre, tests, f):
        if genre == 'seul':
            t = tests[0]; x = s.seul(t)
            with VERROU:
                r = s.r.setdefault(t, {}); r['seul'] = x
            s.annoncer(t)
            return
        res, reste, notes = s.groupe(tests, f)
        for n in notes: print('grouper : note du groupe :', n, flush=True)
        for t, x in res.items():
            with VERROU: s.r.setdefault(t, {})['groupe'] = x
            if x['code'] or x['erreurs'] or s.o.seul_aussi: s.ajouter('seul', [t], None)
            else: s.annoncer(t)
        if reste:
            if res: s.ajouter('groupe', reste, f)
            else:   # Godot n'a pas su commencer un seul test : chacun seul
                for t in reste: s.ajouter('seul', [t], None)

    def annoncer(s, t):
        v = s.verdict(t); print(s.ligne(t, v), flush=True)

    # ---------- le résultat ----------
    def verdict(s, t):
        r = s.r.get(t, {}); g, x = r.get('groupe'), r.get('seul')
        final = x or g
        if not final: return dict(vert=False, duree=0, code=75, texte=['jamais lancé'], note='jamais lancé')
        vert = final['code'] == 0 and final['erreurs'] == 0; note = ''
        if g and x:
            gv = g['code'] == 0 and g['erreurs'] == 0
            if gv != vert: note = ('rouge en groupe, vert seul' if vert else 'vert en groupe, ROUGE SEUL') + ' : à sortir de la liste groupée'
            elif not gv: note = 'rouge en groupe et seul'
            else: note = 'vert en groupe et seul'
            if g.get('pourquoi'): note += ' (' + g['pourquoi'] + ')'
        return dict(vert=vert, duree=final['duree'], code=final['code'], texte=final['texte'], note=note,
                    groupe=bool(g), duree_groupe=g['duree'] if g else None, duree_seul=x['duree'] if x else None)

    def premiere_erreur(s, t, texte):
        for i, l in enumerate(texte):
            if ROUGE_TEXTE.search(l) and not l.startswith('@@GROUPE'):
                lieu = ''
                for m in (LIEU.search(y) for y in texte[i:i + 4]):
                    if m: lieu = f'{m[1].removeprefix("res://")}:{m[2]}'; break
                return lieu or t, l.strip()[:200]
        dern = [l for l in texte if l.strip() and not l.startswith('@@GROUPE')]
        return t, (dern[-1].strip()[:200] if dern else 'aucune sortie')

    def ligne(s, t, v):
        n = os.path.basename(t)[:-3]
        if v['vert']: l = f"OK     {n:<44} {v['duree']:7.1f} s"
        else:
            lieu, texte = s.premiere_erreur(t, v['texte'])
            br = s.o.branches.get(lieu.split(':')[0], [])
            l = f"ECHEC  {n:<44} {v['duree']:7.1f} s  code {v['code']}  {lieu}  {texte}" + (f"  [touché par : {', '.join(br)}]" if br else '')
        return l + (f"  — {v['note']}" if v.get('note') and v['note'] != 'vert en groupe et seul' else '')

    def resume(s, tests, t0, cpu0):
        V = {t: s.verdict(t) for t in tests}; rouges = [t for t in tests if not V[t]['vert']]
        cpu = sum(getattr(resource.getrusage(resource.RUSAGE_CHILDREN), k) for k in ('ru_utime', 'ru_stime')) - cpu0
        instables = [t for t in tests if 'à sortir' in V[t]['note']]
        L = [f"GROUPÉ : {len(tests)} tests, {len(tests) - len(rouges)} verts, {len(rouges)} rouges, en {time.time() - t0:.0f} s "
             f"({cpu / 60:.1f} min de calcul) ; {s.n_godot} Godot lancés au lieu de {len(tests)}"
             + (f" ; à sortir de la liste groupée : {', '.join(os.path.basename(t)[:-3] for t in instables)}" if instables else '')]
        for t in rouges + [t for t in tests if t not in rouges]: L.append(s.ligne(t, V[t]))
        if s.o.seul_aussi:
            dg = sum(V[t]['duree_groupe'] or 0 for t in tests); ds = sum(V[t]['duree_seul'] or 0 for t in tests)
            L.append(f"preuve : bout à bout, {dg:.0f} s en groupe contre {ds:.0f} s seuls")
        json.dump({os.path.basename(t)[:-3]: dict(vert=V[t]['vert'], code=V[t]['code'], duree=round(V[t]['duree'], 1),
                   duree_groupe=V[t].get('duree_groupe'), duree_seul=V[t].get('duree_seul'), note=V[t]['note'], fichier=t) for t in tests},
                  open(os.path.join(s.o.sortie, 'resume.json'), 'w'), ensure_ascii=False, indent=1)
        open(os.path.join(s.o.sortie, 'resume.txt'), 'w', encoding='utf-8').write('\n'.join(L) + '\n')
        return L, rouges


class Options:
    def __init__(s, a):
        s.paralleles = min(4, int(os.environ.get('FILS', '2') or 2)); s.par_groupe = 15; s.sortie = 'resultats-groupes'
        s.delai = 300; s.delai_seul = 900; s.seul_aussi = False; s.tous_seuls = False; s.branches = {}; s.tests = []
        while a:
            x = a.pop(0)
            if x in ('-h', '--help'): print(__doc__); sys.exit(0)
            elif x == '--seul-aussi': s.seul_aussi = True
            elif x == '--tous-seuls': s.tous_seuls = True
            elif x in ('--paralleles', '--par-groupe', '--delai', '--delai-seul') and a: setattr(s, x[2:].replace('-', '_'), int(a.pop(0)))
            elif x == '--sortie' and a: s.sortie = a.pop(0)
            elif x == '--liste' and a: s.tests += lire_liste(a.pop(0))
            elif x == '--branches' and a: s.branches = json.load(open(a.pop(0)))
            elif x.startswith('--'): non('option inconnue : ' + x)
            else: s.tests.append(x)
        if not s.tests: non('aucun test demandé')


def main(a):
    o = Options(a); os.makedirs(o.sortie, exist_ok=True)
    tests = list(dict.fromkeys(trouver(t) for t in o.tests)); P = Passage(o); t0 = time.time()
    cpu0 = sum(getattr(resource.getrusage(resource.RUSAGE_CHILDREN), k) for k in ('ru_utime', 'ru_stime'))
    par_fps = {}
    for t in tests:
        src = open(os.path.join(RACINE, t), encoding='utf-8', errors='replace').read(); ok, pourquoi = groupable(src)
        if o.tous_seuls or not ok:
            if not o.tous_seuls: print(f'grouper : {os.path.basename(t)[:-3]} joué seul : {pourquoi}', flush=True)
            P.ajouter('seul', [t], None)
        else: par_fps.setdefault(fps(src), []).append(t)
    for f, L in par_fps.items():
        n = -(-len(L) // o.par_groupe); taille = -(-len(L) // max(1, n))   # des groupes de taille égale
        for i in range(0, len(L), taille): P.ajouter('groupe', L[i:i + taille], f)
    fils = [threading.Thread(target=P.travailler, daemon=True) for _ in range(max(1, o.paralleles))]
    for x in fils: x.start()
    P.fin.wait()
    for _ in fils: P.file.put(None)
    L, rouges = P.resume(tests, t0, cpu0)
    print('\n'.join(L), flush=True)
    return 1 if rouges else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
