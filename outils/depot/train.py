#!/usr/bin/env python3
"""train.py : réunir les branches prêtes, les essayer une seule fois ensemble, et trouver seul celle qui casse.

  python3 outils/depot/train.py --pr                        les PR ouvertes hors brouillon (lues avec gh, rien d'autre)
  python3 outils/depot/train.py chantier-a chantier-b …     ces branches-là (de GitHub)
  options : --base origin/main   --sortie dossier (MON_JEU_CACHE/train/<heure>)   --priorite (lot de l'intégrateur)
            --groupe (les tests de outils/tests_groupes/liste.txt dans un seul Godot)   --a-blanc (rien n'est déposé)
            --max-touches 40 (au-delà, un fichier lu par tous ne fait venir que les tests qui le nomment)

Ce qu'il fait, sur le PC, sans jamais toucher à la copie de travail ni à une branche :
 1. la liste des branches, chacune à son commit exact ; à l'écart : les PR de Chakapif (train.json), les branches dont un
    commit n'est pas de l'auteur habituel, celles que controler_branche.py arrête, celles qui sont en conflit ;
 2. une réunion locale (refs/train/…, comme outils/depot/reunir) et UN dépôt : les tests communs (train.json), plus ceux qui
    lisent les fichiers touchés (empreinte.py), plus le test du journal (scripts/bdd/data/journal_attendu.json) ;
 3. vert : « PRÊT À FUSIONNER », avec le commit exact de chaque branche. Rouge : les rouges sont rejoués sur la base seule
    (déjà rouges là : pas la faute des branches) et sur chaque moitié des branches, jusqu'à la branche fautive, mise de côté
    avec sa raison ; le reste est réuni de nouveau et ses tests changés rejoués.
Il NE FUSIONNE JAMAIS : aucune commande git merge, push, pull, rebase, reset ni gh pr merge. L'intégrateur fusionne.
Résultat : <sortie>/resultat.txt (une ligne par test, les rouges en haut, puis les branches), <sortie>/pour-<branche>.txt
(seulement ce qui la regarde : c'est ce qu'on donne à son auteur), journaux de chaque test à côté, compressés.
Code de sortie : 0 au moins une branche prête et rien de rouge, 1 sinon, 2 demande illisible.
"""
import os, re, sys, json, gzip, time, shutil, subprocess, threading

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(ICI), 'tests_groupes'))
import empreinte  # noqa: E402

GIT_PERMIS = {'rev-parse', 'fetch', 'merge-tree', 'commit-tree', 'update-ref', 'diff', 'log', 'show', 'ls-tree', 'cat-file',
              'worktree', 'config', 'for-each-ref', 'merge-base'}
REGLES = json.loads(open(os.path.join(ICI, 'train.json'), encoding='utf-8').read())


def non(m):
    print('train :', m, file=sys.stderr); sys.exit(2)


class Depot:
    def __init__(s, cwd=None): s.cwd = cwd

    def git(s, *a, entree=None, ok=False):
        if a[0] not in GIT_PERMIS: raise RuntimeError('git ' + a[0] + ' : commande refusée au train')
        r = subprocess.run(['git', '-c', 'core.quotepath=off', *a], cwd=s.cwd, input=entree, capture_output=True, text=True, errors='replace')
        if r.returncode and not ok: raise RuntimeError(f'git {" ".join(a[:3])} : {r.stderr.strip()[-300:]}')
        return r if ok else r.stdout.strip()

    def sha(s, ref): return s.git('rev-parse', '--verify', ref + '^{commit}')

    def reunir(s, base, tetes, nom):
        """La réunion de base et des têtes, dans l'ordre, comme outils/depot/reunir : rend (commit, None) ou (None, tête en conflit)."""
        c = s.sha(base)
        for b, t in tetes:
            r = s.git('merge-tree', '--write-tree', '--name-only', '--no-messages', c, t, ok=True)
            if r.returncode: return None, b
            c = s.git('commit-tree', r.stdout.split('\n')[0], '-p', c, '-p', t, '-m', f'train : {b}')
        s.git('update-ref', f'refs/train/{nom}', c)
        return c, None

    def conflit_seul(s, base, t): return bool(s.git('merge-tree', '--write-tree', '--no-messages', s.sha(base), t, ok=True).returncode)

    def touches(s, base, t): return [x for x in s.git('diff', '--name-only', '--no-renames', f'{base}...{t}').split('\n') if x]

    def auteurs(s, base, t): return set(s.git('log', '--format=%an <%ae>', t, '--not', base).split('\n')) - {''}

    def moi(s): return f"{s.git('config', 'user.name')} <{s.git('config', 'user.email')}>"


