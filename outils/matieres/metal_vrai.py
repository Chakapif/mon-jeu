#!/usr/bin/env python3
"""metal_vrai.py entree.glb sortie.glb : rend leur métal aux armures qui sortent noires dans le jeu.

Beaucoup de modèles rangent la couleur du métal dans le reflet (« specular ») et mettent du noir dans la couleur.
Godot ignore ce reflet : l'armure devient du plastique noir. Ici, chaque point est converti vers couleur + métal
(formule de conversion publiée par Khronos), la rugosité est gardée. Les autres matières ne changent pas.
--metal=0.35 : part de métal, 1 sinon. Un métal pur sort presque noir là où il n'y a pas de reflets.
--teinte=0.4 : assombrit la couleur du métal seul. À 35 % de métal, l'acier sort blanc sans ce réglage.
Un modèle à la fois, moins de 1 Go. Regarder ensuite dans le vrai jeu.
"""
import json,struct,io,sys; import numpy as np; from PIL import Image
def lire(f): b=open(f,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; return json.loads(b[20:20+n]),bytearray(b[28+n:])
def image(j,B,t):
    x=j['textures'][t]; s=x.get('extensions',{}).get('EXT_texture_webp',{}).get('source',x.get('source')); v=j['bufferViews'][j['images'][s]['bufferView']]; o=v.get('byteOffset',0); return Image.open(io.BytesIO(bytes(B[o:o+v['byteLength']])))
def ajoute(j,B,im):
    f=io.BytesIO(); im.save(f,'JPEG',quality=90,subsampling=0); d=f.getvalue(); B+=b'\0'*(-len(B)%4); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=len(d))); B+=d; j['images'].append(dict(bufferView=len(j['bufferViews'])-1,mimeType='image/jpeg')); j['textures'].append(dict(source=len(j['images'])-1)); return dict(index=len(j['textures'])-1)
lin=lambda a:np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4); ecran=lambda C:(np.where(C<.0031308,C*12.92,1.055*np.clip(C,1e-6,1)**(1/2.4)-.055).clip(0,1)*255).round().astype('u1'); clair=lambda C:np.sqrt((C**2)@np.array([.299,.587,.114]))
def convertir(e,s,part=1.,teinte=1.):
    j,B=lire(e); fait=0
    for m in j['materials']:
        X=m.get('extensions',{}); sg=X.get('KHR_materials_pbrSpecularGlossiness'); sp=X.get('KHR_materials_specular'); p=m.setdefault('pbrMetallicRoughness',{})
        if sg: td,fd,ts,fs=sg.get('diffuseTexture'),sg.get('diffuseFactor',[1,1,1,1])[:3],sg.get('specularGlossinessTexture'),sg.get('specularFactor',[1,1,1])
        elif sp and 'specularColorTexture' in sp and p.get('metallicFactor',1)==0: td,fd,ts,fs=p.get('baseColorTexture'),p.get('baseColorFactor',[1,1,1,1])[:3],sp['specularColorTexture'],sp.get('specularColorFactor',[1,1,1])
        else: continue
        if ts is None: continue
        S=image(j,B,ts['index']).convert('RGBA'); R=S.size; c=lambda im:lin(np.asarray(im.convert('RGB').resize(R,Image.LANCZOS),'f4')/255); D=(c(image(j,B,td['index'])) if td else np.ones((R[1],R[0],3),'f4'))*np.array(fd,'f4'); P=c(S)*np.array(fs,'f4')
        r=p.get('metallicRoughnessTexture'); rug=1-np.asarray(S)[...,3]/255*sg.get('glossinessFactor',1) if sg else (np.asarray(image(j,B,r['index']).convert('RGB').resize(R),'f4')[...,1]/255 if r else 1.)*p.get('roughnessFactor',1); rug=np.broadcast_to(rug,D.shape[:2])
        un=1-P.max(2); d,q=clair(D),clair(P); b=d*un/.96+q-.08; M=np.where(q<.04,0,((-b+np.sqrt(np.maximum(b*b-.16*(.04-q),0)))/.08).clip(0,1)); a=M[...,None]; C1=D*(un/.96/np.maximum(1-M,1e-3))[...,None]; C2=(P-.04*(1-a))/np.maximum(a,1e-3); C=(C1*(1-a*a)+C2*a*a).clip(0,1)
        C=C*(1-a*(1-teinte))
        O=np.stack([np.ones_like(M),rug,M*part],2); alpha=p.get('baseColorFactor',[1,1,1,1])[3]; p.update(baseColorTexture=ajoute(j,B,Image.fromarray(ecran(C))),baseColorFactor=[1,1,1,alpha],metallicRoughnessTexture=ajoute(j,B,Image.fromarray((O*255).round().clip(0,255).astype('u1'))),metallicFactor=1,roughnessFactor=1)
        for k in('KHR_materials_pbrSpecularGlossiness','KHR_materials_specular','KHR_materials_ior'): X.pop(k,None)
        X or m.pop('extensions',None); w=M>.5; print(f"{m.get('name')} : métal sur {w.mean():.0%} de l'image, couleur du métal {C[w].mean() if w.any() else 0:.0%}, du reste {C[~w].mean() if (~w).any() else 0:.1%} (avant : {D.mean():.1%})"); fait+=1
        if td and td.get('extensions') or ts.get('extensions'): print('  attention : image déplacée (KHR_texture_transform), à vérifier')
        if m.get('alphaMode','OPAQUE')!='OPAQUE': print('  attention : matière transparente, la transparence n\'est pas reprise')
    if not fait: sys.exit('rien à convertir : aucune matière de ce genre')
    U=json.dumps([m.get('extensions') for m in j['materials']])
    for k in('extensionsUsed','extensionsRequired'):
        if k in j: j[k]=[x for x in j[k] if not x.startswith(('KHR_materials_pbrSpec','KHR_materials_specular','KHR_materials_ior')) or x in U]; j[k] or j.pop(k)
    B+=b'\0'*(-len(B)%4); j['buffers'][0]['byteLength']=len(B); t=json.dumps(j,separators=(',',':')).encode(); t+=b' '*(-len(t)%4); open(s,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(t)+len(B))+struct.pack('<I4s',len(t),b'JSON')+t+struct.pack('<I4s',len(B),b'BIN\0')+bytes(B)); print('ÉCRIT',s,round((len(t)+len(B))/1e6,1),'Mo')
if __name__=='__main__':
    o=dict(a[2:].split('=') for a in sys.argv[1:] if a.startswith(('--metal=','--teinte='))); a=[x for x in sys.argv[1:] if not x.startswith('--')]
    if len(a)!=2 or a[0]==a[1]: sys.exit(__doc__)
    convertir(a[0],a[1],float(o.get('metal',1)),float(o.get('teinte',1)))
