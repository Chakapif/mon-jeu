#!/usr/bin/python3 -I
"""jeu.py : la file commune du serveur. Tout vit dans le dossier qui contient bin/.
  preparer    (dans la cage) lit une demande, prend la version sur GitHub plus la petite différence reçue, met les tâches en file
  reveiller   vérifie la limite de mémoire et lance le répartiteur s'il dort
  repartiteur choisit la tâche suivante : mémoire comptée (réel plus un tiers), au pire, et vraiment prise ; le système tient la limite (fichier « limites »)
  executer    joue une tâche dans sa cage, mesure sa mémoire, écrit son code
  attendre / attendre-lot / etat / journal / arreter / retour / telecharge"""
import os,sys,json,time,fcntl,secrets,subprocess,hashlib,re,signal,select,stat,struct
from datetime import datetime
from zoneinfo import ZoneInfo
from concurrent.futures import ThreadPoolExecutor
J=os.path.dirname(os.path.dirname(os.path.realpath(__file__))); os.chdir(J)
LIMITES=os.path.join(os.path.dirname(os.path.realpath(__file__)),'limites')   # la seule source des nombres, partagée avec « tranche »
LIM={m[1]:int(m[2]) for m in re.finditer(r'^([A-Z_]+)=(\d+)',open(LIMITES).read(),re.M)}
MEM_TOUT,FILS_MAX,FILS_MIN=LIM['MEMOIRE_GO']*1024,LIM['FILS_MAX'],LIM['FILS_MIN']
MEM_MAX=MEM_TOUT*96//100   # au pire : la somme des plus hauts jamais vus, tous atteints ensemble
COMPTE_MAX=MEM_TOUT*130//100   # essayé pour de vrai : l'arrêt aux 70 % réels tient, le compte (réel plus un tiers) peut donc dépasser la limite
REEL_MAX=MEM_TOUT*70//100   # au-dessus, en mémoire vraiment prise, plus aucun départ : le reste est pour ce qui grimpe encore
DISQUE_MIN=LIM['DISQUE_LIBRE_GO']*1e9   # ce qui doit rester libre sur le disque ; aucune limite pour notre dossier
PAR_AGENT,GROS_LOT=LIM['TACHES_PAR_AGENT'],LIM['GROS_LOT']
IMPORT=dict(mem=3072,fils=3,duree=1800)
ATT,ENC,TAC,PHO,IMP,ESP,LOT,BAN='file/attente','file/encours','taches','photos','imports','espaces','lots','banque'
JOURNAL='journal/evenements.txt'
for d in (ATT,ENC,TAC,PHO,IMP,ESP,LOT,BAN,'agents','file','journal'): os.makedirs(d,exist_ok=True)
NOM=re.compile(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,90}$')
def nom(s):
    if not NOM.match(s): sys.exit(f'nom refusé : {s!r}')
    return s
def lire(p,defaut=None):
    try: return open(p).read()
    except OSError: return defaut
def ecrire(p,t):
    q=f'{p}.{secrets.token_hex(6)}.tmp'; f=open(q,'w'); f.write(t); f.close(); os.rename(q,p)
def heure(t=None): return datetime.fromtimestamp(t or time.time(),ZoneInfo('Europe/Paris'))
def noter(*x):
    with open(JOURNAL,'a') as f: f.write(heure().strftime('%d/%m %H:%M:%S ')+' · '.join(str(y) for y in x)+'\n')
def verrou(p,bloque=True):
    f=open(p,'a+')
    try: fcntl.flock(f,fcntl.LOCK_EX|(0 if bloque else fcntl.LOCK_NB)); return f
    except OSError: f.close(); return None
def effacer(p):
    """Efface un dossier de chez nous, et seulement de chez nous. La couche de travail laisse des dossiers sans droits : on les rouvre."""
    q=os.path.join(os.path.realpath(os.path.dirname(os.path.join(J,p))),os.path.basename(p))
    if not q.startswith(J+'/') or q[len(J)+1:].count('/')<1 or os.path.basename(q) in ('','.','..'): raise ValueError('effacement refusé : '+p)
    if not os.path.lexists(q): return
    if subprocess.run(['rm','-rf','--one-file-system','--',q],stderr=subprocess.DEVNULL).returncode:
        subprocess.run(['chmod','-R','u+rwx','--',q],stderr=subprocess.DEVNULL); subprocess.run(['rm','-rf','--one-file-system','--',q],check=True)
def place():
    """(octets libres sur le disque, octets pris par notre dossier) ; le second est mesuré à part, toutes les dix minutes."""
    v=os.statvfs(J); return v.f_bavail*v.f_frsize,int((lire('file/place','0') or '0').split()[0])
def disque_plein(marge=0):
    l,_=place()
    if l<DISQUE_MIN+marge: return f'il ne reste que {l/1e9:.0f} Go libres sur le disque du serveur, il en faut {DISQUE_MIN/1e9:.0f}'

# ---------- mémoire des tests ----------
MEMOIRE='file/memoire-tests'; TEST_MAX=8192   # un test ne monte jamais tout seul au-dessus de 8 Go
def nom_test(cmd): return os.path.basename(cmd[1]).removesuffix('.gd') if len(cmd)>1 and cmd[0]=='jeu-test' else None
def memoire_tests():
    """file/memoire-tests : une ligne par test gourmand, « nom Mo »."""
    return {l.split()[0].removesuffix('.gd'):int(l.split()[1]) for l in (lire(MEMOIRE,'') or '').splitlines() if re.match(r'^\w[\w.-]*\s+\d+\s*$',l)}
def inscrire(t,mo):
    M=memoire_tests()
    if mo>M.get(t,0): M[t]=mo; ecrire(MEMOIRE,''.join(f'{k} {v}\n' for k,v in sorted(M.items())))

# ---------- préparer ----------
def numero():
    n=int(lire('file/compteur','0') or 0)+1; ecrire('file/compteur',str(n)); return n
G=['git','--git-dir','depot/mon-jeu.git']
def git(*a,**k): return subprocess.run(G+list(a),capture_output=True,text=True,**k)
def a_nous(c): return git('cat-file','-e',c+'^{commit}').returncode==0
def version(q,paquet):
    """Rend l'empreinte demandée, prise sur GitHub, plus les objets reçus du PC s'il y en a."""
    with verrou('depot/verrou'):
        if q.get('ref'):
            r=q['ref'].removeprefix('origin/')
            if not re.match(r'^[A-Za-z0-9][\w./-]*$',r): sys.exit('version refusée')
            if not re.match(r'^[0-9a-f]{7,40}$',r) or not a_nous(r):
                f=git('fetch','-q','origin','+refs/heads/*:refs/heads/*')
                if f.returncode: print('GitHub ne répond pas :',f.stderr[-200:],file=sys.stderr)
                if re.match(r'^[0-9a-f]{40}$',r) and not a_nous(r): git('fetch','-q','origin',r)
            c=git('rev-parse','--verify','-q',r+'^{commit}').stdout.strip()
            if not c: sys.exit(f'version introuvable sur GitHub : {r} (pousse ta branche, ou donne ton dossier)')
            return c
        def absents(): return [l.split()[0] for l in subprocess.run(G+['cat-file','--batch-check'],input='\n'.join(q['bases']),capture_output=True,text=True).stdout.splitlines() if l.endswith('missing')]
        if absents(): git('fetch','-q','origin','+refs/heads/*:refs/heads/*')
        for b in absents()[:40]: git('fetch','-q','origin',b)   # branches effacées de GitHub depuis
        if q['bases'][0] in absents(): sys.exit(f"le commit {q['bases'][0][:9]} n'est pas sur GitHub : fais « git fetch --prune » puis recommence")
        if paquet:
            r=subprocess.run(G+['index-pack','--fix-thin','--stdin'],input=paquet,capture_output=True)
            if r.returncode: sys.exit('différence illisible : '+r.stderr.decode()[-300:])
        if not a_nous(q['commit']): sys.exit('version incomplète')
        git('update-ref','refs/calcul/'+q['commit'],q['commit']); return q['commit']
ARBRE=re.compile(r'^[0-9a-f]{40}$')
def photo_git(c): return photo_arbre(git('rev-parse',c+'^{tree}').stdout.strip())
def extraire(a,ou,chemins=()):
    for k in range(0,max(1,len(chemins)),400):
        x=subprocess.Popen(['git','--literal-pathspecs']+G[1:]+['archive',a,'--',*chemins[k:k+400]],stdout=subprocess.PIPE); t=subprocess.run(['tar','x','-C',ou],stdin=x.stdout).returncode
        if x.wait() or t: sys.exit('un fichier manque là-bas (branche effacée de GitHub ?) : fais « git fetch --prune » puis recommence')
def photo_arbre(a):
    """La copie d'une version. Elle part de la copie la plus proche : les fichiers identiques ne prennent aucune place en plus."""
    if not ARBRE.match(a): sys.exit('version illisible')
    p=f'{PHO}/{a}'
    with verrou(f'{PHO}/{a}.verrou'):
        if not os.path.isdir(p):
            t=p+'.tmp'; effacer(t); voisins=[]; fait=False
            for v in sorted((x for x in os.listdir(PHO) if ARBRE.match(x)),key=lambda x:-os.lstat(f'{PHO}/{x}').st_mtime)[:12]:
                d=git('diff-tree','-r','-z','--no-renames','--name-status',v,a)
                if d.returncode==0: z=d.stdout.split('\0')[:-1]; voisins.append((len(z),v,list(zip(z[::2],z[1::2]))))
            for _,v,L in sorted(voisins)[:3]:
                f=verrou(f'{PHO}/{v}.verrou',bloque=False)   # le ménage ne l'efface pas pendant la copie
                if not f: continue
                fait=os.path.isdir(f'{PHO}/{v}') and subprocess.run(['cp','-a','--reflink=always',f'{PHO}/{v}',t],stderr=subprocess.DEVNULL).returncode==0; f.close()
                if not fait: effacer(t); continue
                for e,x in L:
                    if e!='A' and os.path.lexists(f'{t}/{x}'): os.unlink(f'{t}/{x}')
                    o=os.path.dirname(x)
                    while e=='D' and o and os.path.isdir(f'{t}/{o}') and not os.listdir(f'{t}/{o}'): os.rmdir(f'{t}/{o}'); o=os.path.dirname(o)
                n=[x for e,x in L if e!='D']
                if n: extraire(a,t,n)
                break
            if not fait: os.makedirs(t); extraire(a,t)
            os.rename(t,p)
        os.utime(p)
    return p
UTILE=lambda b,p: b'\n'.join(l for l in b.split(b'\n') if re.match(rb'\s*(class_name|extends|@icon|@tool|@abstract)\b',l)) if p.endswith('.gd') else b.split(b'\n',1)[0] if p.endswith(('.tscn','.tres')) else b
# Ce que Godot n'importe jamais et qui n'entre pas dans .godot : données, textes, outils, corps des nuanceurs (leur .uid,
# lui, compte). Deux versions qui ne diffèrent que par ces fichiers, et par le corps des scripts, partagent un seul import.
SANS_IMPORT=('.md','.log','.json','.txt','.py','.sh','.gdshader','.gdshaderinc')
def cle_import(photo,commit=None):
    """Contenu de tout ce qui compte pour l'import. Des scripts, seulement les lignes de classe ; des scènes en texte, seulement
    la première : changer le corps d'un script ne redemande pas d'import."""
    if commit: L={l.split('\t',1)[1]:l.split()[2] for l in subprocess.run(G+['ls-tree','-r','-z',commit],capture_output=True,text=True,check=True).stdout.split('\0') if l}
    else: L={os.path.relpath(os.path.join(d,f),photo):None for d,ds,fs in os.walk(photo) for f in fs if '/.godot' not in d and '/.git' not in d}
    ign=[os.path.dirname(p)+'/' for p in L if os.path.basename(p)=='.gdignore']
    h=hashlib.blake2b(digest_size=10); vu={}
    def un(p):
        if L[p] and not p.endswith(('.gd','.tscn','.tres')): return p,L[p]
        q=photo+'/'+p
        return p,os.readlink(q) if os.path.islink(q) else hashlib.blake2b(UTILE(open(q,'rb').read(),p),digest_size=16).hexdigest()
    with ThreadPoolExecutor(8) as ex:
        for p,c in ex.map(un,sorted(p for p in L if not p.endswith(SANS_IMPORT) and not any(p.startswith(i) for i in ign)),chunksize=64): h.update(f'{p}\0{c}\n'.encode())
    return h.hexdigest()
def copie(e,p):
    subprocess.run(['cp','-a','--reflink=auto',e,p+'.tmp'],check=True); os.rename(p+'.tmp',p); os.utime(p); return p
