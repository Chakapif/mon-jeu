# renomme.py <glb> <prefixe=cote,...> : images aux noms simples, réduites au côté voulu selon le début de leur nom
import sys,json,struct,numpy as np,cv2
f=sys.argv[1]; C=dict((a.split('=')[0],int(a.split('=')[1])) for a in sys.argv[2:])
b=open(f,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; g=json.loads(b[20:20+n]); B=b[28+n:]
N={'baseColor':'coul','metallicRoughness':'orm','normal':'rel'}; P={'carbine':'arme','sniper':'arme','arms':'bras','lens':'verre'}
img={im['bufferView']:im for im in g['images']}; out=bytearray()
for i,v in enumerate(g['bufferViews']):
    d=B[v.get('byteOffset',0):v.get('byteOffset',0)+v['byteLength']]
    if i in img:
        im=img[i]; a,k=im['name'].split('.')[0].split('_',1); im['name']=P[a]+'_'+N[k]; c=C.get(a)
        if c:
            x=cv2.imdecode(np.frombuffer(d,'u1'),cv2.IMREAD_UNCHANGED)
            if max(x.shape[:2])>c:
                x=cv2.resize(x,(c,c),interpolation=cv2.INTER_AREA); d=cv2.imencode('.jpg',x,[1,90])[1].tobytes()
        print(im['name'],len(d)//1024,'Ko')
    while len(out)%4: out.append(0)
    v['byteOffset']=len(out); v['byteLength']=len(d); out+=d
while len(out)%4: out.append(0)
g['buffers']=[dict(byteLength=len(out))]; j=json.dumps(g,ensure_ascii=False).encode(); j+=b' '*(-len(j)%4)
open(f,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(j)+len(out))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(out),b'BIN\0')+out); print(f,(28+len(j)+len(out))//1024,'Ko')
