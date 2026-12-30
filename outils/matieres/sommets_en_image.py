#!/usr/bin/env python3
"""sommets_en_image.py entree.glb sortie.glb : range les couleurs par sommet (COLOR_0) dans une petite image.

Dans le jeu, les couleurs par sommet sortent bien plus sombres que prévu. Ici, chaque morceau reçoit une image
de 64 points de côté qui contient toutes ses teintes ; la forme et les gestes ne changent pas.
Un morceau qui a déjà une image de couleur, de relief ou de rugosité est laissé tel quel, et signalé.
"""
import json,struct,io,sys; import numpy as np; from PIL import Image
def lire(f): b=open(f,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; return json.loads(b[20:20+n]),bytearray(b[28+n:])
def acc(j,B,i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; t={5121:'u1',5123:'<u2',5126:'<f4'}[a['componentType']]; c={'VEC3':3,'VEC4':4}[a['type']]; s=np.dtype(t).itemsize*c; o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride') or s
    r=np.lib.stride_tricks.as_strided(np.frombuffer(bytes(B[o:o+(a['count']-1)*st+s]),'u1'),(a['count'],s),(st,1)).copy().view(t).reshape(-1,c).astype(float); return r/np.iinfo(t).max if t!='<f4' else r
def vue(j,B,d,**k): B+=b'\0'*(-len(B)%4); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=len(d),**k)); B+=d; return len(j['bufferViews'])-1
ecran=lambda C:(np.where(C<.0031308,C*12.92,1.055*np.clip(C,1e-6,1)**(1/2.4)-.055).clip(0,1)*255).round().astype('u1')
def convertir(e,s,R=64):
    j,B=lire(e); fait=0
    for M in j['meshes']:
        for p in M['primitives']:
            a=p['attributes']
            if 'COLOR_0' not in a: continue
            m=j['materials'][p['material']]; b=m.setdefault('pbrMetallicRoughness',{})
            if any(k in m for k in('normalTexture','occlusionTexture','emissiveTexture')) or 'baseColorTexture' in b or 'metallicRoughnessTexture' in b: print(m.get('name'),': a déjà une image, laissé tel quel'); continue
            C4=acc(j,B,a['COLOR_0']); C=C4[:,:3]*np.array(b.get('baseColorFactor',[1]*4)[:3]); c0=C.mean(0); U,S,Vt=np.linalg.svd((C-c0)[::max(1,len(C)//20000)],full_matrices=False); X=(C-c0)@Vt[:2].T; lo,hi=X.min(0),X.max(0); e_=np.maximum(hi-lo,1e-6); g=np.linspace(0,1,R); u,v=np.meshgrid(g,g); im=c0+(lo[0]+u*e_[0])[...,None]*Vt[0]+(lo[1]+v*e_[1])[...,None]*Vt[1]
            q=io.BytesIO(); Image.fromarray(ecran(im.clip(0,1))).save(q,'PNG'); i=vue(j,B,q.getvalue()); j.setdefault('images',[]).append(dict(bufferView=i,mimeType='image/png')); j.setdefault('samplers',[]).append(dict(magFilter=9729,minFilter=9729,wrapS=33071,wrapT=33071)); j.setdefault('textures',[]).append(dict(source=len(j['images'])-1,sampler=len(j['samplers'])-1))
            n=json.loads(json.dumps(m)); n['pbrMetallicRoughness'].update(baseColorTexture=dict(index=len(j['textures'])-1),baseColorFactor=[1,1,1,b.get('baseColorFactor',[1]*4)[3]]); j['materials'].append(n); p['material']=len(j['materials'])-1
            T=(((X-lo)/e_*(R-1)+.5)/R).astype('<f4'); w=vue(j,B,T.tobytes(),target=34962); j['accessors'].append(dict(bufferView=w,componentType=5126,count=len(T),type='VEC2')); a['TEXCOORD_0']=len(j['accessors'])-1; [a.pop(k) for k in list(a) if k.startswith('COLOR_') or k in('TEXCOORD_1','TANGENT')]
            perte=np.abs(C-(c0+X@Vt[:2])).max(); print(m.get('name'),': clarté moyenne',f'{(C@[.2126,.7152,.0722]).mean():.1%}',', écart de teinte au plus',f'{perte:.3f}','| ATTENTION : transparence par sommet perdue' if C4.shape[1]==4 and C4[:,3].min()<.99 else ''); fait+=1
    if not fait: sys.exit('rien à convertir')
    u=sorted({p['material'] for M in j['meshes'] for p in M['primitives']}); j['materials']=[j['materials'][k] for k in u]
    for M in j['meshes']:
        for p in M['primitives']: p['material']=u.index(p['material'])
    B+=b'\0'*(-len(B)%4); j['buffers'][0]['byteLength']=len(B); t=json.dumps(j,separators=(',',':')).encode(); t+=b' '*(-len(t)%4); open(s,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(t)+len(B))+struct.pack('<I4s',len(t),b'JSON')+t+struct.pack('<I4s',len(B),b'BIN\0')+bytes(B)); print('ÉCRIT',s,round((len(t)+len(B))/1e6,1),'Mo')
if __name__=='__main__':
    if len(sys.argv)!=3 or sys.argv[1]==sys.argv[2]: sys.exit(__doc__)
    convertir(sys.argv[1],sys.argv[2])