def preparer():
    q=json.loads(sys.stdin.buffer.readline()); paquet=sys.stdin.buffer.read(); t0=time.time(); jeton=None
    if q.get('jeton'):   # le même envoi, refait après une coupure : la première réponse sert encore, rien n'est déposé deux fois
        os.makedirs('file/jetons',exist_ok=True); jeton=verrou('file/jetons/'+nom(q['jeton'])); jeton.seek(0); deja=jeton.read()
        if deja: print(deja); return
    plein=disque_plein()
    if plein and not q.get('priorite'): sys.exit(f'calcul : demande refusée, {plein}. Seul le lot de l\'intégrateur passe. Annule ce qui ne sert plus (calcul arreter <lot>) et réessaie dans une demi-heure.')
    with verrou('file/porte.lock'): n=numero()
    lot=f"{n:06d}-{nom(q['lot'])}"; propr=nom(q['proprietaire']); photo=cle=c=None
    if q.get('ref') or q.get('commit'):
        c=version(q,paquet); photo=photo_git(c); print('version',c[:9],git('log','-1','--format=%s',c).stdout.strip()[:80],file=sys.stderr)
    elif q.get('espace'): e=f"{ESP}/{nom(q['espace'])}"; photo=copie(e,f'{PHO}/{lot}'); os.utime(e)
    avec=[[copie(f"{ESP}/{nom(a['espace'])}",f'{PHO}/{lot}-avec{i}'),a['dossier_pc']] for i,a in enumerate(q.get('avec',[]))]
    if q.get('ici'): os.makedirs(f"agents/{nom(q['ici'])}",exist_ok=True)
    if photo and q.get('import',True) and os.path.exists(photo+'/project.godot'): cle=cle_import(photo,c)
    if q.get('tous'): q['taches']=[dict(q['modele'],nom=t.replace('/','_'),cmd=['jeu-test',t]) for t in trouver_tests(c,q['tous'])]
    M=memoire_tests()
    for t in q['taches']:
        if nom_test(t['cmd']) in M: t['mem']=max(int(t['mem']),M[nom_test(t['cmd'])])
    if not q['taches']: sys.exit('aucun test trouvé')
    if q.get('tous'):   # les plus longs d'abord : sinon le dernier parti fait attendre tout le lot
        P=json.loads(lire('file/passe.json','{}') or '{}'); q['taches'].sort(key=lambda t:-max((x[0] for x in P.get(nom_test(t['cmd']),())),default=0))
    base=dict(photo=photo,commit=c if not q.get('commit') or c==q['bases'][0] else f"{c[:12]}, dossier du PC posé sur {q['bases'][0]}",avec=avec,dossier_pc=q.get('dossier_pc'),vers=q.get('vers'),maison_pc=q['maison_pc'],proprietaire=propr,branche=q.get('branche') or '',ici=q.get('ici'),reseau=bool(q.get('reseau')),depose=time.time(),nb=len(q['taches']))
    for t in q['taches']:
        if not (0<int(t['mem'])<=LIM['TACHE_MAX_GO']*1024 and 0<int(t['fils'])<=FILS_MAX): sys.exit(f"refus : {t['mem']} Mo et {t['fils']} fils, au plus {LIM['TACHE_MAX_GO']*1024} et {FILS_MAX}")
    premiere=bool(q.get('premiere')); permises=(lire('file/mise-au-point','') or '').split()
    if q.get('mise_au_point') and not premiere:
        premiere=any(propr==m or propr.startswith(m+'-') for m in permises)
        if not premiere: print(f'calcul : {propr} n\'est pas dans la liste des mises au point ({" ".join(permises)}) : la demande garde son rang normal',file=sys.stderr)
    if premiere:   # premier lancement ou mise au point : petit, après les tests des PR ouvertes
        if len(q['taches'])!=1: sys.exit('calcul : une seule commande ou un seul test à la fois en premier lancement ou en mise au point')
        t=q['taches'][0]
        pm,pf=LIM['PREMIERE_GO']*1024,LIM['PREMIERE_FILS']
        if int(t['mem'])>pm or int(t['fils'])>pf: print(f'calcul : ramené à {pf} fils et {pm//1024} Go au plus',file=sys.stderr); t.update(mem=min(pm,int(t['mem'])),fils=min(pf,int(t['fils'])))
    large=int(lire('file/fils-tache-max','8') or 8)   # une seule tâche ne bloque pas toutes les autres
    if any(int(t['fils'])>large for t in q['taches']): print(f'calcul : {large} fils au plus par tâche en ce moment',file=sys.stderr)
    def parle_de_blender(t):
        for a in re.findall(r'[\w./+-]+\.(?:sh|py)\b',' '.join(t['cmd'])):
            f=a if a.startswith('/') else f'{photo}/{a}'; f=f.replace(q['dossier_pc'],photo,1) if photo and q.get('dossier_pc') and a.startswith(q['dossier_pc']+'/') else f
            for av,ou in avec: f=f.replace(ou,av,1) if f.startswith(ou+'/') else f
            if not f.startswith('/') and os.path.isfile(f) and re.search(rb'\b(blender|bpy)\b',open(f,'rb').read(1<<20)): return True
        return False
    ids=[]
    with verrou('file/porte.lock'):
        pret=not cle or os.path.exists(f'{IMP}/{cle}/ok')
        if not pret and not any(('import-'+cle) in x for x in os.listdir(ATT)+os.listdir(ENC)):
            n=numero(); i=f'import-{cle}-{n:06d}'; deposer(0,n,dict(base,id=i,nom='import',genre='import',cle=cle,lot=None,limite=0,cmd=[],env={},**IMPORT))
        os.makedirs(f'{LOT}/{lot}')
        for t in q['taches']:
            n=numero(); i=f"{n:06d}-{nom(t['nom'])}"; ids.append(i)
            deposer(0 if q.get('priorite') else 1,n,dict(base,id=i,nom=t['nom'],genre='tache',cle=cle,lot=lot,premiere=premiere,limite=int(q.get('a_la_fois') or LIM['TESTS_PAR_LOT']),cmd=t['cmd'],env=t.get('env',{}),mem=int(t['mem']),fils=min(large,int(t['fils'])),duree=int(t['duree']),blender=not nom_test(t['cmd']) and parle_de_blender(t)))
        ecrire(f'{LOT}/{lot}.json',json.dumps(dict(ids=ids,proprietaire=propr,debut=time.time(),stop_au_rouge=bool(q.get('stop_au_rouge'))))); rep=json.dumps(dict(lot=lot,ids=ids,import_pret=pret,secondes=round(time.time()-t0,1)))
        if jeton: jeton.write(rep); jeton.flush()
    print(rep,flush=True)
    try: rappels(q,lot,propr)
    except Exception as e: print('calcul : rappels :',repr(e),file=sys.stderr)   # la demande est déjà en file : rien ici ne la refuse
DIX=10
def rappels(q,lot,propr):
    """Après le dépôt : la règle des dix tests, qui demande une raison sans jamais bloquer, et les résultats déjà prêts."""
    b=q.get('branche') or ''; ecrit=lambda *x: print('calcul :',*x,file=sys.stderr)
    if not q.get('priorite') and any(nom_test(t['cmd']) for t in q['taches']):
        ecrit('dépose les tests touchés par ton changement, dix au plus. La passe complète, c\'est l\'intégrateur qui la fait.')
        T={nom_test(t['cmd']) for t in q['taches']}
        for i in [x.split('-',2)[2] for x in os.listdir(ATT) if not x.endswith('.tmp')]+os.listdir(ENC):
            d=json.loads(lire(f'{TAC}/{i}/demande.json') or '{}')
            if d.get('genre')=='tache' and b and d.get('branche')==b and d.get('prio')!=0: T.add(nom_test(d['cmd']))
        n=len(T-{None})
        if n>DIX:
            mot=' '.join(str(q.get('raison') or '').split())[:200]; noter('PLUS DE DIX TESTS',propr,b,f'{n} en file',mot or 'sans raison donnée',lot)
            if not mot: ecrit(f'{n} tests en file pour {b}. Ils restent déposés. Dis pourquoi en une ligne : calcul raison {lot[:6]} "…" (ou --raison "…" au dépôt). Sinon retire ceux qui ne servent pas : calcul arreter {lot[:6]}')
    k=len(a_relire(propr))
    if k: ecrit(f'{k} résultat(s) déjà prêt(s) que tu n\'as pas lus, à relire sans rien relancer : calcul resultats {propr}')
def raison(l,*mots):
    q=lire(f'{LOT}/{nom(l)}.json') or sys.exit('calcul : lot introuvable : '+l); mot=' '.join(' '.join(mots).split())[:200]; noter('RAISON',json.loads(q)['proprietaire'],mot,l); print('noté')
def a_relire(n=None):
    """Lots et commandes finis dont personne n'a reçu la fin sur le PC."""
    noms=set(os.listdir(LOT)); L=[]
    for x in sorted(noms):
        if not x.endswith('.json') or x[:-5]+'.lu' in noms or n and x[7:-5] not in (n,'tests-'+n[:50]): continue
        q=json.loads(lire(f'{LOT}/{x}') or '{}'); C=[lire(f'{TAC}/{i}/code') for i in q.get('ids',[])]
        if C and None not in C and set(C)!={'130'} and (not n or q['proprietaire']==n): L.append((x[:-5],q,C))
    return L
def resultats(n=None):
    L=a_relire(n and nom(n))
    for l,q,C in L[-60:]:
        t=max(os.stat(f'{TAC}/{i}/code').st_mtime for i in q['ids']); tests=re.match(r'^\d+-tests-',l); print(f"  {q['proprietaire']:<24} {phrase(avance(l)) if tests else q['ids'][0]+', code '+C[0]}, fini à {heure(t).strftime('%H:%M')}   calcul reprendre {l[:6] if tests else q['ids'][0].split('-')[0]}")
    print(f'{len(L)} résultat(s) à relire'+(', les 60 derniers affichés' if len(L)>60 else '') if L else 'rien à relire')
def garder(quoi,*L):
    """Un travail en pause : ses résultats restent jusqu'à « calcul relacher », sans limite de durée."""
    for x in L:
        q=json.loads(lire(f'{LOT}/{nom(x)}.json') or 'null'); ids=q['ids'] if q else [x]; ids=[i for i in ids if os.path.exists(f'{TAC}/{i}/demande.json')]
        if not ids: print(f'{x} : introuvable'); continue
        d=dem(ids[0]); M=[f'{TAC}/{i}/garder' for i in ids]+[f"{LOT}/{l}.garder" for l in ([x] if q else [d['lot']] if d['lot'] else [])]
        for m in M:
            if quoi=='garder': open(m,'w').close()
            elif os.path.exists(m): os.unlink(m)
        fini=sum(os.path.exists(f'{TAC}/{i}/code') for i in ids); n=[len(produits(i,200)) for i in ids if os.path.isdir(f'{TAC}/{i}/haut')]
        print(f"{x} ({d['proprietaire']}) : {'gardé' if quoi=='garder' else 'rendu au ménage'}, {fini} fini(s) sur {len(ids)}, "+('le reste attend ou tourne encore' if fini<len(ids) else f'{sum(n)} fichier(s) produit(s)' if n else 'annulé avant de partir, rien à relire' if not any(os.path.exists(f'{TAC}/{i}/mesures.json') for i in ids) else 'ses fichiers étaient déjà effacés, le texte reste'))
def recu(l):
    """Le PC répond « ok » quand il a reçu la fin : sans cette réponse, le résultat reste dans « calcul resultats »."""
    r,_,_=select.select([0],[],[],3)
    if r and l and os.read(0,64): open(f'{LOT}/{l}.lu','w').close()
def importer_main(quoi='auto'):
    """L'import du dernier main passe devant tout : il débloque les tests de toutes les branches. Appelé par « calcul importer-main » après une
    fusion, et par la file toutes les trois minutes ; il ne fait rien si ce main est déjà vu."""
    if quoi!='auto': ecrire('file/main.json',json.dumps(json.loads(sys.stdin.readline())))
    chemins=json.loads(lire('file/main.json','null') or 'null')
    if not chemins: return
    with verrou('depot/verrou'):
        if quoi=='auto':
            z=git('ls-remote','origin','refs/heads/main').stdout.split()
            if not z or z[0]==(lire('file/main-vu','') or '').strip(): return
        f=git('fetch','-q','origin','+refs/heads/main:refs/heads/main')
        if f.returncode: sys.exit('GitHub ne répond pas : '+f.stderr[-200:])
        c=git('rev-parse','--verify','-q','refs/heads/main^{commit}').stdout.strip()
    photo=photo_git(c); cle=cle_import(photo,c); mot=f"main {c[:9]}, {git('log','-1','--format=%s',c).stdout.strip()[:70]}"
    with verrou('file/porte.lock'):
        if os.path.exists(f'{IMP}/{cle}/ok'): print(mot,': déjà importé, les tests peuvent partir')
        else:
            ecrire('file/import-devant',cle+'\n')
            if any(('import-'+cle) in x for x in os.listdir(ATT)+os.listdir(ENC)): print(mot,': son import était déjà demandé, il passe devant tout')
            else:
                n=numero(); deposer(0,n,dict(photo=photo,commit=c,avec=[],dossier_pc=chemins['dossier_pc'],maison_pc=chemins['maison_pc'],proprietaire='main',branche='main',ici=None,reseau=False,depose=time.time(),nb=1,
                    id=f'import-{cle}-{n:06d}',nom='import',genre='import',cle=cle,lot=None,limite=0,cmd=[],env={},**IMPORT)); print(mot,': import déposé, il passe devant tout')
            noter('NOUVEAU MAIN',mot,'son import passe devant tout')
        ecrire('file/main-vu',c+'\n')
VU_MAIN=[0]
def surveiller_main():
    if time.time()-VU_MAIN[0]<180: return
    VU_MAIN[0]=time.time(); subprocess.run(['systemd-run','--user','--quiet','--collect','--unit=jeu-file-main','--slice=jeu.slice','-p','MemoryMax=1500M','-p','MemorySwapMax=0','-p','RuntimeMaxSec=600','-p',f'WorkingDirectory={J}','--setenv=JEU_UNITE=1',
        '-p',f'StandardOutput=append:{J}/file/repartiteur.txt','-p',f'StandardError=append:{J}/file/repartiteur.txt','--',J+'/bin/cage','--reseau','/usr/bin/python3','-I',J+'/bin/jeu.py','importer-main'],stderr=subprocess.DEVNULL)
def vrais_tests(c,T):
    """Godot ne sait lancer seul qu'un script qui descend de SceneTree ou de MainLoop : les autres « test_*.gd » (scénarios de film) sont écartés, avec un mot. Un doute les garde."""
    E={}; a_lire=set(T)
    while a_lire:
        L=sorted(a_lire); o=subprocess.run(G+['cat-file','--batch'],input='\n'.join(f'{c}:{p}' for p in L).encode()+b'\n',capture_output=True).stdout; k=0; a_lire=set()
        for p in L:
            f=o.index(b'\n',k); t=o[k:f].split(); k=f+1
            if t[-1]!=b'blob' and not t[-1].isdigit(): E[p]='?'; continue
            b=o[k:k+int(t[-1])]; k+=int(t[-1])+1; m=re.search(rb'^\s*(?:class_name\s+\w+\s+)?extends\s+(?:"res://([^"]+)"|(\w+))',b,re.M); E[p]=m and (m[1] or m[2]).decode() or 'RefCounted'
            if m and m[1] and E[p] not in E: a_lire.add(E[p])
    def fin(p,n=0): return E[p] if E[p] not in E or n>20 else fin(E[p],n+1)
    non={p:fin(p) for p in T}; non={p:x for p,x in non.items() if x not in ('SceneTree','MainLoop','?') and not git('grep','-lE',rf'^\s*class_name\s+{re.escape(x)}\b',c,'--','*.gd').stdout}
    if non: print('calcul : pas des tests, écartés (ils ne descendent pas de SceneTree) : '+', '.join(f'{p} (extends {x})' for p,x in list(non.items())[:8])+(f' et {len(non)-8} autres' if len(non)>8 else ''),file=sys.stderr)
    return [p for p in T if p not in non]
