# prendre_ph.py res nom... : télécharge le glTF (et ses textures) d'un modèle Poly Haven CC0
import json,os,sys,subprocess
B=os.environ['NATURE_TRAVAIL']+'/'; res=sys.argv[1]
for n in sys.argv[2:]:
    f=B+f'brouillons/fiches/{n}.json'
    if not os.path.exists(f) or os.path.getsize(f)<50: subprocess.run(['curl','-sS','--retry','8','--retry-all-errors','--retry-delay','3','-m','60','-o',f,'https://api.polyhaven.com/files/'+n])
    j=json.load(open(f)); d=B+'sources/'+n; os.makedirs(d,exist_ok=True)
    if 'gltf' in j:
        g=j['gltf'].get(res,j['gltf']['1k'])['gltf']; L=[(n+'.gltf',g['url'],g['size'])]+[(k,v['url'],v['size']) for k,v in g['include'].items() if '_arm' not in k and '_rough' not in k]
    else: L=[(k+'.jpg',j[k][res]['jpg']['url'],j[k][res]['jpg']['size']) for k in ('Diffuse','nor_gl','Displacement') if k in j]
    for k,u,s in L:
        p=os.path.normpath(os.path.join(d,k)); assert p.startswith(d+os.sep) and p.rsplit('.',1)[1] in ('gltf','bin','jpg','png')
        os.makedirs(os.path.dirname(p),exist_ok=True)
        for e in range(8):
            if os.path.exists(p) and os.path.getsize(p)==s: break
            subprocess.run(['curl','-sSL','-C','-','--retry','8','--retry-all-errors','--retry-delay','3','-o',p,u])
            if os.path.exists(p) and os.path.getsize(p)>s: os.remove(p)
        else: print('RATE',k)
    print('ok',n,flush=True)
