#!/usr/bin/env python3
# elaguer.py entree.glb sortie.glb : enlève d'un .glb tout ce qui ne sert plus (images, maillages, valeurs, morceaux de données), sans rien changer à ce qu'on voit.
import sys,os; sys.path[:0]=[os.path.dirname(os.path.dirname(os.path.abspath(__file__)))]; from glbmat import lire,ecrire
def elaguer(j,B):
    def garde(cle,ut): L=sorted(x for x in ut if x is not None); r={x:k for k,x in enumerate(L)}; j[cle]=[j[cle][x] for x in L] if j.get(cle) else []; return r
    r=garde('meshes',{n.get('mesh') for n in j['nodes']}); [n.update(mesh=r[n['mesh']]) for n in j['nodes'] if 'mesh' in n]
    r=garde('skins',{n.get('skin') for n in j['nodes']}); [n.update(skin=r[n['skin']]) for n in j['nodes'] if 'skin' in n]
    P=[p for m in j['meshes'] for p in m['primitives']]; r=garde('materials',{p.get('material') for p in P}); [p.update(material=r[p['material']]) for p in P if 'material' in p]
    T=[]
    def tex(o):
        if isinstance(o,dict):
            for k,v in o.items(): T.append(v) if k.endswith('Texture') and isinstance(v,dict) and 'index' in v else tex(v)
        elif isinstance(o,list): [tex(x) for x in o]
    tex(j['materials']); r=garde('textures',{t['index'] for t in T}); [t.update(index=r[t['index']]) for t in T]
    S=[(t,'source') for t in j['textures'] if 'source' in t]+[(e,'source') for t in j['textures'] for e in t.get('extensions',{}).values() if 'source' in e]; r=garde('images',{o[k] for o,k in S}); [o.update({k:r[o[k]]}) for o,k in S]
    A=[(p['attributes'],k) for p in P for k in p['attributes']]+[(p,'indices') for p in P if 'indices' in p]+[(s,'inverseBindMatrices') for s in j['skins'] if 'inverseBindMatrices' in s]+[(s,k) for a in j.get('animations',[]) for s in a['samplers'] for k in('input','output')]; r=garde('accessors',{o[k] for o,k in A}); [o.update({k:r[o[k]]}) for o,k in A]
    V=[(a,'bufferView') for a in j['accessors']]+[(i,'bufferView') for i in j['images'] if 'bufferView' in i]; r=garde('bufferViews',{o[k] for o,k in V}); [o.update({k:r[o[k]]}) for o,k in V]; N=bytearray()
    for v in j['bufferViews']: o=v.get('byteOffset',0); N.extend(b'\0'*(-len(N)%4)); d=B[o:o+v['byteLength']]; v['byteOffset']=len(N); N.extend(d)
    for k in('meshes','skins','materials','textures','images','samplers'):
        if k in j and not j[k]: del j[k]
    return j,N
if __name__=='__main__': j,B=lire(sys.argv[1]); a=len(B); j,B=elaguer(j,B); print('allégé de',round((a-len(B))/1e6,1),'Mo'); ecrire(sys.argv[2],j,B)