class Calcul:
    """Le dépôt sur le serveur, par outils/serveur/calcul ; une copie détachée par réunion, dans MON_JEU_CACHE."""
    def __init__(s, d, o):
        s.d = d; s.o = o; s.verrou = threading.Lock()
        sys.path.insert(0, os.path.dirname(ICI)); import reglages
        s.cache = reglages.lire('MON_JEU_CACHE')

    def jouer(s, commit, tests, ou, quoi):
        os.makedirs(ou, exist_ok=True); w = os.path.join(s.cache, 'train', 'copies', commit[:12])
        with s.verrou:
            if not os.path.isdir(w): s.d.git('worktree', 'add', '--detach', w, commit)
        try:
            if s.o.groupe:
                L = set(empreinte_liste())
                g = [t for t in tests if os.path.basename(t)[:-3] in L]; seuls = [t for t in tests if t not in g]
            else: g, seuls = [], tests
            R = {}
            if seuls:
                c = [os.path.join(os.path.dirname(ICI), 'serveur', 'calcul'), 'tests', w, '--raison', f'train : {quoi}', '--journaux', ou,
                     *(['--priorite'] if s.o.priorite else []), *[os.path.basename(t)[:-3] for t in seuls]]
                subprocess.run(c, stdin=subprocess.DEVNULL)
                R.update(lire_lot(ou, seuls))
            if g:
                c = [os.path.join(os.path.dirname(ICI), 'serveur', 'calcul'), '--fils', '4', '--memoire', '8G', '--duree', '3600',
                     '--rapporte', 'resultats-groupes', '--vers', ou, *(['--priorite'] if s.o.priorite else []), w, '--',
                     'python3', 'outils/tests_groupes/grouper.py', '--paralleles', '4', *g]
                subprocess.run(c, stdin=subprocess.DEVNULL)
                R.update(lire_groupe(os.path.join(ou, 'resultats-groupes'), g))
            return R
        finally:
            with s.verrou: s.d.git('worktree', 'remove', '--force', w, ok=True)


# Codes qui ne disent rien du test : jamais lancé (75), cage ou file en panne (76), file arrêtée (130, 143).
# Un tel code interdit « PRÊT » et n'accuse aucune branche.
NON_JOUE = {75, 76, 130, 143}


def ecrire(p, t):
    with open(p, 'w', encoding='utf-8') as f: f.write(t)


def lire(p):
    with open(p, encoding='utf-8', errors='replace') as f: return f.read()


def empreinte_liste():
    p = os.path.join(os.path.dirname(ICI), 'tests_groupes', 'liste.txt')
    return [l.split('#')[0].strip() for l in lire(p).split('\n') if l.split('#')[0].strip()] if os.path.exists(p) else []


def premiere_erreur(texte, t):
    L = texte.split('\n')
    for i, l in enumerate(L):
        if re.search(r'SCRIPT ERROR:|Invalid call|\[(ECHEC|ÉCHEC)\]|calcul : (tué|arrêté)', l):
            for y in L[i:i + 4]:
                m = re.search(r'(res://[^\s:()\'"]+):(\d+)', y)
                if m: return f'{m[1][6:]}:{m[2]}', l.strip()[:200]
            return t, l.strip()[:200]
    d = [l for l in L if l.strip()]
    return t, (d[-1].strip()[:200] if d else 'aucune sortie')


def lire_lot(ou, tests):
    """Les .fin et .log d'un lot de calcul tests : {test: (code, durée, journal)}."""
    R = {}
    for t in tests:
        n = t.replace('/', '_'); f = os.path.join(ou, n + '.fin'); l = os.path.join(ou, n + '.log')
        if os.path.exists(f):
            x = lire(f).split(); R[t] = (int(x[0]), float(x[1]), lire(l) if os.path.exists(l) else '')
        else: R[t] = (75, 0.0, 'jamais lancé')
    return R


def lire_groupe(ou, tests):
    R = {}; j = json.loads(lire(os.path.join(ou, 'resume.json'))) if os.path.exists(os.path.join(ou, 'resume.json')) else {}
    for t in tests:
        n = os.path.basename(t)[:-3]; x = j.get(n)
        if not x: R[t] = (75, 0.0, 'jamais lancé'); continue
        p = os.path.join(ou, 'journaux', n + ('.seul.log' if os.path.exists(os.path.join(ou, 'journaux', n + '.seul.log')) else '.log'))
        R[t] = (0 if x['vert'] else (x['code'] or 1), x['duree'], lire(p) if os.path.exists(p) else '')
    return R


