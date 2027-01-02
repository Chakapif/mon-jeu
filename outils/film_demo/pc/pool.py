"""pool.py : où sont, dans les copies de travail du PC, les ressources déjà importées. Écrit pool.json {nom.md5: {empreinte: dossier}} et la.txt."""
import glob,os,hashlib,json
R=os.path.expanduser("~/.cache/mon-jeu-tests/"); p={}
for d in glob.glob(R+"*/*/.godot/imported")+[os.path.expanduser("~/project/mon-jeu/.godot/imported")]:
    if "/clips-pc/film/" in d or not os.path.isdir(d): continue
    for n in os.listdir(d):
        if n.endswith(".md5"):
            h=hashlib.md5(open(d+"/"+n,"rb").read()).hexdigest()[:12]; p.setdefault(n,{}).setdefault(h,d)
S=R+"clips-pc/"; json.dump(p,open(S+"pool.json","w")); open(S+"wt/outils/film_demo/tmp_la.txt","w").write("\n".join(n+" "+h for n in p for h in p[n])); print(len(p),"ressources")
