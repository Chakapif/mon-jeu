#!/usr/bin/python3 -I
"""agents.py : fait vivre nos agents sur le serveur. Posé dans bin/, appelé seulement par outils/serveur/agents (côté PC).
Ce fichier tourne hors de la cage : il ne fait que créer les dossiers, lancer et arrêter les unités jeu-agent-<sujet>, et
relayer des fichiers. Tout ce que fait l'agent, git compris, tourne dans une cage à lui (fonction cage) :
  en écriture : sa copie, ses échanges, sa maison, ses images, et ce que le lanceur nomme (réglages de son compte) ;
  en lecture  : le dépôt, les outils, la banque, les images des autres ; le reste n'existe pas.
Rangement : agents/<sujet>/ {fiche.json, consigne.md, consignes.jsonl, sortie.txt, resultats/ : écrits par nous seuls ;
copie/, echanges/, maison/, tmp/ : à l'agent} et images-agents/<sujet>/."""
import os,sys,json,time,re,subprocess,signal,fcntl,secrets,stat,shutil
from datetime import datetime
from zoneinfo import ZoneInfo
J=os.path.dirname(os.path.dirname(os.path.realpath(__file__))); os.chdir(J); os.umask(0o077)
LIM=dict(MEMOIRE_GO=150,DISQUE_LIBRE_GO=50,AGENTS_MAX=40)   # les nombres du fichier « limites » passent devant
try: LIM.update({m[1]:int(m[2]) for m in re.finditer(r'^([A-Z_]+)=(\d+)',open(J+'/bin/limites').read(),re.M)})
except OSError: pass
SUJET=re.compile(r'[a-z0-9][a-z0-9-]{1,40}'); IMA='images-agents'; DEPOT=J+'/depot/mon-jeu.git'
FAUX='/home/'+'jeu'; FAUX_JEU=FAUX+'/mon-jeu'   # où un essai croit que le jeu se trouve
def non(m,c=2): print('agents :',m,file=sys.stderr,flush=True); sys.exit(c)
def sujet(s):
    if not isinstance(s,str) or not SUJET.fullmatch(s): non(f'sujet refusé : {s!r} (minuscules, chiffres et tirets)')
    return s
def dos(s): return f'{J}/agents/{sujet(s)}'
def unite(s): return f'jeu-agent-{sujet(s)}.service'
def heure(): return datetime.now(ZoneInfo('Europe/Paris')).strftime('%d/%m %H:%M:%S')
def noter(*x):
    with open(J+'/journal/evenements.txt','a') as f: f.write(heure()+' '+' · '.join(map(str,x))+'\n')
