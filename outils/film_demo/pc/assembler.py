"""assembler.py <clip>… : fait le dossier film/ (un dépôt git vide) avec ce que ces clips chargent. Ressources importées : liens vers les copies du PC ; le reste vient de manque.tar.gz."""
import json,os,re,sys,shutil,subprocess,tarfile,hashlib
S=os.path.expanduser("~/.cache/mon-jeu-tests/clips-pc/"); W=S+"wt/"; F=S+"film/"; G=os.path.expanduser("~/project/mon-jeu")
H=lambda p: hashlib.md5(open(p,"rb").read()).hexdigest()[:12]
def lier(a,b):
    os.makedirs(os.path.dirname(b),exist_ok=True)
    if os.path.lexists(b): os.remove(b)
    os.link(a,b)
os.makedirs(F,exist_ok=True)
if not os.path.isdir(F+".git"): subprocess.run(["git","init","-q",F],check=True)
voulus=set()
for d,s,fs in os.walk(W):   # code, scènes, données : tout, sauf ce qui ne sert pas au jeu
    r=os.path.relpath(d,W)
    if r=="." : s[:]=[x for x in s if x in ("scripts","scenes","outils","alpha_reprise")]
    if r=="outils": s[:]=[x for x in s if x in ("film_demo","films","pilote_combats")]
    for f in fs:
        p=os.path.normpath(os.path.join(r,f))
        if p.startswith("outils/film_demo/tmp") or p.endswith((".md",".pyc")) or p==".git": continue
        voulus.add(p)
        if not os.path.exists(F+p) or os.stat(F+p).st_mtime_ns!=os.stat(W+p).st_mtime_ns:
            os.makedirs(os.path.dirname(F+p) or F,exist_ok=True); shutil.copy2(W+p,F+p)
pool=json.load(open(S+"pool.json")); tete=subprocess.run(["git","-C",W,"rev-parse","HEAD"],capture_output=True,text=True).stdout.strip()
idx={}
for l in subprocess.run(["git","-C",W,"ls-tree","-r",tete,"--","assets"],capture_output=True,text=True).stdout.splitlines():
    a,p=l.split("\t",1); idx[p]=a.split()[2]
cat=subprocess.Popen(["git","-C",G,"cat-file","--batch"],stdin=subprocess.PIPE,stdout=subprocess.PIPE)
def blob(h):
    cat.stdin.write((h+"\n").encode()); cat.stdin.flush(); n=int(cat.stdout.readline().split()[2]); b=cat.stdout.read(n); cat.stdout.read(1); return b
manque=[]; lies=0
tous={}
for c in sys.argv[1:]:
    X=S+"retour/"+c+"/x/"
    if not os.path.isdir(X):
        os.makedirs(X); tarfile.open(S+"retour/"+c+"/manque.tar.gz").extractall(X,filter="data")
    for l in open(X+"garder.txt").read().split("\n"):
        if l: tous.setdefault(l,[]).append(X)
    for d,_,fs in os.walk(X):
        for f in fs:
            p=os.path.relpath(os.path.join(d,f),X)
            if p!="garder.txt": tous.setdefault(p,[]).append(X)
# scripts, matières et textes de assets/, et tout ce qui se lit sans import : toujours là
imp={p[:-7] for p in idx if p.endswith(".import")}
for p in idx:
    if p not in imp and not p.endswith((".import",".bin",".fbx",".glb",".gltf",".obj",".mtl",".md",".blend",".url")): tous.setdefault(p,[])
for p,ou in sorted(tous.items()):
    if p.startswith(("scripts/","scenes/","outils/")) and os.path.exists(F+p): continue
    voulus.add(p); x=next((X+p for X in ou if os.path.isfile(X+p)),None)
    if x: lier(x,F+p); continue
    if p.startswith(".godot/imported/"):
        m=re.sub(r"(-[0-9a-f]{32})\..*$",r"\1.md5",p)[16:]
        src=next((d for d in pool.get(m,{}).values() if os.path.isfile(d+"/"+p[16:])),None)
        if src: lier(src+"/"+p[16:],F+p); lies+=1
        else: manque.append(p)
        continue
    if p in idx:
        if os.path.exists(F+p) and os.path.getsize(F+p): continue
        os.makedirs(os.path.dirname(F+p),exist_ok=True)
        open(F+p,"wb").write(b"" if p in imp and not p.startswith("assets/sons/") and not p.startswith("assets/musiques/") else blob(idx[p]))
    elif p+".import" in tous: os.makedirs(os.path.dirname(F+p),exist_ok=True); open(F+p,"wb").close()
    else: manque.append(p)
n=0
for d,s,fs in os.walk(F):
    if "/.git" in d+"/" and "/.github" not in d and "/.git/" in d+"/": s[:]=[]; continue
    for f in fs:
        p=os.path.relpath(os.path.join(d,f),F)
        if p not in voulus: os.remove(F+p); n+=1
t=sum(os.path.getsize(F+p) for p in voulus if os.path.exists(F+p))
print("film/ :",len(voulus),"fichiers,",t>>20,"Mo ; liens",lies,"; retirés",n,"; introuvables",len(manque),manque[:5])