def trouver_tests(c,motifs):
    T=[p for p in subprocess.run(G+['ls-tree','-r','--name-only',c],capture_output=True,text=True).stdout.split('\n') if re.search(r'(^|/)test_\w+\.gd$',p)]
    if motifs is True: return vrais_tests(c,T)
    L=[]
    for m in motifs:
        k=[p for p in T if m in (p,os.path.basename(p),os.path.basename(p)[:-3])]
        if not k: sys.exit(f'test introuvable dans cette version : {m}')
        L+=[x for x in k if x not in L]
    return vrais_tests(c,L)
def deposer(prio,n,d):
    T=f"{TAC}/{d['id']}"; d['prio']=prio; os.makedirs(T); ecrire(T+'/demande.json',json.dumps(d)); open(T+'/sortie.txt','a').close(); open(f"{ATT}/{prio}-{n:06d}-{d['id']}",'w').close()

# ---------- ce que les tâches passées ont pris ----------
PASSE={}; COURT,PLACES=300,3   # moins de cinq minutes : le couloir, trois places toujours gardées
def cle_passe(d):
    """Un test se reconnaît à son nom, un import est un import, une autre commande à son agent et à son script."""
    if d['genre']=='import': return 'import'
    t=next((os.path.basename(a)[:-3] for a in d['cmd'] if re.search(r'(^|/)test_\w+\.gd$',a)),None)
    if t: return t
    return d['proprietaire']+'/'+(d['nom'] if re.search(r'\.(sh|py|gd)$',d['nom']) else hashlib.sha1(json.dumps(d['cmd']).encode()).hexdigest()[:12])
def retenir(d,m,code):
    if code in (75,76,130,137,143) or not m.get('duree') or m.get('cpu_s') is None: return False
    L=PASSE.setdefault(cle_passe(d),[]); L.append([round(m['duree']),m['memoire_mo'],round(m['cpu_s']/max(1,m['duree']),1),int(grimpe(d))]); del L[:-5]; return True
def charger_passe():
    PASSE.clear(); PASSE.update(json.loads(lire('file/passe.json','{}') or '{}'))
    if PASSE: return
    for i in sorted(os.listdir(TAC),key=lambda x:x.split('-')[-1] if x.startswith('import-') else x):
        d,m=lire(f'{TAC}/{i}/demande.json'),lire(f'{TAC}/{i}/mesures.json')
        if d and m: m=json.loads(m); retenir(json.loads(d),m,m.get('code'))
    ecrire('file/passe.json',json.dumps(PASSE))
def grimpe(d):
    """Blender (ou bpy) : sa mémoire monte d'un coup, sa promesse entière reste donc réservée. Vu dans la commande, dans son script, au lancement de « blender », ou les fois d'avant."""
    return bool(d.get('blender')) or 'blender' in ' '.join(d['cmd']).lower() or os.path.exists(f"{TAC}/{d['id']}/maison/.blender") or any(x[3:4]==[1] for x in PASSE.get(cle_passe(d),()))
def memoire_prevue(d):
    """Ce que la tâche prendra sans doute : le plus haut de ses cinq dernières fois et un tiers de plus ; sa promesse si on ne sait pas,
    ou si c'est Blender, qui grimpe d'un coup. Sa limite, elle, reste toujours sa promesse."""
    L=PASSE.get(cle_passe(d)); return min(d['mem'],max(512,int(1.3*max(x[1] for x in L)))) if L and not grimpe(d) else d['mem']
