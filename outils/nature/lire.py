# lire.py : lit les modèles .gltf de NATURE_TRAVAIL/sources (maillages, matières) pour les outils de la nature ; une bibliothèque, pas une commande.
import json,numpy as np,os,sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from chemins_surs import verifier_chemins  # noqa: E402
B=os.environ['NATURE_TRAVAIL']+'/'+'sources/'
T={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}; N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
class Gltf:
    def __init__(s,n):
        s.d=B+n+'/'; verifier_chemins(s.d+n+'.gltf',s.d); s.g=json.load(open(s.d+n+'.gltf')); s.b=np.memmap(s.d+s.g['buffers'][0]['uri'],dtype='u1',mode='r')
    def acc(s,i):
        a=s.g['accessors'][i]; v=s.g['bufferViews'][a['bufferView']]; n=N[a['type']]; dt=np.dtype(T[a['componentType']]); o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',0) or dt.itemsize*n
        if st==dt.itemsize*n: r=np.frombuffer(s.b,dt,a['count']*n,o).reshape(a['count'],n)
        else: r=np.ndarray((a['count'],n),dt,s.b,o,(st,dt.itemsize)).copy()
        return r
    def maille(s,m,mot):
        # triangles d'une matière : positions, uv, normales, indices
        for p in s.g['meshes'][m]['primitives']:
            if mot in s.g['materials'][p['material']]['name']:
                a=p['attributes']; return s.acc(a['POSITION']),(s.acc(a['TEXCOORD_0']) if 'TEXCOORD_0' in a else None),s.acc(a['NORMAL']),s.acc(p['indices']).reshape(-1,3)
    def matieres(s,m): return [s.g['materials'][p['material']]['name'] for p in s.g['meshes'][m]['primitives']]
