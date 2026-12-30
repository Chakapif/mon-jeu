# glb.py : lit un .glb en tableaux numpy pour les outils du poulpe ; une bibliothèque, pas une commande.
import json,numpy as np
T={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}; N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
class Glb:
    def __init__(s,f):
        b=open(f,'rb').read(); n=int.from_bytes(b[12:16],'little'); s.j=json.loads(b[20:20+n]); s.b=b[28+n:]
    def acc(s,i):
        a=s.j['accessors'][i]; v=s.j['bufferViews'][a['bufferView']]; t=T[a['componentType']]; c=N[a['type']]; o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',0) or c*np.dtype(t).itemsize
        r=np.ndarray((a['count'],c),t,s.b,o,(st,np.dtype(t).itemsize)); return r.copy()