SERRE=[True]
def fils_prevus(d):
    L=PASSE.get(cle_passe(d)); return min(d['fils'],max(.3,1.15*sorted(x[2] for x in L)[len(L)//2]) if SERRE[0] else max(1,int(1.15*max(x[2] for x in L)+.99))) if L else d['fils']
def court(d):
    """Moins de cinq minutes : promis par --duree, ou vérifié les fois d'avant."""
    if d['genre']!='tache': return False
    L=PASSE.get(cle_passe(d)); return bool(d.get('court')) or d['duree']<=COURT or bool(L) and max(x[0] for x in L)<COURT

# ---------- répartiteur ----------
def reveiller():
    if subprocess.run(['bin/tranche']).returncode: sys.exit(90)
    with verrou('file/porte.lock'):
        v=verrou('file/repartiteur.lock',bloque=False)
        if not v: return
        v.close()
        subprocess.run(['systemd-run','--user','--quiet','--collect',f'--unit=jeu-file-{int(time.time()*10)}','--slice=jeu.slice','-p','MemoryMax=400M','-p','MemorySwapMax=0','-p','LimitCORE=1','-p',f'WorkingDirectory={J}',
            '-p',f'StandardOutput=append:{J}/file/repartiteur.txt','-p',f'StandardError=append:{J}/file/repartiteur.txt','--','/usr/bin/python3','-I',J+'/bin/jeu.py','repartiteur'],check=True)
        for _ in range(80):
            v=verrou('file/repartiteur.lock',bloque=False)
            if not v: return
            v.close(); time.sleep(.1)
    sys.exit('le répartiteur ne démarre pas : voir file/repartiteur.txt, dans notre dossier là-bas')
D={}
def dem(i):
    if i not in D: D[i]=json.loads(lire(f'{TAC}/{i}/demande.json'))
    return D[i]
QUOI={124:'DÉLAI DÉPASSÉ',143:'TUÉE POUR LA MÉMOIRE',130:'ARRÊTÉE À LA DEMANDE',137:'COUPÉE BRUTALEMENT',76:'IMPORT RATÉ',75:'JAMAIS LANCÉE'}
def mesures(i): return json.loads(lire(f'{TAC}/{i}/mesures.json','{}') or '{}')
ENTETE='fini\tnumero\tagent\tbranche\tcommit\tcommande\tcode\tduree_s\tmemoire_mo\tderniere_ligne\n'
def ligne_trace(i,code,t):
    """Une ligne par demande finie, gardée pour toujours : le dossier de la demande, lui, part au bout de sept jours."""
    d=dem(i); m=mesures(i); net=lambda x,n: ' '.join(str(x).split())[:n]
    try:
        f=open(f'{TAC}/{i}/sortie.txt','rb'); f.seek(0,2); f.seek(max(0,f.tell()-4096)); L=[x for x in (re.sub(r'\x1b\[[0-9;?]*[A-Za-z]','',l).strip() for l in f.read().decode(errors='replace').splitlines()) if x and not re.match(r'at: |(ERROR|WARNING): .*(leaked|still in use|instances? )',x)]; fin=next((x for x in reversed(L) if re.search(r'vérification|échec',x)),L[-1] if L else '') if not L or not L[-1].startswith('calcul :') else L[-1]
    except OSError: fin=''
    c=d.get('commit') or ('arbre:'+os.path.basename(d['photo'])[:12] if d.get('photo') and ARBRE.match(os.path.basename(d['photo'])) else 'sans version')
    return '\t'.join((heure(t).strftime('%d/%m/%Y %H:%M:%S'),i,d['proprietaire'],d.get('branche') or '-',c,net(' '.join(d['cmd']) or d['nom'],600),str(code),str(round(m.get('duree') or 0)),str(m.get('memoire_mo',0)),net(fin,300)))+'\n'
def tracer(i,code):
    try:
        t=time.time(); p=f"journal/demandes-{heure(t).strftime('%Y-%m-%d')}.tsv"; neuf=not os.path.exists(p)
        with open(p,'a') as f: f.write((ENTETE if neuf else '')+ligne_trace(i,code,t))
    except Exception as e: print(time.strftime('%d/%m %T'),'trace :',i,repr(e),flush=True)
def rattraper():
    """Une fois : les demandes finies avant que cette trace existe."""
    J={}; deja={l.split('\t')[1] for x in os.listdir('journal') if x.startswith('demandes-') for l in open('journal/'+x) if '\t' in l}
    for i in os.listdir(TAC):
        c=lire(f'{TAC}/{i}/code')
        if c is None or i in deja or not os.path.exists(f'{TAC}/{i}/demande.json'): continue
        t=os.stat(f'{TAC}/{i}/code').st_mtime; J.setdefault(heure(t).strftime('%Y-%m-%d'),[]).append((t,ligne_trace(i,c,t)))
    for j,L in J.items():
        p=f'journal/demandes-{j}.tsv'; neuf=not os.path.exists(p)
        with open(p,'a') as f: f.write((ENTETE if neuf else '')+''.join(l for _,l in sorted(L)))
        print(j,len(L),'demandes')
def traces(depuis='0'):
    """Pour le PC : les demandes finies et le journal, un fichier compressé par jour, à partir du jour donné."""
    import tarfile,gzip,io
    F={x[9:19]+'/'+x:open('journal/'+x,'rb').read() for x in os.listdir('journal') if re.match(r'^demandes-\d{4}-\d\d-\d\d\.tsv$',x)}; an=2026; mois=12; jour='2026-12-29'; E={}
    for l in open(JOURNAL,'rb'):   # une ligne sans date appartient au jour de la précédente
        m=re.match(rb'^(\d\d)/(\d\d) ',l)
        if m: an+=int(m[2])<mois; mois=int(m[2]); jour=f'{an}-{mois:02d}-{int(m[1]):02d}'
        E.setdefault(jour,[]).append(l)
    F.update({f'{j}/evenements-{j}.txt':b''.join(L) for j,L in E.items()})
    with tarfile.open(fileobj=sys.stdout.buffer,mode='w|') as t:
        for k,b in sorted(F.items()):
            if k[:10]<depuis: continue
            z=gzip.compress(b,mtime=0); x=tarfile.TarInfo(k[11:]+'.gz'); x.size=len(z); x.mtime=int(time.time()); t.addfile(x,io.BytesIO(z))
def finir(i,code,texte=None):
    if texte: open(f'{TAC}/{i}/sortie.txt','a').write(texte+'\n')
    d=dem(i); m=mesures(i); s=round(m.get('duree',0)); quoi=QUOI.get(code,'ROUGE' if code else 'FINIE')
    if d['lot']:
        b=f"{LOT}/{d['lot']}/{d['nom']}"
        try: os.link(f'{TAC}/{i}/sortie.txt',b+'.log')
        except OSError: pass
        ecrire(b+'.fin',f"{code} {s} {m.get('memoire_mo',0)}Mo {i}\n")
    if PASSE and retenir(d,m,code): ecrire('file/passe.json',json.dumps(PASSE))
    ecrire(f'{TAC}/{i}/code',str(code)); tracer(i,code)
    if (d['nb']<=5 or code or d['genre']=='import') and not (code==130 and d['nb']>5): noter(quoi,d['proprietaire'],d['nom'],f'code {code}',f'{s} s',f"{m.get('memoire_mo',0)} Mo",i)
    if d['lot'] and d['nb']>1 and code and code not in NON_VERDICT and d['genre']=='tache':
        A=arreter_les_longs(d['lot'],f"{d['nom']}, code {code}")
        if A: noter('LONGS ARRÊTÉS',d['proprietaire'],f"{len(A)} test(s) long(s) du lot {d['lot']} : {d['nom']} a rougi",i)
    if d['nb']>5 and d['lot']:
        a=avance(d['lot'])
        if (a['faits']%25==0 and code!=130) or a['reste']==0: noter('LOT FINI' if a['reste']==0 else 'LOT',d['proprietaire'],phrase(a))
NON_VERDICT=(75,76,130,137,143)   # jamais lancée, import raté, arrêtée, coupée, tuée pour la mémoire : ni vert ni rouge
def long_de_lot(d): return int(bool(d.get('lot')) and d['nb']>1 and d['genre']=='tache' and not court(d))
def ordre_dans_le_rang(d,n):
    """Dans un même rang : le numéro du lot (une tâche seule, le sien), puis ses courts avant ses longs. L'ordre court/long ne joue
    qu'à l'intérieur d'un lot : les longs d'un ancien lot ne sont jamais doublés par les courts des lots arrivés après."""
    m=re.match(r'(\d{6})-',d.get('lot') or '')
    return (int(m[1]) if m else int(n),long_de_lot(d))
def arreter_les_longs(lot,cause):
    """Un lot déposé avec --stop-au-rouge, dont un test vient de rougir : ses longs qui n'ont pas fini s'arrêtent. En file :
    75 (jamais lancée) ; en cours : 130. Ni l'un ni l'autre n'est un vert : le train et l'intégrateur savent qu'ils n'ont pas
    été joués. Sans l'option (le cas ordinaire : un rouge déjà connu sur main ne doit pas tout faire redéposer), rien ne s'arrête."""
    q=lire(f'{LOT}/{nom(lot)}.json')
    if not q or not json.loads(q).get('stop_au_rouge'): return []
    A=[]
    for i in json.loads(q)['ids']:
        if not os.path.isdir(f'{TAC}/{nom(i)}') or os.path.exists(f'{TAC}/{i}/code'): continue
        d=dem(i)
        if not long_de_lot(d): continue
        open(f'{TAC}/{i}/arret','w').close(); A.append(i)
        for y in [y for y in os.listdir(ATT) if y.split('-',2)[2]==i]:
            try: os.unlink(f'{ATT}/{y}'); finir(i,75,f'calcul : pas joué, un test du même lot a rougi ({cause}) : les longs du lot s\'arrêtent')
            except OSError: pass
        if os.path.exists(f'{ENC}/{i}'):
            open(f'{TAC}/{i}/sortie.txt','a').write(f'\ncalcul : arrêté, un test du même lot a rougi ({cause}) : les longs du lot s\'arrêtent\n')
            subprocess.run(['systemctl','--user','stop','--no-block',f'jeu-{i}.service'])
    return A
def rejouer(i):
    """Un test tué pour la mémoire repart seul, une fois, avec le double. Rend False s'il faut le finir, None s'il faut attendre que son ancienne unité soit partie."""
    d=dem(i); t=nom_test(d['cmd']); T=f'{TAC}/{i}'; mo=min(2*TEST_MAX,2*plafond(d))
    if not t or d.get('rejoue') or mo<=plafond(d) or os.path.exists(T+'/arret') or not mesures(i).get('tue_memoire'): return False
    v=verrou(T+'/vie',bloque=False)
    if not v: return None
    v.close()
    if os.path.isdir(os.path.dirname('/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1])+f'/jeu-{i}.service') or time.time()-os.stat(T+'/code_brut').st_mtime<2: return None
    noter('REJOUÉ',d['proprietaire'],t,f"tué à {plafond(d)} Mo, il repart une fois avec {mo} Mo",i)
    open(T+'/sortie.txt','a').write(f"\ncalcul : tué à {plafond(d)} Mo, ce n'est pas un rouge : il repart une fois avec {mo} Mo\n\n")
    d.update(mem=mo,rejoue=True); ecrire(T+'/demande.json',json.dumps(d))
    for s in ('haut','travail','maison','tmp'): effacer(f'{T}/{s}')
    os.unlink(T+'/mesures.json'); os.unlink(T+'/code_brut'); os.rename(f'{ENC}/{i}',f"{ATT}/{d.get('prio',1)}-{i.split('-')[0]}-{i}"); PIC.pop(i,None); USAGE.pop(i,None); return True
def oter_imports(cles):
    """Un import que plus aucune tâche n'attend part avec la dernière."""
    with verrou('file/porte.lock'):
        A=[(y,dem(y.split('-',2)[2])) for y in os.listdir(ATT) if not y.endswith('.tmp')]; utiles={d['cle'] for _,d in A if d['genre']=='tache'}|set((lire('file/import-devant','') or '').split())
        for y,d in A:
            if d['genre']=='import' and d['cle'] in cles-utiles:
                try: os.unlink(f'{ATT}/{y}'); finir(d['id'],130,"calcul : plus aucune tâche n'attend cet import")
                except OSError: pass
VUS=[None]
def remplacer(att):
    """Même agent, même test, même branche (ou branche au suffixe -2, -3 près si l'ancienne n'a pas de PR ouverte), version plus récente :
    l'ancien part et le nouveau prend sa place dans la file. La même version demandée plusieurs fois reste : c'est souvent voulu."""
    if VUS[0]==att: return att
    G={}; partis={}; ouvertes=set((lire('file/pr','') or '').split())
    for x in sorted(att,key=lambda x:int(re.search(r'^\d{6}|\d{6}$',x.split('-',2)[2])[0])):   # par ordre de dépôt, même quand la place a été transmise
        d=dem(x.split('-',2)[2])
        if d['genre']!='tache' or not d['photo'] or not cle_passe(d).startswith('test_'): continue
        k=(base_branche(d['branche']),d['proprietaire'],json.dumps([d['cmd'],d['env'],[a[1] for a in d['avec']]],sort_keys=True)); y=G.get(k)
        a=y and dem(y.split('-',2)[2])
        if y and a['photo']!=d['photo'] and (a['branche']==d['branche'] or a['branche'] not in ouvertes):
            neuf=f"{x.split('-')[0]}-{min(y.split('-')[1],x.split('-')[1])}-{d['id']}"
            try: os.unlink(f'{ATT}/{y}')
            except OSError: continue
            if neuf!=x: os.rename(f'{ATT}/{x}',f'{ATT}/{neuf}'); x=neuf
            d['depose']=min(d['depose'],a['depose']); ecrire(f"{TAC}/{d['id']}/demande.json",json.dumps(d))
            finir(a['id'],130,f"calcul : remplacé par le même test sur une version plus récente de la branche ({d['branche']}), qui garde sa place : calcul reprendre {d['id']}"); q=partis.setdefault(d['proprietaire'],[0,set(),d['lot']]); q[0]+=1; q[1].add(a['cle'])
        G[k]=x
    for p,(n,c,l) in partis.items(): noter('REMPLACÉS',p,f'{n} test(s) d\'une ancienne version retirés, la nouvelle garde leur place',l); oter_imports(c-{None})
    if partis: att=sorted(x for x in os.listdir(ATT) if not x.endswith('.tmp'))
    VUS[0]=list(att); return att
AJUSTE=[None]
def ajuster(att):
    """Le fichier de mémoire a changé : les tests qui attendent déjà prennent le nouveau chiffre."""
    try: z=os.stat(MEMOIRE).st_mtime
    except OSError: return
    if AJUSTE[0]==z: return
    AJUSTE[0]=z; M=memoire_tests()
    for x in att:
        i=x.split('-',2)[2]; d=dem(i); mo=M.get(nom_test(d['cmd']),0)
        if mo>d['mem']: d['mem']=mo; ecrire(f'{TAC}/{i}/demande.json',json.dumps(d))
def avance(l):
    q=json.loads(lire(f'{LOT}/{l}.json')); f=[lire(f'{LOT}/{l}/{x}','1').split()[0] for x in os.listdir(f'{LOT}/{l}') if x.endswith('.fin')]
    n,k=len(q['ids']),len(f); v,z,u=f.count('0'),f.count('130'),f.count('143'); a=dict(total=n,faits=k,verts=v,annules=z,tues=u,rouges=k-v-z-u,reste=n-k,proprietaire=q['proprietaire'],lot=l)
    a['fin']=heure(time.time()+(time.time()-q['debut'])/k*(n-k)).strftime('%H:%M') if k>=5 and k<n else None; return a
def phrase(a): return f"{a['faits']} faits sur {a['total']}, {a['verts']} verts, {a['rouges']} rouges, "+(f"{a['annules']} annulés, " if a['annules'] else '')+(f"{a['tues']} tués pour la mémoire, sans résultat, " if a['tues'] else '')+f"reste {a['reste']}"+(f", fin vers {a['fin']}" if a['fin'] else '')
def repartiteur(*_):
    v=verrou('file/repartiteur.lock',bloque=False)
    if not v: return
    vide=time.time(); menage=0; date=lambda: (os.stat(__file__).st_mtime,os.stat(LIMITES).st_mtime); neuf=date()
    charger_passe()
    if '--suite' not in sys.argv: noter('FILE OUVERTE')
    while True:
        if date()!=neuf: time.sleep(1); os.execv('/usr/bin/python3',['/usr/bin/python3','-I',J+'/bin/jeu.py','repartiteur','--suite'])   # programme mis à jour
        att=sorted(x for x in os.listdir(ATT) if not x.endswith('.tmp')); enc={}
        for i in os.listdir(ENC):
            c=lire(f'{TAC}/{i}/code_brut')
            if c is None and time.time()-os.stat(f'{ENC}/{i}').st_mtime>15:
                l=verrou(f'{TAC}/{i}/vie',bloque=False)
                if l: l.close(); c=lire(f'{TAC}/{i}/code_brut') or ('130' if os.path.exists(f'{TAC}/{i}/arret') else '137')
            if c is None: enc[i]=dem(i); continue
            if c=='143':
                x=rejouer(i)
                if x is None: enc[i]=dem(i)
                if x is not False: continue
                t=nom_test(dem(i)['cmd'])
                if t and mesures(i).get('tue_memoire'): inscrire(t,min(TEST_MAX,plafond(dem(i))))   # la prochaine fois, il part avec plus
            elif dem(i).get('rejoue') and c!='130': inscrire(nom_test(dem(i)['cmd']),dem(i)['mem'])   # ce chiffre-là a suffi
            haut=PIC.get(i,[0])[0]; trop=haut>dem(i)['mem'] and dem(i)['genre']=='tache'
            if trop: noter('PLUS QUE PROMIS',dem(i)['proprietaire'],dem(i)['nom'],f"{haut} Mo pris pour {dem(i)['mem']} promis",i)
            finir(i,int(c),f"calcul : {haut} Mo pris pour {dem(i)['mem']} promis : la prochaine fois, --memoire {haut*5//4//1024+1}G" if trop else None); os.unlink(f'{ENC}/{i}'); D.pop(i,None); PIC.pop(i,None); USAGE.pop(i,None)
        if att or enc: vide=time.time()
        elif time.time()-vide>900:
            with verrou('file/porte.lock'):
                if not os.listdir(ATT): noter('FILE FERMÉE','plus rien à faire depuis 15 minutes, elle rouvrira seule'); v.close(); return
        ajuster(att); att=remplacer(att); lancer(att,enc); relever(att,enc)
        demander_mesure(); surveiller_main(); jumeaux()
        if time.time()-menage>300:
            menage=time.time()
            try: menage-=285 if nettoyer(att,enc) else 0   # pas fini : il reprend dans quinze secondes
            except Exception as e: print(time.strftime('%d/%m %T'),'ménage :',repr(e),'ligne',e.__traceback__.tb_next.tb_lineno,flush=True)
        time.sleep(.25)
bloque=[None,0]; bloque_ordre=[0]; PLEIN=[None,0]
CPU=[None,None,float(lire('file/fils-libres') or FILS_MIN),0,0.0]   # compteurs du serveur et de notre tranche, fils libres, date, fils que nous prenons vraiment
def fils_libres(g):
    """Fils que les autres calculs du serveur laissent (compteurs globaux, aucune liste) : tous, moins ce qui tourne hors de notre tranche, lissé."""
    t=time.time()
    if CPU[0] is None or t-CPU[3]>=5:
        x=[int(v) for v in open('/proc/stat').readline().split()[1:9]]; occupe=(sum(x)-x[3]-x[4])/100; nous=int(re.search(r'usage_usec (\d+)',lire(g+'/cpu.stat'))[1])/1e6
        if CPU[0] is not None: autres=max(0,(occupe-CPU[0])-(nous-CPU[1]))/(t-CPU[3]); CPU[2]=.85*CPU[2]+.15*(FILS_MAX-min(FILS_MAX,autres)); CPU[4]=.7*CPU[4]+.3*(nous-CPU[1])/(t-CPU[3]) if CPU[4] else (nous-CPU[1])/(t-CPU[3]); ecrire('file/fils-libres',f'{CPU[2]:.0f}')
        CPU[0],CPU[1],CPU[3]=occupe,nous,t
    return min(FILS_MAX,max(FILS_MIN,round(CPU[2])))   # part égale : la moitié des fils, plus ce que les autres laissent
FREIN=[False,0]
def frein():
    """Les autres calculs demandent du processeur, la machine est pleine et nous prenons plus de la moitié : plus de départ, sauf le lot. Rien n'est coupé.
    Tant qu'il reste des fils libres, personne n'est gêné. Seuls, nous nous gênons nous-mêmes, et ce n'est pas une raison de s'arrêter. Compteurs globaux du serveur, aucune liste."""
    p=re.search(r'some .*?avg60=([\d.]+)',lire('/proc/pressure/cpu','') or ''); p=float(p[1]) if p else 0; eux=FILS_MAX-CPU[2]>=4; libre=CPU[2]-CPU[4]   # fils que personne ne prend
    x=eux and CPU[4]>FILS_MIN and p>(30 if FREIN[0] else 35) and libre<(4 if FREIN[0] else 2)
    serre=not eux or p<(20 if SERRE[0] else 12) or libre>=(2 if SERRE[0] else 4)   # machine pleine : le compte large revient, les autres calculs du serveur passent d'abord
    if serre!=SERRE[0]: SERRE[0]=serre; noter('COMPTE DES FILS','au plus juste' if serre else 'large, pour laisser la place aux autres calculs',f'{p:.0f} % de pression, {CPU[4]:.0f} fils pour nous')
    if x and not FREIN[0]: noter('FREIN',f'{p:.0f} % de pression, {CPU[4]:.0f} fils pour nous : plus aucun départ')
    if x:
        if time.time()-FREIN[1]>10: FREIN[1]=time.time(); ecrire('file/frein',f'{p:.0f} % de pression, {CPU[4]:.0f} fils pour nous\n')
    elif os.path.exists('file/frein'): os.unlink('file/frein')
    FREIN[0]=x; return x
PIC_DIRECT=[0]; FILS_DIRECT=[0,0,0.0]   # date, compteur, fils réels
def directs():
    """Ce que prennent les lancements directs (bin/cage, bin/detache), comptés dans notre seule tranche : mémoire en Mo, fils, attente du processeur."""
    g=os.path.dirname('/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1]); m=0; gros=False; c=0; t=time.time(); ma=0; agents=False
    for x in os.listdir(g):
        if not os.path.isdir(f'{g}/{x}') or re.match(r'jeu-(\d{6}-|import-|file-)',x): continue
        z=dict(l.split() for l in (lire(f'{g}/{x}/memory.stat','') or '').splitlines()); y=(int(z.get('anon',0))+int(z.get('shmem',0)))>>20; agent=x.startswith('jeu-agent-'); agents|=agent; ma+=y*agent; m+=y*(not agent); gros|=x.startswith('jeu-direct-'); u=re.search(r'usage_usec (\d+)',lire(f'{g}/{x}/cpu.stat','') or ''); c+=int(u[1])/1e6 if u else 0
    if t-FILS_DIRECT[0]>=10:
        if c>=FILS_DIRECT[1]>0: FILS_DIRECT[2]=(c-FILS_DIRECT[1])/(t-FILS_DIRECT[0])
        FILS_DIRECT[:2]=[t,c]
    if not c: FILS_DIRECT[2]=0
    r=[int(x) for x in (lire('file/reserve','0 0') or '0 0').split()] if gros else [0,0]
    a=re.search(r'some avg10=([\d.]+)',lire(g+'/cpu.pressure','') or ''); PIC_DIRECT[0]=max(PIC_DIRECT[0],m) if gros else m
    return max(int(1.3*PIC_DIRECT[0]),r[0])+max(int(1.3*ma),agents*LIM['AGENTS_GO']*1024),max(r[1]+agents*LIM['AGENTS_FILS'],1.05*FILS_DIRECT[2]),float(a[1]) if a else 0,fils_libres(g)
def seule(d): return not d.get('premiere') and d['genre']=='tache' and d['nb']<=5 and d['cmd'][:1]!=['jeu-test']
def memoire_de(i,g):
    """Mémoire vraiment prise par une de nos tâches, en Mo, sans le cache de fichiers."""
    z=dict(l.split() for l in (lire(f'{g}/jeu-{i}.service/memory.stat','') or '').splitlines()); return (int(z.get('anon',0))+int(z.get('shmem',0)))>>20
def reel_total():
    g=os.path.dirname('/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1]); z=dict(l.split() for l in (lire(g+'/memory.stat','') or '').splitlines()); return (int(z.get('anon',0))+int(z.get('shmem',0)))>>20
PIC={}
def plafond(d):
    """La limite tenue par le système pour une tâche : le double de sa promesse, huit Go de plus au maximum ; TEST_MAX au moins pour un test, qui perdrait tout son temps à être rejoué. La file compte ce qu'elle prend vraiment."""
    return max(min(2*d['mem'],d['mem']+8192),TEST_MAX if nom_test(d['cmd']) else 0)
def au_pire(d,compte,i=None):
    """Le plus haut qu'une tâche ait jamais pris, sans le tiers de plus ; ce qui est compté si on ne la connaît pas ; toute sa promesse si c'est Blender.
    La somme de ces plus hauts, tous atteints ensemble, doit tenir sous MEM_MAX."""
    L=PASSE.get(cle_passe(d)); h=PIC.get(i,[0])[0]; return max(h,min(d['mem'],max(x[1] for x in L))) if L and not grimpe(d) else max(h,compte)
def compte(i,d):
    """Mémoire comptée pour une tâche en cours : ce qu'elle a pris les fois d'avant, ou sa promesse ; puis après deux minutes son plus haut réel et un tiers de plus, sans dépasser la promesse.
    Celle qui dépasse sa promesse compte pour ce qu'elle prend."""
    t=time.time()
    try: age=t-os.stat(f'{ENC}/{i}').st_mtime
    except OSError: age=0
    p=PIC.setdefault(i,[0,0])
    if t-p[1]>2: p[:]=[max(p[0],memoire_de(i,os.path.dirname('/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1]))),t]
    if grimpe(d) or p[0]>d['mem']: return max(d['mem'],min(plafond(d),int(1.1*p[0])))
    return max(memoire_prevue(d),p[0]) if age<120 or d['genre']=='import' or not p[0] else min(d['mem'],max(512,int(1.3*p[0])))
USAGE={}
def compte_fils(i,d):
    """Pareil pour les fils : la promesse, puis après deux minutes l'usage réel de la dernière minute et un tiers de plus. Celle qui dépasse sa promesse compte pour ce qu'elle prend vraiment."""
    t=time.time(); u=USAGE.setdefault(i,[t,None,None])   # date, compteur, usage lissé
    if u[1] is None or t-u[0]>=10:
        z=re.search(r'usage_usec (\d+)',lire(os.path.dirname('/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1])+f'/jeu-{i}.service/cpu.stat','') or '')
        if z:
            c=int(z[1])/1e6
            if u[1] is not None: n=(c-u[1])/(t-u[0]); u[2]=n if u[2] is None else .6*u[2]+.4*n if SERRE[0] else max(n,.8*u[2]+.2*n)   # machine pleine : monte aussitôt, redescend lentement
            u[0],u[1]=t,c
    try: age=t-os.stat(f'{ENC}/{i}').st_mtime
    except OSError: age=0
    if SERRE[0]: return max(fils_prevus(d),u[2] or 0) if age<60 or u[2] is None or d['genre']=='import' else max(.2,1.05*u[2])   # sans arrondi : dix tâches arrondies vers le haut laissaient cinq fils dormir
    vrai=int((u[2] or 0)+.99)
    return max(fils_prevus(d),vrai) if age<120 or u[2] is None or d['genre']=='import' else max(vrai,min(d['fils'],max(1,int(1.15*u[2]+.99))))
ECLAIRS=[]
def eclair(d):
    """Vérification éclair : un nom de file/eclairs, un fil, 2 Go et cinq minutes au plus. Elle passe devant les essais, deux à la fois."""
    return d['genre']=='tache' and d['nb']==1 and d['proprietaire'] in ECLAIRS and d['fils']<=1 and d['mem']<=2048 and d['duree']<=300
PERMIS=[]
def en_direct(n): return os.path.isdir(os.path.dirname('/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1])+f'/jeu-direct-{n}.service')
def permis(d): return any(d.get('branche','').startswith(m) or d['proprietaire'].startswith(m) for m in PERMIS)
def est_test(d): return d['genre']=='tache' and not seule(d) and not d.get('premiere') and d.get('prio',1)!=0
APRES=[]   # file/apres : numéros des chantiers en pause, servis après tout le reste, dans l'ordre voulu
DABORD,PR=[],set()   # file/pr-dabord : numéros, branches ou agents, dans l'ordre voulu ; file/pr : branches dont la PR est ouverte, écrit depuis le PC
VIEUX=5400   # une demande qui attend depuis plus de 90 minutes monte d'un groupe
def base_branche(b): return re.sub(r'(-\d+)+$','',b or '')
def essai(d): return d['cmd'][:1]==['jeu-test'] or bool(re.search(r'(^|[/_])tests?([_./-]|$)|diag|(^|/)essai[\w-]*\.(sh|gd|py)(\s|$)',' '.join(d['cmd'])))
def rang(prio,d,premiers):
    """0 : lot de l'intégrateur ; 0,4 : vérifications éclair ; 1 : tests d'une branche dont la PR est ouverte, d'abord ceux de file/pr-dabord ;
    2 : mises au point ; 3 : images et fabrications, d'abord les sujets de file/premiers (la galerie) ; 4 : tests des autres branches. Dans un groupe, premier arrivé, premier servi."""
    n=next((n for n,m in enumerate(APRES) if d['id'].startswith(m) or (d.get('lot') or '').startswith(m)),None)
    if n is not None: return 5+n/1000   # même vieille, ou déposée par l'intégrateur, elle attend
    if d['genre']=='tache' and prio=='0': return 0
    if eclair(d): return .4
    b,p=d.get('branche') or '',d['proprietaire']
    n=next((n for n,m in enumerate(DABORD) if d['id'].startswith(m) or (d.get('lot') or '').startswith(m) or essai(d) and (b.startswith(m) or p.startswith(m))),None)
    if n is not None: return 1+n/100
    if (essai(d) or d.get('premiere')) and base_branche(b) in PR: return 1.5
    g=2 if d.get('premiere') else 4 if est_test(d) else 3
    if time.time()-d['depose']>VIEUX: return 1.5 if g==2 else g-1
    return 3.5 if g==3 and not any(m in p for m in premiers) else g
CAUSE=[0]
CHARGE='journal/charge.tsv'; CHARGE_COLONNES=('tâches en cours','demandes en attente','mémoire réelle au plus haut, Go','fils pris par nous','fils pris par les autres','attente du processeur, %','Go libres sur le disque','autres : calculs','autres : noyau')
RELEVE=[0,0,0]; DUREES=[]   # date, puis secondes de calcul et de noyau hors de notre tranche
def relever(att,enc):
    """Une ligne toutes les trente secondes dans journal/charge.tsv ; la mémoire est lue toutes les deux secondes et son plus haut est gardé."""
    t=time.time()
    if t-RELEVE[1]<2: return
    RELEVE[1]=t; RELEVE[2]=max(RELEVE[2],reel_total())
    if t-RELEVE[0]<30 or not (att or enc): return
    p=re.search(r'some avg10=([\d.]+)',lire('/proc/pressure/cpu','') or ''); x=[int(v)/100 for v in open('/proc/stat').readline().split()[1:9]]; g=os.path.dirname('/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1])
    z=dict(l.split() for l in lire(g+'/cpu.stat').splitlines()); n=[t,x[0]+x[1]-int(z['user_usec'])/1e6,x[2]+x[5]+x[6]-int(z['system_usec'])/1e6]; v=[(b-a)/(t-DUREES[0]) if DUREES else 0 for a,b in zip(DUREES or n,n)][1:]; DUREES[:]=n
    with open(CHARGE,'a') as f: f.write('\t'.join((f'{t:.0f}',str(len(enc)),str(len(att)),f'{RELEVE[2]/1024:.1f}',f'{CPU[4]:.0f}',f'{FILS_MAX-CPU[2]:.0f}',p[1] if p else '0',f'{place()[0]/1e9:.0f}',*(f'{y:.1f}' for y in v)))+'\n')
    RELEVE[0]=t; RELEVE[2]=0
def noter_cause(mem,fils,maxi,quoi,texte=None):
    if time.time()-CAUSE[0]>5: CAUSE[0]=time.time(); ecrire('file/compte',texte+'\n' if texte else f'{mem[0]/1024:.0f} Go comptés sur {COMPTE_MAX//1024}, au pire {mem[1]/1024:.0f} sur {MEM_MAX//1024}, {fils:.0f} fils comptés sur {maxi} ({CPU[4]:.0f} vraiment pris) : {quoi}\n')
BLOQUEE={}   # depuis quand une demande est la première sans tenir : ce compte ne repart pas de zéro quand une autre passe un instant devant elle
def retenue(i): return time.time()-BLOQUEE[i] if i in BLOQUEE else 0
DERNIER={}   # dernier passage de chaque agent dans le couloir
def lancer(att,enc):
    dm,df,presse,maxi=directs(); dort=CPU[2]-CPU[4]-3   # fils que personne ne prend, moins trois : une tâche promet souvent plus qu'elle ne calcule
    if CPU[4]>0 and dort>0: maxi+=min(LIM['FILS_EN_PLUS'],int(.7*dort))
    if time.time()-PLEIN[1]>60:
        x=disque_plein(5e9 if PLEIN[0] else 0); PLEIN[1]=time.time()
        if bool(x)!=bool(PLEIN[0]): noter('DISQUE',x+' : seuls le lot de l\'intégrateur et les tâches en cours continuent' if x else 'assez de place, la file repart')
        PLEIN[0]=x
    if not att: return
    frein()
    reel=reel_total()
    if reel>REEL_MAX: noter_cause(0,0,maxi,'',f'{reel/1024:.0f} Go vraiment pris, plus aucun départ au-dessus de {REEL_MAX//1024}'); return
    ECLAIRS[:]=(lire('file/eclairs','') or '').split(); PERMIS[:]=(lire('file/permis','') or '').split(); pause=os.path.exists('file/pause-tests'); jusqu=(lire('file/pause-tests','') or '').strip()
    if pause and jusqu and not en_direct(jusqu): os.unlink('file/pause-tests'); pause=False; noter('TESTS DE BRANCHES',f'{jusqu} est fini : ils repartent seuls')
    premiers=(lire('file/premiers','') or '').split(); R={}; O=[]; devant=(lire('file/import-devant','') or '').split()
    APRES[:]=(lire('file/apres','') or '').split(); DABORD[:]=(lire('file/pr-dabord','') or '').split(); PR.clear(); PR.update(base_branche(x) for x in (lire('file/pr','') or '').split())
    for x in att:   # un import prend le rang de la demande la plus pressée qui l'attend
        d=dem(x.split('-',2)[2])
        if d['genre']=='tache': k=rang(x[0],d,premiers); R[d['cle']]=min(k,R.get(d['cle'],9)); O+=[] if pause and k>=1.5 and est_test(d) and not permis(d) else [(k,int(x.split('-',2)[1]),d['id'])]
    if time.time()-bloque_ordre[0]>5: bloque_ordre[0]=time.time(); ecrire('file/ordre.txt','\n'.join(o[2] for o in sorted(O)))   # la place de chacun, qu'il puisse partir tout de suite ou non
    while True:
        # marge : la tâche la plus loin de sa promesse peut y monter d'un coup
        M=[(compte(i,d),d['mem']) for i,d in enc.items()]; mem=dm+sum(c for c,_ in M)+max((p-c for c,p in M),default=0); H=[(au_pire(d,c,i),d['mem']) for (i,d),(c,_) in zip(enc.items(),M)]; pire=dm+sum(c for c,_ in H)+max((p-c for c,p in H),default=0); fils=df+sum(compte_fils(i,d) for i,d in enc.items()); C=[]; L=[]; FL={}
        for i,e in enc.items():
            if e['nb']>GROS_LOT: FL[e['lot']]=FL.get(e['lot'],0)+compte_fils(i,e)
        vite=[i for i in enc if os.path.exists(f'{TAC}/{i}/couloir')]; dedans={enc[i]['proprietaire'] for i in vite}; imports=sum(d['genre']=='import' for d in enc.values())
        for x in list(att):
            prio,n,i=x.split('-',2)
            if not os.path.exists(f'{ATT}/{x}'): att.remove(x); continue
            d=dem(i)
            if d['genre']=='tache' and d['cle'] and not os.path.exists(f"{IMP}/{d['cle']}/ok"):
                if any(('import-'+d['cle']) in k for k in list(enc)+att): continue
                os.unlink(f'{ATT}/{x}'); att.remove(x); finir(i,76,'calcul : import raté, son texte est dans : calcul sortie '+max((k for k in os.listdir(TAC) if k.startswith('import-'+d['cle'])),default='?')); continue
            if d['limite'] and sum(e['lot']==d['lot'] for e in enc.values())>=d['limite']: continue
            k=-1 if d['genre']=='import' and d['cle'] in devant else R.get(d['cle'],4) if d['genre']=='import' else rang(prio,d,premiers)
            if d['genre']=='import' and k>0 and imports>=LIM['IMPORTS_MAX']: continue
            if k>0 and (PLEIN[0] or FREIN[0]): continue
            if k==.4 and d['genre']=='tache' and sum(eclair(e) for e in enc.values())>=2: continue
            assez=1<=k<5 and d['genre']=='tache' and sum(e['proprietaire']==d['proprietaire'] and e['genre']=='tache' and j not in vite for j,e in enc.items())>=PAR_AGENT   # tant de tâches à la fois par agent, plus une dans le couloir ; file/apres ne prend que les restes, sans autre limite
            rapide=k>=1 and len(vite)<PLACES and d['proprietaire'] not in dedans and court(d) and k<5
            if assez and not rapide: continue
            if k<=0 and d['nb']>GROS_LOT and FL.get(d['lot'],0)>=maxi*LIM['PART_GROS_LOT']/100 and not any(d['lot'].startswith(m) for m in DABORD): k=4.5   # sauf si son numéro est dans file/pr-dabord ; une passe complète garde sa part ; au-delà, elle ne prend que ce que les autres demandes laissent
            if k>=1.5 and d.get('premiere') and sum(bool(e.get('premiere')) for e in enc.values())>=LIM['PREMIERES_MAX']: continue
            if pause and k>=1.5 and est_test(d) and not permis(d): continue   # tests des branches gardés en file, sans partir
            o=ordre_dans_le_rang(d,n)   # les lots dans leur ordre d'arrivée ; dans un lot, ses courts avant ses longs
            if rapide: L.append((k,o,int(n),x,i,d))
            if not assez: C.append((k,o,int(n),x,i,d))
        if not C: bloque[0]=None
        if not C and not L: noter_cause((mem,pire),fils,maxi,f'ce qui attend n\'a pas le droit de partir ({PAR_AGENT} par agent, import pas encore fait, pause ou frein)'); return
        def tient(c,couloir=False):
            k,d=c[0],c[5]; garde=0 if couloir or k<1 or retenue(c[4])>300 else max(0,PLACES-(k<1.5)-len(vite))   # deux fils et 1 Go par place libre du couloir ; file/pr-dabord peut prendre la troisième
            # une tâche plus large que la place du moment part quand même, dès que la moitié des fils est libre
            v=memoire_prevue(d); return mem+v+1024*garde<=COMPTE_MAX and pire+au_pire(d,v)+1024*garde<=MEM_MAX and fils+min(fils_prevus(d),max(2,maxi//2))+(1 if SERRE[0] else 2)*garde<=(FILS_MAX if k<0 else maxi)   # le lot aussi : les autres calculs du serveur gardent ce qu'ils prennent ; seul l'import du nouveau main, dix secondes, n'attend pas
        S=sorted(C,key=lambda c:c[:3]); tete=S[0] if S and S[0][0]<1.5 else None   # le lot, les éclairs et file/pr-dabord passent avant le couloir
        if tete and bloque[0]!=tete[4] and not tient(tete): bloque[:]=[tete[4],time.time()]
        if S and not tient(S[0]) and (S[0][4] not in BLOQUEE or retenue(S[0][4])>900): BLOQUEE[S[0][4]]=time.time()   # dix minutes de garde au plus, puis les autres repassent
        attend=tete and (retenue(tete[4])>300 or retenue(tete[4])>180 and len(vite)>=2)   # au bout de cinq minutes, plus personne ne passe devant : la place se fait en une minute ou deux
        # le couloir, à tour de rôle entre agents : celui qui n'y est pas passé depuis le plus longtemps
        choix=min(L,key=lambda c:(DERNIER.get(c[5]['proprietaire'],0),*c[:3])) if L else None; passe=bool(choix) and not attend and not (tete and tient(tete)) and tient(choix,True)
        if not passe and not S: return
        if not passe: choix=S[0]
        if not passe and not tient(choix):
            i,d=choix[4:]
            if bloque[0]!=i: bloque[:]=[i,time.time()]
            elif bloque[1] and time.time()-bloque[1]>300: bloque[1]=0; noter('FILE PLEINE',f"{d['proprietaire']} attend depuis 5 minutes",f'{mem//1024} Go promis',f'{fils:.0f} fils pris sur {maxi}',f'{len(att)} en attente')
            # trois minutes durant, une plus petite qui tient passe devant ; ensuite on garde la place pour la première
            choix=next((c for c in S[1:] if tient(c)),None) if retenue(i)<180 else None
            if not choix:
                t=S[0]; v=memoire_prevue(t[5]); g=1024*max(0,PLACES-len(vite)); noter_cause((mem,pire),fils,maxi,('la mémoire' if mem+v+g>COMPTE_MAX or pire+au_pire(t[5],v)+g>MEM_MAX else 'le processeur')+f" retient la première, {t[4]} ({t[5]['proprietaire']}, {memoire_prevue(t[5])} Mo et {fils_prevus(t[5]):.0f} fils prévus)"); return
        k,*_,x,i,d=choix
        if S and choix[4]==S[0][4]: bloque[0]=None
        BLOQUEE.pop(i,None)
        for j in [j for j in BLOQUEE if not os.path.isdir(f'{TAC}/{j}') or os.path.exists(f'{TAC}/{j}/code')]: del BLOQUEE[j]
        if subprocess.run(['bin/tranche']).returncode: noter('FILE BLOQUÉE','la limite de mémoire n\'est pas en place, rien ne part'); time.sleep(20); return
        os.rename(f'{ATT}/{x}',f'{ENC}/{i}'); os.utime(f'{ENC}/{i}'); att.remove(x); enc[i]=d
        if passe: open(f'{TAC}/{i}/couloir','w').close(); DERNIER[d['proprietaire']]=time.time()
        r=subprocess.run(['systemd-run','--user','--quiet','--collect',f'--unit=jeu-{i}','--slice=jeu.slice','-p',f"MemoryMax={plafond(d)}M",'-p','MemorySwapMax=0','-p',f"CPUWeight={600 if k<=0 else 400 if k<4 else 200}",'-p','OOMPolicy=continue','-p','LimitCORE=1','-p','TimeoutStopSec=8','-p',f'WorkingDirectory={J}',
            '-p',f'StandardOutput=append:{J}/{TAC}/{i}/sortie.txt','-p',f'StandardError=append:{J}/{TAC}/{i}/sortie.txt','--','/usr/bin/python3','-I',J+'/bin/jeu.py','executer',i],capture_output=True,text=True)
        if r.returncode: open(f'{TAC}/{i}/sortie.txt','a').write('calcul : lancement refusé par systemd : '+r.stderr); ecrire(f'{TAC}/{i}/code_brut','75')
        elif d['nb']<=5 or d['genre']=='import': noter('PARTIE',d['proprietaire'],d['nom'],f"{d['mem']} Mo promis",f"{d['fils']} fils",i)
def nettoyer(att,enc):
    t=time.time(); actifs=set(enc)|{x.split('-',2)[2] for x in att}; ph=set()
    for i in actifs: d=dem(i); ph|={d['photo']}|{a[0] for a in d['avec']}
    def age(p):   # disparu entre-temps : rien à faire
        try: return t-os.lstat(p).st_mtime
        except FileNotFoundError: return 0
    def oter(p): effacer(p) if os.path.isdir(p) and not os.path.islink(p) else os.unlink(p)
    plein=bool(disque_plein(50e9)); garde=300 if plein else 1800; tourne={d['photo'] for d in enc.values()}|{a[0] for d in enc.values() for a in d['avec']}; reste=[]
    def essayer(f,p):   # un dossier récalcitrant ne bloque pas le ménage, et le ménage ne bloque pas la file : trois secondes par passage
        if time.time()-t>3: reste.append(p); return
        try: f(p)
        except Exception as e: print(time.strftime('%d/%m %T'),'ménage :',p,repr(e),flush=True)
    def oter_photo(q):
        f=verrou(q+'.verrou',bloque=False) if ARBRE.match(os.path.basename(q)) else open('/dev/null')
        if f:
            if time.time()-os.lstat(q).st_mtime>garde: oter(q)
            f.close()
    # seulement les noms que la file a donnés : ce qu'un agent pose à la main reste
    for p in os.listdir(PHO):
        q=f'{PHO}/{p}'
        # une version git qu'une tâche attend encore se refait toute seule à son départ : seules celles qui tournent sont gardées
        if p.endswith('.verrou') or not re.match(r'^([0-9a-f]{40}|\d{6}-.*)$',p.removesuffix('.tmp')) or q in tourne or (q in ph and not ARBRE.match(p)): continue
        if age(q)>garde: essayer(oter_photo,q)
    for i in os.listdir(TAC):
        T=f'{TAC}/{i}'
        if i in actifs or not re.match(r'^(\d{6}|import)-',i) or not os.path.exists(T+'/code') or not os.path.exists(T+'/demande.json'): continue
        if os.path.exists(T+'/garder'): D.pop(i,None); continue   # calcul garder : ni ses fichiers ni son texte ne partent
        a=age(T+'/code'); nb=dem(i)['nb']; D.pop(i,None)
        if a>7*86400: essayer(effacer,T); continue
        for s in ('travail',)+(('haut','maison','tmp','retour') if a>86400 or a>1800 and (nb>5 or i.startswith('import-') or os.path.exists(T+'/pris')) else ()):
            if os.path.lexists(f'{T}/{s}'): essayer(effacer,f'{T}/{s}')
        for s in ('haut/.godot','retour') if a>3600 else ():   # cache de Godot, et copie déjà envoyée : ni l'un ni l'autre n'est un résultat
            if os.path.lexists(f'{T}/{s}') and age(f'{T}/{s}')>3600: essayer(effacer,f'{T}/{s}')
    for l in os.listdir(LOT):
        if re.match(r'^\d{6}-',l) and not os.path.exists(f"{LOT}/{re.sub(r'[.](json|lu|garder)$','',l)}.garder") and age(f'{LOT}/{l}')>7*86400: essayer(oter,f'{LOT}/{l}')
    # file/pr-dabord et file/apres : un numéro fini s'en va tout seul
    v=verrou('file/listes.lock',bloque=False)
    if v:
        viv=[(i,dem(i).get('lot') or '') for i in actifs]
        for f in ('file/pr-dabord','file/apres'):
            w=(lire(f,'') or '').split(); z=[x for x in w if not re.match(r'^\d{6}$',x) or any(i.startswith(x) or l.startswith(x) for i,l in viv)]
            if z!=w: ecrire(f,' '.join(z)+'\n')
        v.close()
    k=sorted((x for x in os.listdir(IMP) if os.path.exists(f'{IMP}/{x}/ok')),key=lambda x:-os.stat(f'{IMP}/{x}/ok').st_mtime); u={dem(i)['cle'] for i in actifs}
    for x in k[12:]:   # un import se refait en dix secondes : sans usage depuis une heure, il part
        if x not in u and age(f'{IMP}/{x}/ok')>(1200 if plein else 3600): essayer(effacer,f'{IMP}/{x}')
    for x in os.listdir('file/jetons') if os.path.isdir('file/jetons') else ():
        if age(f'file/jetons/{x}')>2*86400: essayer(oter,f'file/jetons/{x}')
    for e in os.listdir(ESP):
        if age(f'{ESP}/{e}')>10*86400: essayer(oter,f'{ESP}/{e}')
    return bool(reste)
MESURE=[0]
def demander_mesure():
    """Toutes les dix minutes, la place vraiment prise par notre dossier, dans une petite unité à part : la file n'attend pas."""
    if time.time()-MESURE[0]<600: return
    MESURE[0]=time.time(); subprocess.run(['systemd-run','--user','--quiet','--collect','--unit=jeu-file-mesure','--slice=jeu.slice','-p','MemoryMax=1500M','-p','MemorySwapMax=0','-p','CPUWeight=30','-p','RuntimeMaxSec=1500','-p',f'WorkingDirectory={J}','--','/usr/bin/python3','-I',J+'/bin/jeu.py','mesurer'],stderr=subprocess.DEVNULL)
def jumeaux():
    """Toutes les deux heures, au-delà de 75 Go : les fichiers identiques partagent leur place (bin/jumeaux.py). Rien n'est effacé ni changé."""
    m='file/jumeaux'
    if place()[1]<75e9 or os.path.exists(m) and time.time()-os.stat(m).st_mtime<7200: return
    ecrire(m,heure().strftime('%d/%m %H:%M')+'\n'); subprocess.run(['systemd-run','--user','--quiet','--collect','--unit=jeu-file-jumeaux','--slice=jeu.slice','-p','MemoryMax=2G','-p','MemorySwapMax=0','-p','CPUWeight=20','-p','Nice=19','-p','RuntimeMaxSec=1800','-p',f'WorkingDirectory={J}','--setenv=JEU_UNITE=1',
        '-p',f'StandardOutput=append:{J}/file/jumeaux.txt','-p',f'StandardError=append:{J}/file/jumeaux.txt','--',J+'/bin/cage','/usr/bin/python3','-I',J+'/bin/jumeaux.py'],stderr=subprocess.DEVNULL)
def mesurer():
    """Compte chaque morceau du disque une seule fois, même partagé entre plusieurs copies. « btrfs filesystem du » s'arrête au premier
    dossier fermé, et la couche de travail en laisse : d'où ce compte à la main. Aucun lien n'est suivi, rien n'est lu hors d'ici."""
    vus=set(); n=0; pile=[J]; tampon=bytearray(32+56*128); t0=time.time()
    while pile:
        try: L=list(os.scandir(pile.pop()))
        except OSError: continue
        for e in L:
            try:
                if e.is_dir(follow_symlinks=False): pile.append(e.path); continue
                if not e.is_file(follow_symlinks=False): continue
                f=os.open(e.path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NOATIME)
            except OSError: continue
            try:
                o=0
                while True:
                    struct.pack_into('=QQIIII',tampon,0,o,2**64-1-o,0,0,128,0); fcntl.ioctl(f,0xC020660B,tampon); k=struct.unpack_from('=I',tampon,20)[0]; g=1
                    for i in range(k):
                        l,ph,lg,_,_,g=struct.unpack_from('=QQQQQI',tampon,32+56*i); o=l+lg
                        if g&0x200: n+=lg
                        elif ph not in vus: vus.add(ph); n+=lg
                    if not k or g&1: break
            except OSError: pass
            finally: os.close(f)
    ecrire('file/place',f"{n} {heure().strftime('%H:%M')}"); print(f'{n/1e9:.1f} Go, {len(vus)} morceaux, {time.time()-t0:.0f} s')

# ---------- exécuter ----------
ETC='ld.so.cache ld.so.conf ld.so.conf.d ssl pki crypto-policies fonts alternatives localtime vulkan drirc hosts nsswitch.conf host.conf gai.conf magic mime.types ImageMagick-7'.split()
def cage(d,T):
    M=d['maison_pc']; B=J+'/bin/dans-cage'
    if not re.match(r'^/home/[a-z0-9_-]+$',M) or J.startswith(M+'/'): sys.exit('dossier personnel du PC refusé')
    a=['bwrap','--die-with-parent','--new-session','--unshare-user','--unshare-pid','--unshare-ipc','--unshare-uts','--unshare-cgroup-try','--hostname','calcul','--ro-bind','/usr','/usr']
    for x,y in (('usr/bin','/bin'),('usr/sbin','/sbin'),('usr/lib','/lib'),('usr/lib64','/lib64')): a+=['--symlink',x,y]
    for f in ETC: a+=['--ro-bind-try','/etc/'+f,'/etc/'+f]
    a+=['--ro-bind',os.path.realpath('/etc/resolv.conf'),'/etc/resolv.conf'] if d['reseau'] else ['--unshare-net']
    ecrire(T+'/passwd',f'jeu:x:{os.getuid()}:{os.getgid()}:jeu:{M}:/bin/bash\n'); a+=['--ro-bind',T+'/passwd','/etc/passwd','--ro-bind',J+'/etc/group','/etc/group']
    a+=['--proc','/proc','--dev','/dev','--tmpfs','/run','--bind',T+'/tmp','/tmp','--bind',T+'/maison',M]
    for r in ('outils','depot','bin',BAN): a+=['--ro-bind',f'{J}/{r}',f'{J}/{r}']
    if d['ici']: a+=['--bind',f"{J}/agents/{d['ici']}",f"{J}/agents/{d['ici']}"]
    for p,x in d['avec']: a+=['--ro-bind',f'{J}/{p}',x]
    ou=f"{J}/agents/{d['ici']}" if d['ici'] else M
    if d['photo']:
        ou=d['dossier_pc']; a+=['--overlay-src',f"{J}/{d['photo']}"]
        if d['genre']=='tache' and d['cle']: a+=['--overlay-src',f"{J}/{IMP}/{d['cle']}/couche"]; os.utime(f"{IMP}/{d['cle']}/ok")
        a+=['--overlay',T+'/haut',T+'/travail',ou]
    n=str(d['fils']); env=dict(HOME=M,PATH=f'{B}:{J}/outils/python/bin:/usr/bin',LANG='C.UTF-8',TERM='dumb',TMPDIR='/tmp',XDG_RUNTIME_DIR='/run',USER='jeu',CALCUL='1',JEU=J,BANQUE=f'{J}/{BAN}',FILS=n,MEMOIRE_MO=str(d['mem']),
        OMP_NUM_THREADS=n,OPENBLAS_NUM_THREADS=n,LP_NUM_THREADS=n,PYTHONUNBUFFERED='1',PYTHONDONTWRITEBYTECODE='1'); env.update(d['env'])
    a+=['--chdir',ou,'--clearenv']
    for k,v in env.items(): a+=['--setenv',k,v]
    return a+['--']
def executer(i):
    T=f'{J}/{TAC}/{i}'; vie=verrou(T+'/vie'); d=dem(i)
    for s in ('haut','travail','maison/.local/share/mon-jeu-tools','maison/.cache/mon-jeu-tests','tmp'): os.makedirs(f'{T}/{s}',exist_ok=True)
    o=f'{T}/maison/.local/share/mon-jeu-tools/'
    for l in ('godot-tour','gltfpack','Godot_v4.8-stable_linux.x86_64'): os.symlink(f'{J}/bin/dans-cage/{l}',o+l)
    for l in ('calcul.lock','calcul-2.lock','calcul-3.lock'): open(o+l,'a').close()
    # sa copie a pu être effacée pendant l'attente : refaite dans la cage, d'après le dépôt d'ici
    if d['photo'] and not os.path.isdir(d['photo']) and subprocess.run(['bin/cage','/usr/bin/python3','-I',J+'/bin/jeu.py','refaire',os.path.basename(d['photo'])],env=dict(os.environ,JEU_UNITE='1')).returncode:
        print('calcul : la copie de cette version n\'a pas pu être refaite, redépose la demande',flush=True); ecrire(T+'/code_brut','75'); return
    cmd=d['cmd']
    if d['genre']=='import':
        k=[x for x in os.listdir(IMP) if os.path.exists(f'{IMP}/{x}/ok')]
        if k: b=max(k,key=lambda x:os.stat(f'{IMP}/{x}/ok').st_mtime); print('import : part de',b,flush=True); subprocess.run(['cp','-a','--reflink=auto',f'{IMP}/{b}/couche/.godot',T+'/haut/'],check=True)
        cmd=['godot','--headless','--path','.','--import']
    t=time.time(); p=subprocess.Popen(cage(d,T)+cmd,stdin=subprocess.DEVNULL); fin=[]
    signal.signal(signal.SIGTERM,lambda *_:(fin.append(130 if os.path.exists(T+'/arret') else 137),p.kill()))
    try: c=p.wait(d['duree'])
    except subprocess.TimeoutExpired: p.kill(); p.wait(); c=124; print(f"calcul : arrêté, durée maximale de {d['duree']} s dépassée",flush=True)
    if fin: c=fin[0]
    c=128-c if c<0 else c
    g='/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1]   # les compteurs de notre propre tâche, rien d'autre
    ev=dict(l.split() for l in (lire(g+'/memory.events','') or '').splitlines()); pic=int(lire(g+'/memory.peak','0') or 0)>>20
    if int(ev.get('oom_kill',0)): c=143; print(f"calcul : tué, plus de {plafond(d)} Mo de mémoire, le double de la promesse ou huit Go de plus (demander plus avec --memoire)",flush=True)
    cpu=int(re.search(r'usage_usec (\d+)',lire(g+'/cpu.stat','usage_usec 0'))[1])/1e6
    ecrire(T+'/mesures.json',json.dumps(dict(cpu_s=round(cpu,1),duree=round(time.time()-t,1),memoire_mo=pic,tue_memoire=bool(int(ev.get('oom_kill',0))),attente=round(t-d['depose'],1),code=c)))
    if d['genre']=='import':
        if c==0 and os.path.isdir(T+'/haut/.godot/imported'):
            q=f"{IMP}/{d['cle']}"; effacer(q); os.makedirs(q); os.rename(T+'/haut',q+'/couche'); open(q+'/ok','w').close()
        elif c==0: c=77; print('calcul : import sans résultat',flush=True)
    ecrire(T+'/code_brut',str(c))

# ---------- suivre ----------
def parti():
    r,_,_=select.select([0],[],[],0); return bool(r) and not os.read(0,64)
def dire(*x): print(*x,file=sys.stderr,flush=True)
def attendre(i,o=0):
    T=f'{TAC}/{nom(i)}'
    if not os.path.exists(T+'/sortie.txt'): dire(f'calcul : aucune tâche ne s\'appelle {i}'); sys.exit(66)
    f=open(T+'/sortie.txt','rb'); f.seek(int(o)); dit=0; t0=time.time(); vu=False
    while True:
        c=lire(T+'/code'); b=f.read(1<<20)
        while b: sys.stdout.buffer.write(b); sys.stdout.buffer.flush(); b=f.read(1<<20)
        if c is not None: dire('\nCALCUL_FIN',c,json.dumps(dict(mesures(i),produits=produits(i)))); recu(dem(i)['lot']); return
        if parti(): return
        if not vu and os.path.exists(f'{ENC}/{i}'): vu=True; dire('calcul : partie')
        if not vu and time.time()-dit>30:
            a=(lire('file/ordre.txt','') or '').split(); e=len(os.listdir(ENC))
            if time.time()-t0>29: dit=time.time()+min(270,time.time()-t0); dire(f'calcul : en attente, {a.index(i)} demande(s) devant, {e} en cours' if i in a else 'calcul : en attente, les tests de branches passeront après le lot 13 et les images' if os.path.exists('file/pause-tests') and i not in a else f'calcul : en attente de son import, {e} tâche(s) en cours')
        time.sleep(.2)
def produits(i,n=30):
    h=f'{TAC}/{i}/haut'; L=[]
    for d,ds,fs in os.walk(h):
        ds[:]=[x for x in ds if x not in ('.godot','__pycache__')]
        L+=[os.path.relpath(os.path.join(d,f),h) for f in fs if stat.S_ISREG(os.lstat(os.path.join(d,f)).st_mode)]
        if len(L)>n: break
    return sorted(L)[:n]
def attendre_lot(l):
    q=lire(f'{LOT}/{nom(l)}.json')
    if not q: dire(f'calcul : aucun lot ne s\'appelle {l}'); sys.exit(66)
    ids=json.loads(q)['ids']; vus=set()
    while len(vus)<len(ids):
        for i in ids:
            if i in vus or (c:=lire(f'{TAC}/{i}/code')) is None: continue
            vus.add(i); m=mesures(i); print(f"{'VERT ' if c=='0' else 'ANNULÉ' if c=='130' else 'TUÉ MÉMOIRE' if c=='143' else 'ROUGE'} {i.split('-',1)[1]} code={c} {round(m.get('duree',0))}s {m.get('memoire_mo',0)}Mo  [{len(vus)}/{len(ids)}]",flush=True)
        if parti(): return
        time.sleep(.5)
    a=avance(l); dire('CALCUL_FIN',1 if a['rouges'] else 143 if a['tues'] else 0,json.dumps(a)); recu(l)
def tenu(g):
    """La limite que le système tient vraiment pour nous : la plus basse de notre tranche et de celles qui la contiennent."""
    L=[]
    while g.strip('/'): L.append(lire(f'/sys/fs/cgroup{g}/memory.max','max').strip()); g=os.path.dirname(g)
    L=[int(x) for x in L if x.isdigit()]; return f'{min(L)/2**30:.1f}' if L else 'aucune limite'
def charge(minutes='60'):
    """Ce que la file a vraiment fait tourner : le relevé que le répartiteur écrit toutes les trente secondes."""
    t=time.time()-60*float(minutes); L=[l.split('\t') for l in (lire(CHARGE,'') or '').splitlines()]; L=[([float(x) for x in l[1:]]+[0,0])[:len(CHARGE_COLONNES)] for l in L if l[0].replace('.','').isdigit() and float(l[0])>t]
    if not L: print('aucun relevé sur cette durée'); return
    print(f'{len(L)} relevés, une ligne toutes les trente secondes'); 
    for k,n in enumerate(CHARGE_COLONNES): c=[l[k] for l in L]; print(f'  {n:<34} moyenne {sum(c)/len(c):7.1f}   bas {min(c):7.1f}   haut {max(c):7.1f}')
def cout(l):
    """Ce qu'un lot demande de calcul : mesuré pour ses tests finis, d'après leurs cinq dernières fois pour les autres."""
    q=json.loads(lire(f'{LOT}/{nom(l)}.json') or 'null') or sys.exit('calcul : lot introuvable : '+l); charger_passe(); F=[]; R=[]
    for i in q['ids']:
        m=mesures(i); c=lire(f'{TAC}/{i}/code')
        if c is not None and m.get('duree'): F.append((m['cpu_s'],m['duree'],m['memoire_mo'],dem(i)['nom']))
        elif c is None: x=sorted(PASSE.get(cle_passe(dem(i)),[]),key=lambda x:x[0]*x[2]); y=x[len(x)//2] if x else (60,1500,1.3); R.append((y[0]*y[2],y[0],y[1],dem(i)['nom']))
    for t,L in (('finis',F),('prévus',R)):
        if L: print(f"{len(L)} tests {t} : {sum(x[0] for x in L)/3600:.1f} h de calcul, {sum(x[1] for x in L)/3600:.1f} h mises bout à bout, le plus long {max(x[1] for x in L)/60:.0f} min ({max(L,key=lambda x:x[1])[3]})")
    n=sum(x[0] for x in F+R); g=max(x[1] for x in F+R)
    for f in (24,36,46): print(f'  seul sur {f} fils : {max(n/f,g)/60:.0f} min environ')
def rouges(l):
    """Les rouges d'un lot, avec la première ligne qui le dit."""
    for i in json.loads(lire(f'{LOT}/{nom(l)}.json') or '{"ids":[]}')['ids']:
        c=lire(f'{TAC}/{i}/code')
        if c in (None,'0','130'): continue
        L=[x.strip() for x in (lire(f'{TAC}/{i}/sortie.txt','') or '').splitlines()]; k=[x for x in L if re.search(r'[ée]chec|SCRIPT ERROR|calcul : (tué|arrêté)',x,re.I)]; print(f"{dem(i)['nom']} code {c} {mesures(i).get('duree',0):.0f} s ({i[:6]}) : {(k or L[-1:] or [''])[0][:220]}")
def etat():
    a=[x.split('-',2)[2] for x in sorted(os.listdir(ATT))]; e=sorted(os.listdir(ENC)); d=[dem(i) for i in e]
    g=subprocess.run(['systemctl','--user','show','jeu.slice','-p','ControlGroup','--value'],capture_output=True,text=True).stdout.strip(); z=dict(l.split() for l in (lire(f'/sys/fs/cgroup{g}/memory.stat','') or '').splitlines()); reel=(int(z.get('anon',0))+int(z.get('shmem',0)))>>30   # sans le cache de fichiers, que le système reprend quand il veut
    print(f"Mémoire : {reel} Go utilisés sur {MEM_TOUT//1024} (le système tient {tenu(g)}), plus aucun départ au-dessus de {REEL_MAX//1024} ({sum(x['mem'] for x in d)//1024} Go promis aux tâches de la file, plus la part du lot de l'intégrateur)")
    l,n=place(); print(f"Disque : {n/1e9:.0f} Go pour nous, {l/1e9:.0f} Go libres ({DISQUE_MIN/1e9:.0f} au moins)"+('   PLEIN, la file attend' if disque_plein() else ''))
    l=int(lire('file/fils-libres','0') or 0); print(f"Processeur : {sum(x['fils'] for x in d)} fils promis ; notre part en ce moment : {max(l,FILS_MIN)} sur {FILS_MAX}, tâches en cours et lot compris, le reste sert aux autres calculs du serveur"+(f"\nPROCESSEUR TROP DEMANDÉ ({(lire('file/frein','') or '').strip()}) : aucun nouveau départ, sauf le lot" if os.path.exists('file/frein') else ''))
    x=subprocess.run(['systemctl','--user','list-units','--no-legend','--plain','jeu-direct-*'],capture_output=True,text=True).stdout
    if x: print('Lancé en direct, hors de la file :',', '.join(l.split()[0][11:-8] for l in x.splitlines()))
    if lire('file/compte') and a: print('Ce qui limite :',lire('file/compte').strip())
    print(f'\nEn cours : {len(e)}'); gros={}
    for i,x in zip(e,d):
        if x['nb']>5 and x['lot']: gros[x['lot']]=gros.get(x['lot'],0)+1
        else: print(f"  {x['proprietaire']:<28} {x['nom']:<30} depuis {round(time.time()-os.stat(f'{ENC}/{i}').st_mtime)} s, {x['mem']} Mo promis, {memoire_de(i,'/sys/fs/cgroup'+g)} réels   ({i}){'  couloir' if os.path.exists(f'{TAC}/{i}/couloir') else ''}")
    for l,n in gros.items(): print(f"  {avance(l)['proprietaire']:<28} {n} tests du lot {l}")
    print(f'\nEn attente : {len(a)}'+(' (les tests de branches ne partent pas pour l\'instant, rien n\'est perdu)' if os.path.exists('file/pause-tests') else '')); qui={}
    for i in a: p=dem(i)['proprietaire']; qui[p]=qui.get(p,0)+1
    for p,n in qui.items(): print(f'  {p:<28} {n}')
    L=[avance(x[:-5]) for x in sorted(os.listdir(LOT)) if x.endswith('.json')]; L=[x for x in L if x['total']>5][-3:]
    if L: print('\nLots de tests :')
    for x in L: print(f"  {x['proprietaire']:<28} {phrase(x)}   ({x['lot']})")
def journal(o='fin'):
    f=open(JOURNAL,'a+b'); f.seek(0,2); n=f.tell(); f.seek(n if o=='fin' else max(0,n+int(o)) if int(o)<0 else min(int(o),n)); t=time.time()
    while not parti():
        b=f.readline()
        if b: sys.stdout.buffer.write(b'%d\t'%f.tell()+b); sys.stdout.flush(); t=time.time(); continue
        if time.time()-t>15: print(f'{f.tell()}\t',flush=True); t=time.time()   # signe de vie
        time.sleep(.4)
def complet(*L):
    """001411 ou 1411 : le nom entier de la tâche ou du lot qui porte ce numéro."""
    for x in L:
        x=nom(x)
        if re.match(r'^\d{1,6}$',x):
            n=x.zfill(6); k=[y for y in os.listdir(TAC) if y.startswith(n+'-') or re.match(rf'^import-[0-9a-f]+-{n}$',y)]+[y[:-5] for y in os.listdir(LOT) if y.startswith(n+'-') and y.endswith('.json')]
            if len(k)!=1: sys.exit(f'calcul : aucune demande ne porte le numéro {n}' if not k else 'calcul : plusieurs demandes portent ce numéro : '+', '.join(k))
            x=k[0]
        print(x)
def arreter(*L):
    cles=set()
    for x in L:
        x=x.removeprefix('jeu-direct-')
        if subprocess.run(['systemctl','--user','is-active','--quiet',f'jeu-direct-{nom(x)}.service']).returncode==0:
            subprocess.run(['systemctl','--user','stop','--no-block',f'jeu-direct-{x}.service']); noter('ARRÊTÉE À LA DEMANDE',x,'lancée en direct'); print('arrêt demandé :',x); continue
        q=lire(f'{LOT}/{nom(x)}.json'); ids=json.loads(q)['ids'] if q else [x]
        for i in ids:
            if not os.path.isdir(f'{TAC}/{nom(i)}') or os.path.exists(f'{TAC}/{i}/code'): continue
            open(f'{TAC}/{i}/arret','w').close()
            for y in [y for y in os.listdir(ATT) if y.split('-',2)[2]==i]:
                try: os.unlink(f'{ATT}/{y}'); cles.add(dem(i)['cle']); finir(i,130,'calcul : retirée de la file')
                except OSError: pass
            if os.path.exists(f'{ENC}/{i}'): subprocess.run(['systemctl','--user','stop','--no-block',f'jeu-{i}.service'])
        if q: noter('LOT ANNULÉ',json.loads(q)['proprietaire'],x)
        print('arrêt demandé :',x)
    if cles-{None}: oter_imports(cles-{None})
def retour():
    """Range dans taches/<id>/retour ce que l'agent veut : images en JPG (sauf brut), chemins gardés. Refuse au-delà de la limite."""
    q=json.loads(sys.stdin.readline()); i=nom(q['id']); T=f'{TAC}/{i}'; d=dem(i); M=d['maison_pc']; R=T+'/retour'; effacer(R); os.makedirs(R); L=[]
    for c in q['chemins']:
        ou=(d['dossier_pc'] if d['photo'] else f"{J}/agents/{d['ici']}" if d['ici'] else M); a=os.path.normpath(os.path.join(ou,c.replace('~',M,1) if c.startswith('~') else c))
        for racine,vrai in ((ou,T+'/haut' if d['photo'] else ou.replace(M,T+'/maison',1) if not d['ici'] else ou),(M,T+'/maison'),('/tmp',T+'/tmp')):
            if a==racine or a.startswith(racine+'/'): s=vrai+a[len(racine):]; break
        else: dire('hors de la tâche, laissé là-bas :',c); continue
        if not os.path.exists(s): dire('introuvable après la tâche (rien écrit là) :',c); continue
        rel=os.path.relpath(a,ou) if a==ou or a.startswith(ou+'/') else 'ABS'+a
        F=[(s,rel)] if os.path.isfile(s) else [(os.path.join(x,f),os.path.normpath(os.path.join(rel,os.path.relpath(os.path.join(x,f),s)))) for x,ds,fs in os.walk(s) for f in fs if not re.search(r'/(\.godot|__pycache__)(/|$)',x[len(s):]+'/')]
        L+=[(x,y) for x,y in F if os.path.isfile(x) and not os.path.islink(x)]
    for s,rel in L:
        o=f'{R}/{rel}'; os.makedirs(os.path.dirname(o),exist_ok=True)
        if s.endswith('.png') and not q.get('brut') and os.path.getsize(s)>200000:
            subprocess.run(['outils/python/bin/python','-I','-c','import sys; from PIL import Image; Image.open(sys.argv[1]).convert("RGB").save(sys.argv[2],quality=90,optimize=True)',s,o[:-4]+'.jpg'],check=True)
        else: subprocess.run(['cp','--reflink=auto','--preserve=mode,timestamps',s,o],check=True)
    n=sum(os.path.getsize(os.path.join(x,f)) for x,_,fs in os.walk(R) for f in fs); print(json.dumps(dict(octets=n,fichiers=len(L))))
def annonce(u):
    """La taille que le site annonce, en octets, ou None : le dernier « Content-Length » après les redirections, si la réponse est bonne."""
    r=subprocess.run(['curl','-fsSIL','--proto','=https','--max-time','30',u],capture_output=True,text=True)
    m=re.findall(r'^content-length:\s*(\d+)\s*$',re.split(r'\r?\n\r?\n',r.stdout.strip())[-1].replace('\r',''),re.M|re.I)
    return int(m[-1]) or None if not r.returncode and m else None
def telecharge():
    q=json.loads(sys.stdin.readline()); u=q['adresse']; e=(q.get('empreinte') or '').lower()
    if not re.match(r'^https://[^@\s]+$',u): sys.exit('adresse refusée : https seulement, sans identifiant')
    if e and os.path.isdir(f'{BAN}/{e[:16]}'): print(json.dumps(dict(deja=True,**json.loads(lire(f'{BAN}/{e[:16]}/origine.json'))))); return
    go=min(8,max(2,int(q.get('go') or 2)))   # 2 Go d'habitude, 8 au plus et seulement sur demande
    a=annonce(u); octets=a or go*1.08e9   # la taille annoncée par le site ; sans annonce, la limite entière
    if octets>go*1.08e9: sys.exit(f'calcul : ce fichier fait {octets/1e9:.1f} Go, la limite est {go} Go (--go 6 avant l\'adresse, 8 au plus, sur demande du coordinateur)')
    l,_=place()
    if l-octets<DISQUE_MIN: sys.exit(f'calcul : pas assez de place pour {octets/1e9:.2f} Go'+('' if a else ' (taille non annoncée par le site)')+f' : {l/1e9:.0f} Go libres, il doit en rester {DISQUE_MIN/1e9:.0f}')
    t=f'{BAN}/.{secrets.token_hex(8)}'; n=re.sub(r'[^\w.-]','_',q.get('nom') or os.path.basename(u.split('?')[0]) or 'fichier')
    r=subprocess.run(['curl','-fsSL','--proto','=https','--max-filesize',f'{go}G','--max-time',str(450*go),'-o',t,u],capture_output=True,text=True)
    if r.returncode: 
        if os.path.exists(t): os.unlink(t)
        sys.exit('téléchargement raté : '+r.stderr.strip())
    if not os.path.getsize(t): os.unlink(t); sys.exit('fichier vide, rien n\'est gardé')
    h=hashlib.file_digest(open(t,'rb'),'sha256').hexdigest()
    if e and not h.startswith(e): os.unlink(t); sys.exit(f'empreinte différente : reçu {h}')
    o=f'{BAN}/{h[:16]}'; os.makedirs(o,exist_ok=True); os.rename(t,f'{o}/{n}'); m=dict(chemin=f'$BANQUE/{h[:16]}/{n}',empreinte=h,octets=os.path.getsize(f'{o}/{n}'),adresse=u,date=heure().strftime('%d/%m/%Y %H:%M')); ecrire(o+'/origine.json',json.dumps(m)); print(json.dumps(m))
def ecart(e):
    """Compare la liste du PC (taille, date) à la copie d'ici : efface ce qui n'y est plus, rend ce qui manque."""
    L=json.load(sys.stdin); R=f'{ESP}/{nom(e)}'; os.makedirs(R,exist_ok=True); ok=set()
    for x,ds,fs in os.walk(R):
        for f in fs:
            p=os.path.join(x,f); r=os.path.relpath(p,R); z=os.lstat(p)
            if r in L and L[r]==[z.st_size,int(z.st_mtime)]: ok.add(r)
            else: os.unlink(p)
    print(json.dumps([x for x in L if x not in ok]))
def recevoir(e): subprocess.run(['tar','xz','-C',f'{ESP}/{nom(e)}'],stdin=sys.stdin.buffer,check=True)
def pause_tests(quoi='oui'):
    if quoi=='non':
        if os.path.exists('file/pause-tests'): os.unlink('file/pause-tests')
        noter('TESTS DE BRANCHES','ils repartent')
    else: ecrire('file/pause-tests','' if quoi=='oui' else nom(quoi)); noter('TESTS DE BRANCHES','en attente, sans être perdus : le lot 13 et les images passent d\'abord')
    etat()
def liste(fichier,titre,L,net=lambda x:x):
    """Listes communes à tous : on ajoute ou on retire un mot. Des mots donnés seuls sont refusés, ils effaçaient ceux des autres."""
    p='file/'+fichier; avant=(lire(p,'') or '').split()
    if L:
        quoi,mots=L[0],[net(nom(x)) for x in L[1:]]
        if quoi not in ('ajouter','retirer','remplacer','devant') or not mots: sys.exit(f'calcul : {fichier} est une liste commune à tous les agents, rien n\'est changé. Écris : calcul {fichier} ajouter <mot…> ou calcul {fichier} retirer <mot…> (toute la liste, volontairement : remplacer <mots…>)')
        with verrou('file/listes.lock'):
            avant=(lire(p,'') or '').split(); z=mots if quoi=='remplacer' else mots+[x for x in avant if x not in mots] if quoi=='devant' else avant+[x for x in dict.fromkeys(mots) if x not in avant] if quoi=='ajouter' else [x for x in avant if x not in mots]
            if quoi=='retirer' and set(mots)-set(avant): print('pas dans la liste :',' '.join(x for x in mots if x not in avant))
            if z!=avant: ecrire(p,' '.join(z)+'\n'); noter('LISTE '+fichier,*((f'{len(z)} branches',) if fichier=='pr' else (quoi,' '.join(mots),'avant : '+' '.join(avant))))
        avant=z
    print(titre,':',' '.join(avant) or 'aucun nom')
def dabord(*L):
    if L[:1]==('devant',): L=(L[0],*(x.zfill(6) if x.isdigit() else x for x in L[1:]))
    liste('pr-dabord',"servis juste après le lot de l'intégrateur, dans l'ordre",L)
def apres(*L): liste('apres',"chantiers en pause, servis après tout le reste, dans l'ordre",[L[0],*(x.zfill(6) if x.isdigit() else x for x in L[1:])] if L else [])
def pr_ouvertes(*L): liste('pr','branches dont la PR est ouverte',L,lambda x:x.removeprefix('chantier-'))
def derniers(n='40'):
    f=open(JOURNAL,'rb'); f.seek(0,2); f.seek(max(0,f.tell()-300*int(n))); print(*f.read().decode(errors='replace').splitlines()[-int(n):],sep='\n')
def permis_liste(*L): liste('permis',"branches dont les tests passent quand même",L,lambda x:x.removeprefix('chantier-'))
def mise_au_point(*L): liste('mise-au-point','mises au point, servies avant les images',L)
def premiers(*L): liste('premiers',"images servies d'abord, dans l'ordre",L)
def pris(i): open(f'{TAC}/{nom(i)}/pris','w').close()
def sortie(i,quoi='sortie'):
    i=nom(i); q=lire(f'{LOT}/{i}.json')
    if q:   # un lot : sa seule tâche, sinon où il en est
        if len(json.loads(q)['ids'])>1: print(phrase(avance(i)),'\n'.join(json.loads(q)['ids']),sep='\n'); return
        i=json.loads(q)['ids'][0]
    if not os.path.isdir(f'{TAC}/{i}'): sys.exit(f'calcul : aucune demande ne s\'appelle {i}')
    sys.stdout.write(lire(f'{TAC}/{i}/'+('demande.json' if quoi=='demande' else 'sortie.txt')) or ('' if quoi=='demande' else 'calcul : rien d\'écrit pour l\'instant'+('' if os.path.exists(f'{TAC}/{i}/code') or os.path.exists(f'{ENC}/{i}') else ', la tâche attend encore son tour')+'\n'))
F={k.replace('_','-'):v for k,v in dict(charge=charge,cout=cout,rouges=rouges,importer_main=importer_main,complet=complet,refaire=photo_arbre,mesurer=mesurer,permis=permis_liste,premiers=premiers,mise_au_point=mise_au_point,pause_tests=pause_tests,preparer=preparer,reveiller=reveiller,repartiteur=repartiteur,executer=executer,attendre=attendre,attendre_lot=attendre_lot,etat=etat,journal=journal,arreter=arreter,apres=apres,garder=lambda *L: garder('garder',*L),relacher=lambda *L: garder('relacher',*L),traces=traces,rattraper=rattraper,dabord=dabord,pr=pr_ouvertes,derniers=derniers,resultats=resultats,raison=raison,retour=retour,telecharge=telecharge,pris=pris,ecart=ecart,recevoir=recevoir,sortie=sortie).items()}
if __name__=='__main__': F[sys.argv[1]](*sys.argv[2:])