class Train:
    def __init__(s, o, d, joueur):
        s.o = o; s.d = d; s.joueur = joueur; s.cote = {}; s.sur_base = {}; s.passages = 0; s.verrou = threading.Lock()
        s.laisses = {}     # fichier lu par plus de max_touches tests -> (combien le lisent, les tests laissés de côté)
        s.indecis = {}     # test -> pourquoi aucune branche n'en est accusée (non joué quelque part)

    def mettre_de_cote(s, b, raison): s.cote[b] = raison; print(f'train : {b} mis de côté : {raison}', flush=True)

    # ---------- 1. les branches ----------
    def candidats(s):
        o = s.o; L = []
        if o.pr:
            r = subprocess.run(['gh', 'pr', 'list', '-R', REGLES['depot'], '--state', 'open', '--limit', '300', '--json',
                                'number,headRefName,headRefOid,isDraft,author'], capture_output=True, text=True, timeout=120)
            if r.returncode: non('liste des PR illisible : ' + r.stderr.strip()[-200:])
            for p in json.loads(r.stdout):
                if p['isDraft']: continue
                if p['author']['login'] in REGLES['jamais_auteurs']: continue   # ni lue, ni réunie, ni essayée
                L.append(dict(branche=p['headRefName'], pr=p['number'], commit=p['headRefOid']))
        L += [dict(branche=b, pr=None, commit=None) for b in o.branches]
        L = [x for x in L if not any(re.search(m, x['branche']) for m in REGLES['jamais_branches'])]
        if not L: non('aucune branche à réunir')
        if o.chercher:
            s.d.git('fetch', '--quiet', 'origin', *[f"+refs/heads/{x['branche']}:refs/remotes/origin/{x['branche']}" for x in L], ok=True)
        moi = s.d.moi(); P = []
        for x in L:
            ref = x['branche'] if o.local else f"origin/{x['branche']}"
            try: c = s.d.sha(ref)
            except RuntimeError: s.mettre_de_cote(x['branche'], 'introuvable'); continue
            if x['commit'] and c != x['commit']: s.mettre_de_cote(x['branche'], f"son commit a bougé ({c[:9]} au lieu de {x['commit'][:9]})"); continue
            a = s.d.auteurs(o.base, c)
            if not a: s.mettre_de_cote(x['branche'], 'rien de neuf par rapport à la base'); continue
            if a != {moi}: s.mettre_de_cote(x['branche'], 'des commits d\'un autre auteur : ' + ', '.join(sorted(a - {moi}))[:120]); continue
            if s.o.controle:
                r = subprocess.run([sys.executable, os.path.join(ICI, 'controler_branche.py'), c, o.base], capture_output=True, text=True, cwd=s.d.cwd)
                dur = [l for l in r.stdout.split('\n')[1:] if l.strip() and not l.startswith(('  supprimé', 'à relire', 'Rien'))]
                if r.returncode and dur: s.mettre_de_cote(x['branche'], 'controler_branche : ' + ' ; '.join(dur)[:300]); continue
            if s.d.conflit_seul(o.base, c): s.mettre_de_cote(x['branche'], f'en conflit avec {o.base}'); continue
            P.append(dict(x, commit=c))
        return P

    def reunion(s, B, nom):
        """Réunit, en mettant de côté chaque branche en conflit avec celles d'avant ; rend (commit, branches gardées)."""
        B = list(B)
        while True:
            c, conflit = s.d.reunir(s.o.base, [(b['branche'], b['commit']) for b in B], nom)
            if c: return c, B
            avant = [b['branche'] for b in B[:[b['branche'] for b in B].index(conflit)]]
            s.mettre_de_cote(conflit, 'en conflit avec les branches réunies avant elle : ' + ', '.join(avant[-5:]))
            B = [b for b in B if b['branche'] != conflit]
            if not B: return None, []

    # ---------- 2. ce qui se joue ----------
    def tests_de(s, commit, B, arbre=None):
        a = arbre or empreinte.Arbre(commit, cwd=s.d.cwd); T = a.tests(); com = [t for t in T if os.path.basename(t)[:-3] in REGLES['communs']]
        pour = {}; tous = set(com)
        for b in B:
            F = s.d.touches(s.o.base, b['commit']); b['fichiers'] = F
            pour[b['branche']] = s.lecteurs(a, F, T)
            tous |= set(pour[b['branche']])
        return sorted(tous), pour

    def lecteurs(s, a, F, T):
        """Les tests touchés par ces fichiers : ceux qui sont dans F, et ceux qui les lisent. Un fichier que presque tout le monde
        lit (un singleton, un dossier lu en entier) ne fait venir que les tests qui le nomment (choix provisoire)."""
        directs = {t for t in T if t in F}; R = set()
        for f in F:
            lus = a.touches([f], T)
            if len(lus) > s.o.max_touches:
                n = os.path.basename(f).encode(); nomment = [t for t in T if n in a.textes().get(t, b'')]
                s.laisses[f] = (len(lus), sorted(set(lus) - set(nomment) - directs)); lus = nomment
            R |= set(lus)
        return sorted(directs | R)

    def journal_attendu(s, commit, B):
        """Le test du journal : chaque système nouveau ou changé par une branche doit écrire sa ligne au journal du jeu."""
        r = s.d.git('show', f'{commit}:scripts/bdd/data/journal_attendu.json', ok=True)
        liste = json.loads(r.stdout) if not r.returncode else {}
        manque = {}
        for b in B:
            noms = set()
            for f in ('scripts/bdd/data/systemes.json', 'scripts/bdd/data/essai/systemes.json'):
                av = s.d.git('show', f'{s.o.base}:{f}', ok=True); ap = s.d.git('show', f"{b['commit']}:{f}", ok=True)
                try: av = json.loads(av.stdout) if not av.returncode else {}; ap = json.loads(ap.stdout) if not ap.returncode else {}
                except ValueError: continue
                noms |= {k for k in ap if not k.startswith('_') and av.get(k) != ap[k]}
            for f in b.get('fichiers', []):
                base = os.path.basename(f).rsplit('.', 1)[0]
                noms |= {k for k in liste if not k.startswith('_') and k == base}
            b['systemes'] = sorted(noms)
            manque[b['branche']] = [k for k in noms if k not in liste]
        return {k: v for k, v in liste.items() if not k.startswith('_')}, manque

    # ---------- 3. jouer, couper en deux ----------
    def jouer(s, commit, tests, quoi):
        with s.verrou: s.passages += 1; k = s.passages
        ou = os.path.join(s.o.sortie, f'passage-{k}')
        print(f'train : passage {k}, {quoi} : {len(tests)} test(s) sur {commit[:12]}', flush=True)
        if s.o.a_blanc: return {t: (0, 0.0, '') for t in tests}
        R = dict(s.joueur(commit, tests, ou, quoi) or {})
        for t in tests: R.setdefault(t, (75, 0.0, 'jamais lancé : le serveur ne l\'a pas rendu'))
        for t, (c, d, j) in R.items():   # le journal de chaque test, gardé compressé
            os.makedirs(os.path.join(ou, 'journaux'), exist_ok=True)
            with gzip.open(os.path.join(ou, 'journaux', os.path.basename(t)[:-3] + '.log.gz'), 'wt', encoding='utf-8') as f: f.write(j)
        return R

    @staticmethod
    def rouges(R):
        """Les rouges vraiment joués ; un test non joué (NON_JOUE) n'est ni vert ni rouge."""
        return [t for t, (c, _, _) in R.items() if c != 0 and c not in NON_JOUE]

    @staticmethod
    def non_joues(R): return [t for t, (c, _, _) in R.items() if c in NON_JOUE]

    def coupable(s, B, rouges, profondeur=0):
        """Les branches de B qui font rougir ces tests, en coupant B en deux tant qu'il y en a plus d'une."""
        if len(B) == 1: return {B[0]['branche']: rouges}
        A, Z = B[:len(B) // 2], B[len(B) // 2:]; F = {}; nj = set()

        def moitie(M, n):   # une moitié à la fois : une seule copie du dépôt sur le PC
            c, M2 = s.reunion(M, f'moitie-{profondeur}-{n}-{int(time.time())}')
            if not c: return M2, []
            R = s.jouer(c, rouges, f'moitié {n} : ' + ', '.join(b['branche'] for b in M2))
            nj.update(s.non_joues(R)); return M2, s.rouges(R)
        ra = moitie(A, 'a'); rz = moitie(Z, 'z')
        for t in nj: s.indecis[t] = 'non joué pendant la recherche de la fautive'
        for M, r in (ra, rz):
            r = [t for t in r if t not in nj]
            if r: F.update(s.coupable(M, r, profondeur + 1))
        seuls = [t for t in rouges if t not in nj]
        if not F and seuls:   # rouge seulement quand les deux moitiés sont ensemble : la seconde est mise de côté (choix provisoire)
            F = {b['branche']: seuls for b in rz[0]}
            for b in rz[0]: b['interaction'] = ', '.join(x['branche'] for x in ra[0])
        return F

    def rouler(s):
        B = s.candidats(); s.tous = list(B)
        c, B = s.reunion(B, 'train')
        if not c: return s.finir(None, [], {}, {}, {})
        tests, pour = s.tests_de(c, B); attendu, manque = s.journal_attendu(c, B)
        R = s.jouer(c, tests, f'{len(B)} branches réunies'); deja = {}
        for tour in range(3):
            r = [t for t in s.rouges(R) if t not in deja]
            if not r: break
            # sur la base seule : un rouge déjà là n'est la faute d'aucune branche (chaque test n'y est joué qu'une fois)
            neufs = [t for t in r if t not in s.sur_base]
            if neufs:
                Rb = s.jouer(s.d.sha(s.o.base), neufs, 'la base seule'); s.sur_base.update(Rb)
                deja.update({t: Rb[t] for t in s.rouges(Rb)})
            for t in r:   # non joué sur la base : on ne sait pas si c'est la faute d'une branche
                if t in s.non_joues({t: s.sur_base[t]}): s.indecis[t] = 'non joué sur la base seule'
            r = [t for t in r if t not in deja and t not in s.indecis]
            if not r: break
            for b, rr in s.coupable(B, r).items():
                x = next(y for y in B if y['branche'] == b)
                s.mettre_de_cote(b, ('rouge avec ' + x['interaction'] + ' : ' if x.get('interaction') else 'rouge : ') + ', '.join(os.path.basename(t)[:-3] for t in rr))
                x['rouges'] = rr
            gardees = [y for y in B if y['branche'] not in s.cote]
            if not gardees: c = None; break
            c, B2 = s.reunion(gardees, f'train-{tour + 1}')
            # rejoués : les rouges, et les tests qui lisent ce que les branches écartées touchaient
            a = empreinte.Arbre(c, cwd=s.d.cwd); F = {f for y in B if y['branche'] in s.cote for f in y.get('fichiers', [])}
            rejouer = sorted((set(r) | set(s.lecteurs(a, F, [t for t in tests if t in a.blobs]))) - set(deja))
            B = B2; R = dict(R, **s.jouer(c, rejouer, f'{len(B)} branches, sans les fautives'))
        return s.finir(c, B, R, deja, pour, attendu, manque)

    # ---------- le résultat ----------
    def finir(s, c, B, R, deja, pour, attendu=None, manque=None):
        os.makedirs(s.o.sortie, exist_ok=True); attendu = attendu or {}; manque = manque or {}
        qui = {}
        for b in getattr(s, 'tous', B):
            for f in b.get('fichiers', []): qui.setdefault(f, set()).add(b['branche'])
        L = []
        for t in sorted(R, key=lambda t: (R[t][0] == 0, R[t][0] not in NON_JOUE, t)):
            code, duree, j = R[t]; n = os.path.basename(t)[:-3]
            if code == 0: L.append(f'OK     {n:<44} {duree:7.1f} s'); continue
            if code in NON_JOUE: L.append(f'NON JOUÉ  {n:<41} code {code}  le serveur ne l\'a pas joué : ni vert ni rouge'); continue
            lieu, texte = premiere_erreur(j, t); br = sorted(qui.get(lieu.split(':')[0], ()))
            L.append(f'ECHEC  {n:<44} {duree:7.1f} s  code {code}  {lieu}  {texte}' + (f'  [touché par : {", ".join(br)}]' if br else '')
                     + ('  (déjà rouge sur la base)' if t in deja else '') + (f'  (aucune branche accusée : {s.indecis[t]})' if t in s.indecis else ''))
        # le test du journal : la ligne de chaque système, cherchée dans ce que les tests ont écrit
        tout = '\n'.join(j for _, _, j in R.values()); J = []
        for b in B:
            for k in b.get('systemes', []):
                if k in attendu and not re.search(attendu[k], tout): J.append((b['branche'], f'JOURNAL  {k} : aucune ligne « {attendu[k]} » pendant les tests'))
            for k in manque.get(b['branche'], []): J.append((b['branche'], f'JOURNAL  {k} : système nouveau ou changé, absent de journal_attendu.json'))
        sans_journal = {b for b, l in J if l.startswith('JOURNAL') and 'aucune ligne' in l}
        for b in sans_journal: s.mettre_de_cote(b, 'test du journal : un système n\'écrit pas sa ligne')
        prets = [b for b in B if b['branche'] not in s.cote]
        rouges = [t for t in R if R[t][0] != 0 and t not in deja]
        nj = s.non_joues(R); pret = bool(c and prets and R and not rouges and not sans_journal)
        tete = []
        if pret:
            tete.append(f'PRÊT À FUSIONNER : {len(prets)} branche(s), réunion {c}')
            tete += [f"  {b['branche']} @ {b['commit']}" + (f" (PR #{b['pr']})" if b['pr'] else '') for b in prets]
        elif prets and not R: tete.append('PAS PRÊT : le serveur n\'a joué aucun test')
        elif prets and nj: tete.append(f'PAS PRÊT : {len(nj)} test(s) non joué(s) par le serveur, {len(rouges) - len(nj)} rouge(s) sans coupable trouvé')
        else: tete.append('RIEN DE PRÊT' if not prets else f'PAS PRÊT : {len(rouges)} rouge(s) sans coupable trouvé')
        tete += [f'DE CÔTÉ  {b} : {r}' for b, r in s.cote.items()]
        # un fichier lu par trop de tests : seuls ceux qui le nomment sont joués ; les autres sont dits ici
        X = [f'LAISSÉS  {f} : lu par {n} tests, seuls ceux qui le nomment sont joués ; {len(l)} laissé(s) de côté : '
             + ', '.join(os.path.basename(t)[:-3] for t in l) for f, (n, l) in sorted(s.laisses.items()) if l]
        texte = tete + X + [l for _, l in J] + L
        ecrire(os.path.join(s.o.sortie, 'resultat.txt'), '\n'.join(texte) + '\n')
        # à chaque auteur, seulement ses lignes
        for b in {x['branche'] for x in B} | set(s.cote):
            m = [f'DE CÔTÉ : {s.cote[b]}'] if b in s.cote else ['dans le train : rien à reprendre' if any(p['branche'] == b for p in prets) else '']
            m += [l for x, l in J if x == b] + [l for l in L if l.startswith('ECHEC') and b in l]
            x = next((y for y in B if y['branche'] == b), None) or {}
            m += [l for l in L if any(os.path.basename(t)[:-3] in l.split()[1:2] for t in x.get('rouges', []))]
            ecrire(os.path.join(s.o.sortie, f'pour-{re.sub(r"[^A-Za-z0-9._-]", "-", b)}.txt'), '\n'.join(dict.fromkeys(y for y in m if y)) + '\n')
        print('\n'.join(texte), flush=True)
        return 0 if pret else 1


class Options:
    def __init__(s, a):
        s.pr = False; s.branches = []; s.base = 'origin/main'; s.sortie = None; s.priorite = False; s.groupe = False
        s.a_blanc = False; s.max_touches = 40; s.chercher = True; s.local = False; s.controle = True
        while a:
            x = a.pop(0)
            if x in ('-h', '--help'): print(__doc__); sys.exit(0)
            elif x == '--pr': s.pr = True
            elif x in ('--priorite', '--groupe', '--a-blanc'): setattr(s, x[2:].replace('-', '_'), True)
            elif x == '--locales': s.local = True; s.chercher = False   # branches locales, sans GitHub (essais de l'outil)
            elif x == '--sans-controle': s.controle = False
            elif x in ('--base', '--sortie') and a: setattr(s, x[2:], a.pop(0))
            elif x == '--max-touches' and a: s.max_touches = int(a.pop(0))
            elif x.startswith('--'): non('option inconnue : ' + x)
            else: s.branches.append(x)
        if not s.pr and not s.branches: non('donne --pr ou des branches')


def main(a, joueur=None, cwd=None):
    o = Options(list(a)); d = Depot(cwd)
    if not o.sortie:
        sys.path.insert(0, os.path.dirname(ICI)); import reglages
        o.sortie = os.path.join(reglages.lire('MON_JEU_CACHE'), 'train', time.strftime('%Y%m%d-%H%M%S'))
    t = Train(o, d, joueur or Calcul(d, o).jouer)
    return t.rouler()


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
