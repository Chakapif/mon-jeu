# alleger.py <zip dans $BANQUE> <sortie.glb> [cote max=2048] [--marque-druide] : zip Sketchfab -> un seul GLB, textures JPG, auteur et licence gardés dans le fichier
import sys,os,json,zipfile,struct,numpy as np,cv2
from urllib.parse import unquote
z=zipfile.ZipFile(os.path.expandvars(sys.argv[1])); sortie=sys.argv[2]; cote=int(sys.argv[3]) if len(sys.argv)>3 and sys.argv[3].isdigit() else 2048
g=json.loads(z.read('scene.gltf')); b=bytearray(z.read(unquote(g['buffers'][0]['uri'])))
alpha={g['textures'][m['pbrMetallicRoughness']['baseColorTexture']['index']]['source'] for m in g.get('materials',[]) if m.get('alphaMode','OPAQUE')!='OPAQUE' and 'baseColorTexture' in m.get('pbrMetallicRoughness',{})}
for i,im in enumerate(g.get('images',[])):
    n=unquote(im.pop('uri')); a=cv2.imdecode(np.frombuffer(z.read(n),'u1'),cv2.IMREAD_UNCHANGED); h,w=a.shape[:2]
    if a.dtype!=np.uint8: a=(a/257).astype('u1')
    if '--marque-druide' in sys.argv and 'normal' in n:
        a=a[...,:3].copy(); x0,x1,y0,y1=1137,1475,1761,1935; r=a[y0:y1,x0:x1].astype('f4'); s=a[y0:y1,x0-360:x1-360].astype('f4')
        e=np.abs(r-cv2.medianBlur(a[y0:y1,x0:x1],5).mean((0,1))).max(2); m=np.zeros(e.shape,'u1'); m[40:140,35:300]=(e>28)[40:140,35:300]
        m=cv2.dilate(m,np.ones((9,9),'u1')); f=cv2.GaussianBlur(m.astype('f4'),(0,0),2.2); f=np.clip(f*1.6,0,1)[...,None]; q=r*(1-f)+s*f; print('marque : points touchés',int(m.sum()))
        cv2.imwrite('marque-apres.jpg',cv2.resize(np.vstack([r,q]).astype('u1'),(900,926)),[1,82]); a[y0:y1,x0:x1]=q.round().astype('u1')
    if max(h,w)>cote: a=cv2.resize(a,(w*cote//max(h,w),h*cote//max(h,w)),interpolation=cv2.INTER_AREA)
    png=i in alpha and a.ndim==3 and a.shape[2]==4
    if a.ndim==3 and a.shape[2]==4 and not png: a=a[...,:3]
    d=cv2.imencode('.png' if png else '.jpg',a,[] if png else [1,94 if 'normal' in n else 90])[1].tobytes()
    while len(b)%4: b.append(0)
    im.update(mimeType='image/png' if png else 'image/jpeg',bufferView=len(g['bufferViews'])); im.setdefault('name',os.path.basename(n)); g['bufferViews'].append(dict(buffer=0,byteOffset=len(b),byteLength=len(d))); b+=d
    print(n,(w,h),'->',a.shape[:2][::-1],len(d)//1024,'Ko')
while len(b)%4: b.append(0)
g['buffers']=[dict(byteLength=len(b))]; j=json.dumps(g,ensure_ascii=False).encode(); j+=b' '*(-len(j)%4)
open(sortie,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(j)+len(b))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(b),b'BIN\0')+b); print(sortie,os.path.getsize(sortie)//1024,'Ko', g['asset'].get('extras',{}).get('license'))
