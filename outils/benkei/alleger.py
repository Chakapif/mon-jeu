# alleger.py <motif dans $BANQUE> <sortie.glb> [triangles 250000] [image 2048] : ouvre le .zip s'il le faut, simplifie, images en WebP, un seul .glb sans extension de compression
import sys,os,glob,json,struct,zipfile,subprocess,shutil
from pathlib import Path
from urllib.parse import unquote
def verifier_chemins(f, racine):
    """Tout fichier cité par le modèle doit être dans [racine] : une archive piégée ferait entrer un autre fichier de l'ordinateur."""
    with open(f, "rb") as h:
        b = h.read(20); j = json.loads(h.read(struct.unpack("<I", b[12:16])[0])) if b[:4] == b"glTF" else json.loads(b + h.read())
    racine = Path(racine).resolve()
    for x in j.get("buffers", []) + j.get("images", []):
        u = unquote(x.get("uri", ""))
        if u and not u.startswith("data:") and not (Path(f).resolve().parent / u).resolve().is_relative_to(racine):
            sys.exit(f"chemin refusé, hors du dossier du modèle : {u}")
B=os.environ['BANQUE']; m,s=sys.argv[1:3]; but=int(sys.argv[3]) if len(sys.argv)>3 else 250000; im=sys.argv[4] if len(sys.argv)>4 else '2048'
f=max(glob.glob(f'{B}/{m}*')+glob.glob(f'{B}/*/{m}*')+glob.glob(f'{B}/*/*{m}*'),key=os.path.getsize); print('source',os.path.basename(f),os.path.getsize(f)>>20,'Mo')
racine=os.path.dirname(os.path.abspath(f))
if f.endswith('.zip'):
    d=racine='ouvert'; z=zipfile.ZipFile(f); r=os.path.realpath(d)
    assert all(Path(d,n).resolve().is_relative_to(r) for n in z.namelist()); z.extractall(d); f=next(os.path.join(a,x) for a,_,F in os.walk(d) for x in F if x.lower().endswith(('.gltf','.glb')))
verifier_chemins(f,racine)
if f.endswith('.glb'): h=open(f,'rb'); h.read(12); n,_=struct.unpack('<II',h.read(8)); j=json.loads(h.read(n))
else: j=json.load(open(f))
A=j['accessors']; t=sum((A[p['indices']] if 'indices' in p else A[p['attributes']['POSITION']])['count']//3 for M in j['meshes'] for p in M['primitives'])
print('triangles',t,'images',len(j.get('images',[])),'gestes',[a.get('name') for a in j.get('animations',[])][:20],'squelettes',len(j.get('skins',[])),'morceaux',[n.get('name') for n in j['nodes'] if 'mesh' in n][:25])
G=next(p for p in glob.glob(B+'/../outils/gltfpack/*')+[shutil.which('gltfpack') or ''] if p and os.path.isfile(p))
c=[G,'-i',f,'-o',s,'-noq','-kn','-tw','-tl',im]+(['-si',f'{but/t:.4f}'] if t>but else []); r=subprocess.run(c,capture_output=True,text=True); print(r.stdout[-600:],r.stderr[-600:]); print('RENDU',s,os.path.getsize(s)/1e6,'Mo'); sys.exit(r.returncode)