def lire(p,debut=0,maxi=None,defaut=b''):
    """Lit un fichier ordinaire. Un agent peut avoir mis un lien ou un tuyau à sa place : refusé."""
    try: f=os.open(p,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    except OSError: return defaut
    try:
        if not stat.S_ISREG(os.fstat(f).st_mode): return defaut
        with os.fdopen(os.dup(f),'rb') as g: g.seek(debut); return g.read() if maxi is None else g.read(maxi)
    finally: os.close(f)
def js(p,defaut=None):
    try: return json.loads(lire(p))
    except ValueError: return defaut
def ecrire(p,t):
    q=f'{p}.{secrets.token_hex(4)}.tmp'
    with open(q,'wb') as f: f.write(t if isinstance(t,bytes) else t.encode())
    os.rename(q,p)
def verrou(p): f=open(p,'a'); fcntl.flock(f,fcntl.LOCK_EX); return f
def fiche(s):
    f=js(dos(s)+'/fiche.json')
    if not f: non(f'aucun agent « {s} » lancé par cet outil',3)
    return f
def etats(L):
    """{sujet: (état systemd, identifiant de ce lancement, dossier de comptes)} pour nos unités, et elles seules."""
    if not L: return {}
    t=subprocess.run(['systemctl','--user','show',*map(unite,L),'-p','Id,ActiveState,InvocationID,ControlGroup'],capture_output=True,text=True).stdout; R={}
    for b in t.split('\n\n'):
        d=dict(l.split('=',1) for l in b.strip().splitlines() if '=' in l)
        if d.get('Id'): R[d['Id'].removeprefix('jeu-agent-').removesuffix('.service')]=(d.get('ActiveState'),d.get('InvocationID'),d.get('ControlGroup'))
    return R
def vit(s): return etats([s]).get(s,('',))[0] in ('active','activating','deactivating','reloading')
def tous(): return sorted(x for x in os.listdir(J+'/agents') if SUJET.fullmatch(x) and os.path.isfile(f'{J}/agents/{x}/fiche.json'))
def memoire(g):
    z=dict(l.split() for l in lire(f'/sys/fs/cgroup{g}/memory.stat').decode().splitlines()) if g else {}
    return (int(z.get('anon',0))+int(z.get('shmem',0)))>>20

# ---------- la cage d'un agent ----------
ETC='ld.so.cache ld.so.conf ld.so.conf.d ssl pki crypto-policies fonts alternatives localtime hosts nsswitch.conf host.conf gai.conf magic mime.types'.split()
def claude_dans_la_cage():
    """Le programme seul, en lecture, et les réglages du compte du jeu. Rien d'autre du dossier personnel. Les réglages communs à tous
    les agents (droits, consignes) restent en lecture quand ils existent : un agent ne change pas ceux des autres."""
    p=os.path.realpath(os.path.expanduser('~/.local/bin/claude')); C=J+'/claude'
    if not os.path.isfile(p) or not os.path.isdir(C): non('le programme ou le compte du jeu manque : rien n\'est lancé')
    a=['--ro-bind',p,'/opt/claude/claude','--bind',C,C]
    for x in ('settings.json','settings.local.json','CLAUDE.md'): a+=['--ro-bind',f'{C}/{x}',f'{C}/{x}'] if os.path.isfile(f'{C}/{x}') else []
    return a
def cage(s,reseau=False,ecrire_dans=(),voir=(),claude=False):
    A=dos(s); M=os.path.expanduser('~')
    a=['bwrap','--die-with-parent','--new-session','--unshare-user','--unshare-pid','--unshare-ipc','--unshare-uts','--unshare-cgroup-try','--hostname','serveur','--ro-bind','/usr','/usr']
    for x,y in (('usr/bin','/bin'),('usr/sbin','/sbin'),('usr/lib','/lib'),('usr/lib64','/lib64')): a+=['--symlink',x,y]
    for f in ETC: a+=['--ro-bind-try','/etc/'+f,'/etc/'+f]
    a+=['--ro-bind',J+'/etc/passwd','/etc/passwd','--ro-bind',J+'/etc/group','/etc/group']
    a+=['--ro-bind',os.path.realpath('/etc/resolv.conf'),'/etc/resolv.conf'] if reseau else ['--unshare-net']
    a+=['--proc','/proc','--dev','/dev','--tmpfs','/run','--bind',A+'/tmp','/tmp','--bind',A+'/maison',M,'--tmpfs',J]
    for r in ('depot','outils','banque',IMA,'bin/agents-cage'): a+=['--ro-bind',f'{J}/{r}',f'{J}/{r}']
    a+=['--ro-bind',A,A,'--bind',f'{J}/{IMA}/{s}',f'{J}/{IMA}/{s}']
    for r in ('copie','echanges','maison','tmp'): a+=['--bind',f'{A}/{r}',f'{A}/{r}']
    if claude: a+=claude_dans_la_cage()
    for r in voir: a+=['--ro-bind',f'{J}/{r}',f'{J}/{r}']
    for r in ecrire_dans: a+=['--bind',f'{J}/{r}',f'{J}/{r}']
    f=fiche(s) if os.path.exists(A+'/fiche.json') else {}
    env=dict(HOME=M,PATH=f'{J}/bin/agents-cage:{J}/outils/python/bin:/usr/bin',LANG='C.UTF-8',TERM='dumb',TMPDIR='/tmp',TZ='Europe/Paris',USER='jeu',SUJET=s,AGENT=A,IMAGES=f'{J}/{IMA}/{s}',TOUTES_IMAGES=f'{J}/{IMA}',BANQUE=J+'/banque',JEU=J,FAUX_JEU=FAUX_JEU,BRANCHE='chantier-'+s,TOUR=str(f.get('tour',1)),GIT_TERMINAL_PROMPT='0',PYTHONDONTWRITEBYTECODE='1')
    if claude: env.update(PATH=env['PATH']+':/opt/claude',CLAUDE_CONFIG_DIR=J+'/claude',CLAUDE_CODE_SHELL_PREFIX=J+'/bin/agents-cage/cage-interieure',CLAUDE_CODE_DISABLE_AUTO_MEMORY='1',DISABLE_AUTOUPDATER='1')
    a+=['--remount-ro',J,'--remount-ro','/','--chdir',A+'/copie','--clearenv']
    for k,v in env.items(): a+=['--setenv',k,v]
    return a+['--']
def portee(go=2): return ['systemd-run','--user','--scope','--quiet','--collect','--slice=jeu.slice','-p',f'MemoryMax={go}G','-p','MemorySwapMax=0','--']
def chemins(L,ecriture):
    """Ce que le lanceur ouvre en plus à l'agent : un nom simple de notre dossier, jamais ce qui sert à tous."""
    for x in L:
        if not re.fullmatch(r'[a-z0-9][A-Za-z0-9._-]*',x) or x in ('envois','claude') or os.path.islink(f'{J}/{x}') or not os.path.exists(f'{J}/{x}'): non(f'« {x} » ne peut pas être ouvert à l\'agent')
        if ecriture and x in ('bin','file','depot','outils','banque','agents','taches','lots','photos','imports','espaces','journal','etc','tmp','maisons',IMA): non(f'« {x} » sert à tout le monde : jamais en écriture')
    return list(L)

# ---------- lancer ----------
def place(s):
    t=subprocess.run([J+'/bin/tranche'])
    if t.returncode: non('la limite de mémoire n\'est pas en place : rien n\'est lancé',90)
    v=os.statvfs(J); l=v.f_bavail*v.f_frsize/1e9
    if l<LIM['DISQUE_LIBRE_GO']: non(f'il ne reste que {l:.0f} Go libres sur le disque : rien n\'est lancé',75)
    g=subprocess.run(['systemctl','--user','show','jeu.slice','-p','ControlGroup','--value'],capture_output=True,text=True).stdout.strip(); r=memoire(g)/1024
    if r>LIM['MEMOIRE_GO']*.7: non(f'{r:.0f} Go déjà pris par nous sur {LIM["MEMOIRE_GO"]} : rien n\'est lancé, réessaie plus tard',75)
    V=[x for x,e in etats([x for x in tous() if x!=s]).items() if e[0] in ('active','activating')]
    if len(V)>=LIM['AGENTS_MAX']: non(f'{len(V)} agents vivent déjà, {LIM["AGENTS_MAX"]} au plus',75)
def demarrer(s,f):
    A=dos(s); f['tour']=f.get('tour',0)+1; f['lance']=heure(); place(s)
    for x in ('arret','fin.json','vie.json'):
        if os.path.exists(f'{A}/{x}'): os.unlink(f'{A}/{x}')
    ecrire(A+'/fiche.json',json.dumps(f,ensure_ascii=False,indent=1))
    r=subprocess.run(['systemd-run','--user','--quiet','--collect','--unit='+unite(s),'--slice=jeu.slice','-p',f"MemoryMax={f['memoire']}G",'-p','MemorySwapMax=0','-p',f"CPUQuota={100*f['fils']}%",'-p','CPUWeight=1000','-p','OOMPolicy=continue','-p','LimitCORE=1','-p','TasksMax=2000','-p','TimeoutStopSec=20','-p','WorkingDirectory='+J,
        '-p',f'StandardOutput=append:{A}/sortie.txt','-p',f'StandardError=append:{A}/sortie.txt','--','/usr/bin/python3','-I',J+'/bin/agents.py','tourner',s],capture_output=True,text=True)
    if r.returncode: non('systemd refuse : '+r.stderr[-300:],75)
    noter('AGENT LANCÉ',s,f"tour {f['tour']}",f"{f['memoire']} Go au plus")
    print(json.dumps(dict(sujet=s,tour=f['tour'],base=f['base'],branche='chantier-'+s)))
def commande(q):
    c=q['commande']
    if not c or not all(isinstance(x,str) and '\0' not in x for x in c): non('commande illisible')
    if any(re.search(r'dangerously|bypassPermissions',x) for x in c): non('jamais le mode qui saute les vérifications')
    return dict(claude=bool(q.get('claude')),commande=c,reseau=bool(q.get('reseau')),ecrire=chemins(q.get('ecrire',[]),True),voir=chemins(q.get('voir',[]),False),memoire=min(16,max(1,int(q.get('memoire') or 6))),fils=min(8,max(1,int(q.get('fils') or 4))),essai=bool(q.get('essai')))
def lancer():
    q=json.load(sys.stdin); s=sujet(q['sujet']); A=dos(s); f=commande(q)
    with verrou(J+'/file/agents.lock'):
        if os.path.lexists(A):
            d=js(A+'/fiche.json')
            if not d or d.get('jeton')!=q['jeton']: non(f'agents/{s} existe déjà : relancer, ranger, ou un autre sujet',4)
            if d.get('tour'): print(json.dumps(dict(sujet=s,tour=d['tour'],base=d['base'],branche='chantier-'+s,deja=True))); return
            return demarrer(s,d)
        place(s); t=f'{J}/agents/.prepare-{s}'; subprocess.run(['rm','-rf','--one-file-system','--',t],check=True)
        try:
            for x in ('copie','echanges/guichet','maison','tmp','resultats','reponses'): os.makedirs(f'{t}/{x}')
            os.makedirs(f'{J}/{IMA}/{s}',exist_ok=True)
            with verrou(J+'/depot/verrou'):
                if subprocess.run([J+'/bin/cage','--reseau','/usr/bin/git','--git-dir',DEPOT,'fetch','-q','origin','+refs/heads/*:refs/heads/*'],timeout=600).returncode: print('agents : GitHub ne répond pas, je pars du dernier main connu ici',file=sys.stderr)
            c=t+'/copie'; b='chantier-'+s; g=['git','-C',c]
            depart=q.get('depart') or 'main'
            if not re.fullmatch(r'[A-Za-z0-9][\w./-]*',depart) or '..' in depart: non('départ refusé')
            L=[['git','clone','-q','--shared','--no-checkout','--single-branch','-b','main',DEPOT,c]]
            if depart!='main':
                d=next((x for x in ('heads','locales') if subprocess.run(['git','--git-dir',DEPOT,'show-ref','-q','--verify',f'refs/{x}/{depart}']).returncode==0),None) or non(f'branche de départ introuvable : {depart}')
                L+=[g+['fetch','-q','origin',f'refs/{d}/{depart}:refs/remotes/origin/{depart}']]
            L+=[g+['remote','set-url','--push','origin','aucun-push-depuis-le-serveur'],g+['config','user.name',q.get('auteur',{}).get('nom') or 'agent'],g+['config','user.email',q.get('auteur',{}).get('courriel') or 'agent@serveur.invalid'],g+['config','gc.auto','0']]
            if not q.get('complet'): L+=[g+['sparse-checkout','set','--cone',*(q.get('dossiers') or ['scripts','scenes','outils','docs'])]]
            L+=[g+['checkout','-q','--no-track','-b',b,'origin/'+depart]]
            for x in L:
                r=subprocess.run([J+'/bin/cage',*x],capture_output=True,text=True)
                if r.returncode: non('git : '+r.stderr[-400:],75)
            f.update(sujet=s,jeton=q['jeton'],cree=heure(),base=subprocess.run([J+'/bin/cage',*g,'rev-parse','HEAD'],capture_output=True,text=True,check=True).stdout.strip())
            ecrire(t+'/consigne.md',q['consigne']); ecrire(t+'/consignes.jsonl',''); open(t+'/echanges/journal.txt','w').close(); ecrire(t+'/fiche.json',json.dumps(f)); os.rename(t,A)
        except BaseException: subprocess.run(['rm','-rf','--one-file-system','--',t]); raise
        demarrer(s,f)
def relancer():
    """Un nouveau tour dans le même dossier : la commande et le texte donnés, sur la même copie."""
    q=json.load(sys.stdin); s=sujet(q['sujet']); f=fiche(s)
    with verrou(J+'/file/agents.lock'):
        if f.get('jeton_tour')==q['jeton']: print(json.dumps(dict(sujet=s,tour=f['tour'],deja=True))); return
        if vit(s): non(f'{s} vit encore : écris-lui, ou arrête-le d\'abord',4)
        f.update(commande(q)); f['jeton_tour']=q['jeton']; ecrire(dos(s)+'/consigne.md',q['consigne']); demarrer(s,f)
def tourner(s):
    """Le corps de l'unité : lance la commande dans la cage, sert son guichet, écrit sa fin."""
    A=dos(s); f=fiche(s); ecrire(A+'/vie.json',json.dumps(dict(invocation=os.environ.get('INVOCATION_ID'),tour=f['tour']))); t0=time.time()
    print(f"\n=== tour {f['tour']} · {heure()} ===",flush=True)
    c=list(f['commande'])
    if f['claude'] and c[0]=='claude': c[1:1]=['--setting-sources','user','--settings',json.dumps(dict(permissions=dict(deny=['Read(//**/.credentials.json)',f'Edit(/{J}/claude/**)'])))]   # ce que ses outils de lecture et d'écriture ne touchent pas ; ses commandes, elles, passent par cage-interieure. « user » seul : un réglage écrit par l'agent dans sa copie ne compte pas
    p=subprocess.Popen(cage(s,f['reseau'],f['ecrire'],f['voir'],f['claude'])+c,stdin=open(A+'/consigne.md','rb')); fin=[]
    def stop(*_):
        if not fin: fin.append(1); p.terminate(); signal.signal(signal.SIGALRM,lambda *_:p.kill()); signal.alarm(12)
    signal.signal(signal.SIGTERM,stop)
    while p.poll() is None:
        try: guichet(s)
        except Exception as e: print('agents : guichet :',repr(e),flush=True)
        time.sleep(1)
    try: guichet(s)
    except Exception as e: print('agents : guichet :',repr(e),flush=True)
    c=p.returncode; c=128-c if c<0 else c; g='/sys/fs/cgroup'+open('/proc/self/cgroup').read().strip().split('::')[1]
    k=dict(l.split() for l in lire(g+'/memory.events').decode().splitlines()); mot='arrêté à la demande' if os.path.exists(A+'/arret') else 'fini' if c==0 else 'tué pour la mémoire' if int(k.get('oom_kill',0)) else 'arrêté par le serveur' if fin else 'fini en erreur'
    ecrire(A+'/fin.json',json.dumps(dict(code=c,mot=mot,heure=heure(),duree=round(time.time()-t0),memoire_mo=int(lire(g+'/memory.peak') or 0)>>20))); noter('AGENT '+mot.upper(),s,f'code {c}',f'{time.time()-t0:.0f} s')

# ---------- guichet : les essais demandés par l'agent, dans la file de tous ----------
def guichet(s):
    A=dos(s); G=A+'/echanges/guichet'
    try: noms=sorted(os.listdir(G)) if os.path.realpath(G)==G else []   # un lien mis à la place du dossier : rien n'est lu
    except OSError: noms=[]
    for n in noms:
        if not re.fullmatch(r'[0-9a-f]{12}\.json',n): continue
        k=n[:-5]; q=js(f'{G}/{n}')
        if os.path.exists(f'{A}/reponses/{k}.json'): continue
        if isinstance(q,dict) and q.get('action')=='envoyer' and os.path.exists(J+'/bin/envoyeur.py'):   # l'envoyeur répond lui-même
            e=subprocess.run(['/usr/bin/python3','-I',J+'/bin/envoyeur.py','recevoir',s,k],input=json.dumps(q).encode(),stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,timeout=120); os.unlink(f'{G}/{n}')
            if e.returncode: ecrire(f'{A}/reponses/{k}.json',json.dumps(dict(erreur=e.stderr.decode(errors='replace')[-800:] or f'envoyeur : code {e.returncode}')))
            continue
        try: r=demander(s,k,q or {})
        except SystemExit as e: r=dict(erreur=str(e.code))
        except Exception as e: r=dict(erreur=repr(e))
        ecrire(f'{A}/reponses/{k}.json',json.dumps(r,ensure_ascii=False))
        for x in (n,k+'.pack'):
            try: os.unlink(f'{G}/{x}')
            except OSError: pass
    E=js(A+'/essais.json',{}); change=False
    for i,e in E.items():
        if e.get('code') is None and (c:=lire(f'{J}/taches/{i}/code').decode().strip()):
            subprocess.run([J+'/bin/cage','/usr/bin/python3','-I',J+'/bin/agents.py','ramasser',s,i,*e['rapporte']]); e['code']=c; change=True
    if change: ecrire(A+'/essais.json',json.dumps(E))
def demander(s,k,q):
    A=dos(s); E=js(A+'/essais.json',{})
    if q.get('action')=='arreter':
        L=[i for i in E if i.split('-')[0] in [str(x).zfill(6) for x in q.get('essais',[])]]
        if L: subprocess.run(['/usr/bin/python3','-I',J+'/bin/jeu.py','arreter',*L],stdout=subprocess.DEVNULL)
        return dict(arretes=L)
    if q.get('action')!='deposer' or not re.fullmatch(r'[0-9a-f]{40}',q.get('commit','')) or not re.fullmatch(r'[0-9a-f]{40}',q.get('base','')): return dict(erreur='demande illisible')
    mem,fils,duree=min(48<<10,max(256,int(q.get('memoire') or 4096))),min(8,max(1,int(q.get('fils') or 4))),min(14400,max(30,int(q.get('duree') or 1800)))
    d=dict(maison_pc=FAUX,dossier_pc=FAUX_JEU,jeton=f'agent-{s}-{k}',commit=q['commit'],bases=[q['base']],branche=s,proprietaire='srv-'+s,reseau=False,**{'import':not q.get('sans_import')},avec=[])
    if q.get('tests'):
        T=[str(x) for x in q['tests']]
        if len(T)>10: return dict(erreur='dix tests au plus par demande ; la passe complète est à l\'intégrateur')
        d.update(lot='tests-srv-'+s,tous=T,modele=dict(mem=1500,fils=2,duree=2400,env={}))
    else:
        c=[str(x) for x in q.get('commande',[])]
        if not c: return dict(erreur='commande vide')
        d.update(lot='srv-'+s,taches=[dict(nom=(re.sub(r'[^A-Za-z0-9._-]+','-',os.path.basename(c[0])).strip('-.')[:40] or 'commande'),cmd=c,mem=mem,fils=fils,duree=duree,env={})])
    p=lire(f'{A}/echanges/guichet/{k}.pack',maxi=200_000_000)
    r=subprocess.run([J+'/bin/cage','--reseau','/usr/bin/python3','-I',J+'/bin/jeu.py','preparer'],input=json.dumps(d).encode()+b'\n'+p,capture_output=True,timeout=900)
    if r.returncode: return dict(erreur=r.stderr.decode(errors='replace')[-800:])
    subprocess.run(['/usr/bin/python3','-I',J+'/bin/jeu.py','reveiller']); x=json.loads(r.stdout.decode().strip().splitlines()[-1])
    for i in x['ids']: E[i]=dict(rapporte=[str(y) for y in q.get('rapporte',[])],code=None)
    ecrire(A+'/essais.json',json.dumps(E)); return dict(essais=x['ids'],mot=r.stderr.decode(errors='replace')[-1500:])
def ramasser(s,i,*L):
    """Dans la cage d'administration : copie le texte et les fichiers voulus d'un essai fini. Aucun lien n'est suivi."""
    if not re.fullmatch(r'\d{6}-[A-Za-z0-9._-]+',i): non('essai refusé')
    T=f'{J}/taches/{i}'; R=f'{dos(s)}/resultats/{i.split("-")[0]}'; os.makedirs(R,exist_ok=True); H=os.path.realpath(T+'/haut')
    def copier(a,b):
        if os.path.realpath(a)!=a or not os.path.isfile(a) or os.path.getsize(a)>500e6: return
        os.makedirs(os.path.dirname(b),exist_ok=True); subprocess.run(['cp','--reflink=auto','--no-dereference','--',a,b],check=True)
    for x in ('sortie.txt','code'): copier(os.path.realpath(T)+'/'+x,f'{R}/{x}')
    for c in L:
        a=os.path.normpath(H+'/'+c.removeprefix(FAUX_JEU+'/'))
        if not a.startswith(H+'/'): continue
        F=[a] if os.path.isfile(a) else [os.path.join(d,f) for d,ds,fs in os.walk(a) for f in fs if '/.godot' not in d]
        for f in F[:400]: copier(f,f'{R}/{os.path.relpath(f,H)}')

# ---------- suivre, écrire, arrêter ----------
def un_etat(s,e):
    A=dos(s); f=fiche(s); fin=js(A+'/fin.json'); v=js(A+'/vie.json',{}); ici=e[0] in ('active','activating','deactivating')
    n=len([l for l in lire(A+'/consignes.jsonl').splitlines() if l]); E=js(A+'/essais.json',{}); m=0
    for x in ('sortie.txt','echanges/journal.txt'):
        try: m=max(m,os.lstat(f'{A}/{x}').st_mtime)
        except OSError: pass
    try: lu=int(lire(A+'/echanges/lu',maxi=10) or 0)
    except ValueError: lu=0
    return dict(sujet=s,vivant=ici,etat='vit' if ici else fin['mot'] if fin else 'disparu sans fin écrite (serveur redémarré ?)',tour=f.get('tour'),lance=f.get('lance'),fin=fin,memoire_mo=memoire(e[2]) if ici else 0,muet=round(time.time()-m) if m else None,consignes=n,lues=min(n,lu),essais=[i for i,x in E.items() if x.get('code') is None],essai=f.get('essai'))
def voir(): L=tous(); E=etats(L); print(json.dumps([un_etat(s,E.get(s,('','',''))) for s in L]))
def nouvelles():
    """D'un seul coup, les lignes neuves du journal de tous les agents. Le PC garde sa place : une réponse perdue se redemande."""
    q=json.load(sys.stdin); C=q.get('places',{}); fini=time.time()+min(1500,int(q.get('attendre') or 0)); avant=q.get('etats',{})
    while True:
        L=[s for s in tous() if not q.get('sujets') or s in q['sujets']]; E=etats(L); R=[]
        for s in L:
            e=un_etat(s,E.get(s,('','',''))); d=int(C.get(s,0)); b=lire(dos(s)+'/echanges/journal.txt',d,40000); b=b[:b.rfind(b'\n')+1] or (b if len(b)>=40000 else b'')
            e.update(texte=b.decode(errors='replace'),place=d+len(b)); R.append(e)
        if any(e['texte'] or avant.get(e['sujet'])!=e['etat'] for e in R) or time.time()>=fini: break
        time.sleep(2)
    print(json.dumps(R,ensure_ascii=False))
def ecrire_a():
    q=json.load(sys.stdin); s=sujet(q['sujet']); fiche(s); p=dos(s)+'/consignes.jsonl'
    with verrou(J+'/file/agents.lock'):
        L=[json.loads(l) for l in lire(p).splitlines() if l]; n=next((x['n'] for x in L if x['jeton']==q['jeton']),None)
        if n is None:
            n=len(L)+1
            with open(p,'a') as f: f.write(json.dumps(dict(n=n,heure=heure(),jeton=q['jeton'],texte=q['texte']),ensure_ascii=False)+'\n')
    print(json.dumps(dict(n=n,vivant=vit(s))))
def arreter(*L):
    for s in L:
        A=dos(s); fiche(s); v=js(A+'/vie.json',{}); e=etats([s]).get(s,('','',''))
        if e[0] not in ('active','activating'): print(s,': ne tournait pas'); continue
        if e[0]=='active' and v.get('invocation') and v['invocation']!=e[1]: non(f'{s} : cette unité n\'est pas celle que l\'outil a lancée, je n\'y touche pas')
        open(A+'/arret','w').close(); subprocess.run(['systemctl','--user','stop',unite(s)],timeout=60); print(s,': arrêté' if not vit(s) else ': arrêt demandé, pas encore fini')
def unites(*L):
    """Ce que le système sait de chaque agent : limites, et ce qui tourne vraiment chez lui."""
    for s in L or tous():
        fiche(s); print(subprocess.run(['systemctl','--user','show',unite(s),'-p','Id,ActiveState,Slice,ControlGroup,MemoryMax,MemorySwapMax,MemoryCurrent,TasksMax,TasksCurrent,CPUWeight,KillMode'],capture_output=True,text=True).stdout.strip().replace('\n',' '))
        g=etats([s]).get(s,('','',''))[2]; P=[]
        for d,_,_ in os.walk('/sys/fs/cgroup'+g) if g else []:
            for p in lire(d+'/cgroup.procs').split(): P.append(lire(f'/proc/{p.decode()}/comm').decode().strip())
        print('  programmes chez lui :',' '.join(P) or 'aucun','; ses essais :',' '.join(f'jeu-{i}.service' for i in js(dos(s)+'/essais.json',{})) or 'aucun')
def sortie(s,n='60000'): fiche(s); p=dos(s)+'/sortie.txt'; t=os.path.getsize(p) if os.path.exists(p) else 0; sys.stdout.buffer.write(lire(p,max(0,t-int(n))))

def compte_rendu(s):
    """Lit la sortie (stream-json) du dernier tour, ici, pour n'envoyer que l'utile : limite de l'abonnement, refus, dernier mot."""
    fiche(s); L=lire(dos(s)+'/sortie.txt').decode(errors='replace').split('\n=== tour ')[-1].splitlines(); r=dict(refus=[],brut=[])
    for l in L:
        try: d=json.loads(l)
        except ValueError:
            if l.strip(): r['brut'].append(l[:400])
            continue
        if not isinstance(d,dict): continue
        k=d.get('type')
        if k=='rate_limit_event': r['limite']=d.get('rate_limit_info')
        elif k=='system' and d.get('subtype')=='init': r['modele'],r['droits']=d.get('model'),d.get('permissionMode')
        elif k=='system' and d.get('subtype')=='permission_denied': r['refus'].append({x:str(y)[:1500] for x,y in d.items() if x not in ('type','subtype','uuid','session_id')})
        elif k=='assistant':
            for c in d.get('message',{}).get('content',[]):
                if c.get('type')=='text': r['dernier']=c['text'][-1500:]
                elif c.get('type')=='tool_use': r['actions']=r.get('actions',0)+1; r['derniere_action']=json.dumps(c.get('input'),ensure_ascii=False)[:300]
        elif k=='result': r['resultat']={x:d.get(x) for x in ('subtype','is_error','num_turns','duration_ms','total_cost_usd','permission_denials')}; r['dernier']=str(d.get('result'))[-3000:]
    r['brut']=r['brut'][-8:]; print(json.dumps(r,ensure_ascii=False))

# ---------- rapatrier, ranger ----------
def git_agent(s,*a): return subprocess.run(portee()+cage(s)+['git','--no-optional-locks',*a],capture_output=True)
def rapatrier():
    """Une ligne d'état, puis un paquet git qui ne contient que ce que le PC n'a pas."""
    q=json.load(sys.stdin); s=sujet(q['sujet']); f=fiche(s); b='refs/heads/chantier-'+s
    t=git_agent(s,'rev-parse','--verify','-q',b+'^{commit}').stdout.decode().strip()
    if not re.fullmatch(r'[0-9a-f]{40}',t): non('la branche chantier-'+s+' est introuvable dans sa copie')
    H=[x for x in q.get('jai',[]) if re.fullmatch(r'[0-9a-f]{40}',x)][:400]
    H=[l.split()[0] for l in subprocess.run(portee()+cage(s)+['git','cat-file','--batch-check'],input='\n'.join(H).encode(),capture_output=True).stdout.decode().splitlines() if l.endswith(tuple('0123456789')) and ' commit ' in l]
    sale=git_agent(s,'status','--porcelain').stdout.decode(errors='replace').splitlines(); d=dict(tete=t,base=f['base'],pas_enregistres=sale[:20],vivant=vit(s),octets=0)
    p=b'' if t in H or t==f['base'] else git_agent(s,'bundle','create','-q','-',b,'--not',f['base'],*H).stdout
    if t!=f['base'] and t not in H and not p: non('paquet git vide')
    d['octets']=len(p)
    if len(p)>int(q.get('maxi') or 20_000_000): d['trop']=True; p=b''
    sys.stdout.buffer.write(json.dumps(d,ensure_ascii=False).encode()+b'\n'+p)
def auteur():
    """L'auteur habituel du dépôt dans chaque copie. Un agent fini dont des commits portent un autre nom : ils sont refaits à l'identique
    (contenu, message, dates) avec le bon auteur ; l'ancienne tête reste sous refs/avant-auteur. Jamais si la branche est déjà sur GitHub."""
    q=json.load(sys.stdin); n,m=q['nom'],q['courriel']
    if not n or not m or re.search(r'[<>\n]',n+m): non('auteur illisible')
    for s in q.get('sujets') or tous():
        f=fiche(s); b='refs/heads/chantier-'+s
        for k,v in (('user.name',n),('user.email',m)): git_agent(s,'config',k,v)
        L=[l.split('\t') for l in git_agent(s,'log','--reverse','--format=%H%x09%an <%ae>%x09%cn <%ce>%x09%P',f"{f['base']}..{b}").stdout.decode().splitlines()]; bon=f'{n} <{m}>'; k=sum(x[1]!=bon or x[2]!=bon for x in L)
        if not k: print(s,f': {len(L)} commit(s), tous au bon nom'); continue
        if vit(s): print(s,f': {k} commit(s) à un autre nom, à refaire quand il aura fini ; les prochains sont bons'); continue
        if subprocess.run(['git','--git-dir',DEPOT,'show-ref','-q','--verify',b]).returncode==0 or any(' ' in x[3] for x in L): print(s,f': {k} commit(s) à un autre nom, mais la branche est déjà sur GitHub ou contient une fusion : je n\'y touche pas'); continue
        code='''set -e; p=$1; b=$2; export GIT_AUTHOR_NAME="$3" GIT_AUTHOR_EMAIL="$4" GIT_COMMITTER_NAME="$3" GIT_COMMITTER_EMAIL="$4"; v=$(git rev-parse "$b"); git update-ref refs/avant-auteur "$v"
for c in $(git rev-list --reverse "$p..$b"); do export GIT_AUTHOR_DATE="$(git show -s --format=%aI $c)" GIT_COMMITTER_DATE="$(git show -s --format=%cI $c)"; p=$(git show -s --format=%B $c | git commit-tree "$c^{tree}" -p "$p" -F -); done
[ "$(git rev-parse "$p^{tree}")" = "$(git rev-parse "$v^{tree}")" ]; git update-ref "$b" "$p" "$v"; echo "$p"'''
        x=subprocess.run(portee()+cage(s)+['bash','-c',code,'-',f['base'],b,n,m],capture_output=True,text=True); print(s,f': {k} commit(s) refaits au bon nom, tête {x.stdout.strip()[:9]}' if not x.returncode else ': raté, rien n\'a changé : '+x.stderr[-300:])
def ranger():
    q=json.load(sys.stdin); s=sujet(q['sujet']); A=dos(s); fiche(s)
    if vit(s): non(f'{s} vit encore',4)
    t=git_agent(s,'rev-parse','--verify','-q','refs/heads/chantier-'+s).stdout.decode().strip(); sale=git_agent(s,'status','--porcelain').stdout
    if not q.get('abandon') and (t not in (q.get('tete'),fiche(s)['base']) or sale.strip()): non(f'{s} a du travail pas encore rapatrié : rapatrie d\'abord (ou ranger --abandon, qui le perd)',4)
    for p in [A]+([f'{J}/{IMA}/{s}'] if q.get('images') else []): subprocess.run([J+'/bin/cage','/usr/bin/rm','-rf','--one-file-system','--',p],check=True)
    noter('AGENT RANGÉ',s); print(s,': rangé')
def branches():
    """Pose dans le dépôt commun, à part (refs/locales/), des branches qui ne sont pas sur GitHub : le point de départ d'un agent."""
    p=f'{J}/tmp/branches-{secrets.token_hex(6)}.bundle'; os.makedirs(J+'/tmp',exist_ok=True); open(p,'wb').write(sys.stdin.buffer.read())
    try:
        g=[J+'/bin/cage','--reseau','/usr/bin/git','--git-dir',DEPOT]
        with verrou(J+'/depot/verrou'):
            r=subprocess.run(g+['fetch','-q','--no-tags',p,'+refs/heads/*:refs/locales/*'],capture_output=True,text=True)
            if r.returncode: subprocess.run(g+['fetch','-q','origin','+refs/heads/*:refs/heads/*']); r=subprocess.run(g+['fetch','-q','--no-tags',p,'+refs/heads/*:refs/locales/*'],capture_output=True,text=True)
            if r.returncode: non('branches refusées par git : '+r.stderr[-500:],75)
        print(subprocess.run(g+['for-each-ref','--format=%(refname:lstrip=2) %(objectname:short)','refs/locales'],capture_output=True,text=True).stdout,end='')
    finally: os.unlink(p)
def limite():
    """La plus récente mesure de l'abonnement, lue dans la sortie des agents : une ligne, rien n'est demandé à Claude."""
    B={}
    for s in tous():
        p=dos(s)+'/sortie.txt'; n=os.path.getsize(p) if os.path.exists(p) else 0
        for l in lire(p,max(0,n-3_000_000)).splitlines():
            if b'"rate_limit_event"' not in l: continue
            try: i=json.loads(l)['rate_limit_info']
            except (ValueError,KeyError): continue
            for k,w in ((i.get('unifiedWindows') or {}) if isinstance(i,dict) else {}).items(): B[k]=max(B.get(k,(0,0,'')),(w.get('resetsAt') or 0,w.get('utilization') or 0,w.get('status') or ''))   # même remise à zéro : le plus haut est le plus récent
    for k,(z,u,e) in sorted(B.items()): print({'seven_day':'semaine','five_hour':'cinq heures'}.get(k,k),f": {100*u:.0f} % utilisés, remise à zéro {datetime.fromtimestamp(z,ZoneInfo('Europe/Paris')).strftime('%d/%m à %H:%M')}, état {e}")
    if not B: print('aucune mesure pour l\'instant')
def images():
    for s in sorted(os.listdir(f'{J}/{IMA}')) if os.path.isdir(f'{J}/{IMA}') else []:
        t=lire(f'{J}/{IMA}/{s}/a-juger.txt',maxi=20000).decode(errors='replace')
        if SUJET.fullmatch(s) and t: print(f'== {s}\n{t}',end='')
def lanceur(n): sys.stdout.buffer.write(lire(J+'/'+n) if re.fullmatch(r'claude-jeu',n) else b'')   # relire le petit script du compte, et lui seul
F=dict(lancer=lancer,relancer=relancer,tourner=tourner,ramasser=ramasser,voir=voir,nouvelles=nouvelles,ecrire=ecrire_a,arreter=arreter,sortie=sortie,rapatrier=rapatrier,ranger=ranger,images=images,branches=branches,unites=unites,auteur=auteur,limite=limite,lanceur=lanceur,**{'compte-rendu':compte_rendu})
if __name__=='__main__':
    if len(sys.argv)<2 or sys.argv[1] not in F: non('verbes : '+' '.join(F))
    for d in ('agents',IMA): os.makedirs(f'{J}/{d}',exist_ok=True)
    F[sys.argv[1]](*sys.argv[2:])
