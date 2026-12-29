# points.py <id>... : dessin rapide au point (pas de Blender) : dessus, dessous, côté, bout
import sys; import os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from glb import *; from PIL import Image; import io
B=os.environ.get('KR','.').rstrip('/')+'/'
def lire(k):
    g=Glb(B+f'sources/{k}/modele.glb'); j=g.j; im={}; V=[];C=[];N=[]
    def monde(i,M,vu):
        n=j['nodes'][i]; L=np.eye(4)
        if 'matrix' in n: L=np.array(n['matrix']).reshape(4,4).T
        else:
            if 'scale' in n: L[:3,:3]*=n['scale']
            if 'rotation' in n:
                x,y,z,w=n['rotation']; R=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]); L[:3,:3]=R@L[:3,:3]
            if 'translation' in n: L[:3,3]=n['translation']
        M=M@L
        if 'mesh' in n and n['mesh'] not in vu: vu[n['mesh']]=M
        for c in n.get('children',[]): monde(c,M,vu)
    vu={}; [monde(i,np.eye(4),vu) for i in j['scenes'][j.get('scene',0)]['nodes']]
    for a,m in enumerate(j['meshes']):
        for p in m['primitives']:
            v=g.acc(p['attributes']['POSITION']); M=vu.get(a,np.eye(4)); v=v@M[:3,:3].T+M[:3,3]; n=g.acc(p['attributes']['NORMAL'])@M[:3,:3].T if 'NORMAL' in p['attributes'] else np.ones_like(v); c=np.full((len(v),3),150.)
            t=j['materials'][p.get('material',0)].get('pbrMetallicRoughness',{}).get('baseColorTexture')
            if t:
                s=j['textures'][t['index']]['source']
                if s not in im: w=j['bufferViews'][j['images'][s]['bufferView']]; im[s]=np.asarray(Image.open(io.BytesIO(g.b[w.get('byteOffset',0):w.get('byteOffset',0)+w['byteLength']])).convert('RGB')).astype(float)
                u=g.acc(p['attributes']['TEXCOORD_0']); I=im[s]; h,l=I.shape[:2]; c=I[(np.clip(u[:,1]%1,0,.9999)*h).astype(int),(np.clip(u[:,0]%1,0,.9999)*l).astype(int)]
            V.append(v);C.append(c);N.append(n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-9))
    return np.vstack(V),np.vstack(C),np.vstack(N)
def vue(V,C,N,d,h,T=640,cadre=None,g=1):
    d=np.array(d,float);d/=np.linalg.norm(d); r=np.cross(h,d);r/=np.linalg.norm(r);u=np.cross(d,r); P=np.stack((V@r,V@u,V@d),1); lo,hi=(P.min(0),P.max(0)) if cadre is None else cadre; e=max(hi[0]-lo[0],hi[1]-lo[1])*1.04; c=(lo+hi)/2
    x=((P[:,0]-c[0])/e+.5)*T; y=(.5-(P[:,1]-c[1])/e)*T; o=np.argsort(P[:,2]); L=np.clip(N@(d*.6+u*.5+r*-.4),0,1)*.8+.25; I=np.full((T,T,3),24.)
    q=(C*L[:,None])[o]; X=x[o].astype(int);Y=y[o].astype(int)
    for a in range(-g,g+1):
        for b in range(-g,g+1):
            k=(X+a>=0)&(X+a<T)&(Y+b>=0)&(Y+b<T); I[Y[k]+b,X[k]+a]=q[k]
    return Image.fromarray(np.clip(I,0,255).astype(np.uint8))
if __name__=='__main__':
    for k in sys.argv[1:]:
        V,C,N=lire(k); print(k,len(V),V.min(0).round(3),V.max(0).round(3)); p=Image.new('RGB',(1300,1300))
        for n,(d,h) in enumerate((((0,1,0),(0,0,-1)),((0,-1,0),(0,0,-1)),((0,0,1),(0,1,0)),((1,0,0),(0,1,0)))): p.paste(vue(V,C,N,d,h),(n%2*650,n//2*650))
        p.save(B+f'rendus/p_{k}.jpg',quality=88)
