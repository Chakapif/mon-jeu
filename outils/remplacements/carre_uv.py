# carre_uv.py scan.gltf : le plus grand carré de pierre pleine dans l image du scan, pour peindre le dessous que mailles.py ferme
import json,os,sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from chemins_surs import verifier_chemins  # noqa: E402
d=os.path.dirname(os.path.abspath(sys.argv[1]))+'/'; verifier_chemins(sys.argv[1],d)
import numpy as np
from PIL import Image,ImageDraw
from scipy import ndimage
g=json.load(open(sys.argv[1]))
b=np.fromfile(d+g['buffers'][0]['uri'],dtype='u1')
def acc(i):
    a=g['accessors'][i]; v=g['bufferViews'][a['bufferView']]; n={'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']]; t={5126:'<f4',5125:'<u4',5123:'<u2'}[a['componentType']]
    return np.frombuffer(b,t,a['count']*n,v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n)
p=g['meshes'][0]['primitives'][0]; uv=acc(p['attributes']['TEXCOORD_0']); F=acc(p['indices']).reshape(-1,3)
S=1024; im=Image.new('L',(S,S),0); dr=ImageDraw.Draw(im)
for f in F: dr.polygon([(uv[k,0]*S,uv[k,1]*S) for k in f],fill=255)
m=np.array(im)>0; dist=ndimage.distance_transform_cdt(m,metric='chessboard'); y,x=np.unravel_index(dist.argmax(),dist.shape); r=dist.max()*0.8
print(json.dumps({"centre_uv":[round(x/S,4),round(y/S,4)],"demi":round(r/S,4)}))
