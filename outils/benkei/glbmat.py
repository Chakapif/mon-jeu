# glbmat.py : lit et réécrit un .glb (tableaux, images, matières) pour les outils de Benkei ; une bibliothèque, pas une commande.
import json,struct,io,sys; import numpy as np; from PIL import Image
def lire(f):
    b=open(f,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; return json.loads(b[20:20+n]),b[28+n:]
def acc(j,B,i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; t={5121:'u1',5123:'u2',5125:'u4',5126:'f4',5120:'i1',5122:'i2'}[a['componentType']]; c={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]; s=np.dtype(t).itemsize*c; o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride') or s
    r=np.frombuffer(b''.join(B[o+k*st:o+k*st+s] for k in range(a['count'])),t).reshape(-1,c); return r/np.iinfo(t).max if a.get('normalized') else r
def img(j,B,t):
    x=j['textures'][t]; s=x.get('source',x.get('extensions',{}).get('EXT_texture_webp',{}).get('source')); v=j['bufferViews'][j['images'][s]['bufferView']]; o=v.get('byteOffset',0); return Image.open(io.BytesIO(B[o:o+v['byteLength']]))
def ecrire(f,j,B):
    B=bytes(B)+b'\0'*(-len(B)%4); j['buffers'][0]['byteLength']=len(B); t=json.dumps(j,separators=(',',':')).encode(); t+=b' '*(-len(t)%4); open(f,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(t)+len(B))+struct.pack('<I4s',len(t),b'JSON')+t+struct.pack('<I4s',len(B),b'BIN\0')+B); print('écrit',f,round((len(t)+len(B))/1e6,1),'Mo')
def ajoute_img(j,B,im,q=90):  # range une image de plus, rend le numéro de texture
    s=io.BytesIO(); im.save(s,'PNG' if im.mode=='RGBA' else 'JPEG',**({} if im.mode=='RGBA' else dict(quality=q))); d=s.getvalue(); B+=b'\0'*(-len(B)%4); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=len(d))); B+=d; j['images'].append(dict(bufferView=len(j['bufferViews'])-1,mimeType='image/png' if im.mode=='RGBA' else 'image/jpeg')); j['textures'].append(dict(source=len(j['images'])-1)); return len(j['textures'])-1
