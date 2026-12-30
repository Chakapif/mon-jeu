# rochers.py : les rochers de petits.py, étirés à la taille des anciens rochers de la carte (leurs boîtes et leurs noms ci-dessous), puis
# rangés dans jeu/ sous leur nom d'aujourd'hui
import os
import json,struct,numpy as np
from glb import ecrire
B=os.environ['NATURE_TRAVAIL']+'/'; O=B+'produits/'
def lire_glb(p):
    b=open(p,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+n]); d=b[28+n:]; r={}
    a=j['meshes'][0]['primitives'][0]
    def acc(i):
        x=j['accessors'][i]; v=j['bufferViews'][x['bufferView']]; k={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[x['type']]; return np.frombuffer(d,'<f4' if x['componentType']==5126 else '<u4',x['count']*k,v['byteOffset']).reshape(-1,k)
    return acc(a['attributes']['POSITION']),acc(a['attributes']['NORMAL']),acc(a['attributes']['TEXCOORD_0']),acc(a['indices']).reshape(-1,3)
JEU=dict(Rock_3_M='bloc_a',Rock_3_N='bloc_b',Rock_3_O='bloc_c',Rock_1_N='menhir_a',Rock_1_O='menhir_b',Rock_1_Q='menhir_c',Rock_1_A='caillou_a',Rock_2_A='caillou_b',Rock_3_A='caillou_c')
if __name__=='__main__':
    os.makedirs(B+'jeu',exist_ok=True)
    for nom,src,mi,ma in (('Rock_3_M','bloc_a',(-1.55,-.95,-1.44),(1.94,1.96,1.40)),('Rock_3_N','bloc_b',(-1.72,-.75,-1.61),(1.80,1.93,1.42)),('Rock_3_O','bloc_a',(-1.50,-.95,-1.49),(2.01,2.0,1.46)),('Rock_1_N','menhir_a',(-1.2,-.45,-1.35),(1.17,4.5,.95)),('Rock_1_O','menhir_b',(-1.1,-.45,-1.1),(1.1,4.58,1.1)),('Rock_1_Q','menhir_c',(-1.25,-.45,-1.45),(1.02,4.28,1.3)),
        ('Rock_2_A','caillou_a',(-.16,-.05,-.14),(.16,.2,.14)),('Rock_1_A','caillou_c',(-.38,-.08,-.36),(.36,.48,.36)),('Rock_3_A','caillou_d',(-.58,-.2,-.44),(.5,.36,.44))):
        P,N,U,F=lire_glb(O+src+'.glb')
        if nom=='Rock_3_O': P=P[:,[2,1,0]]*[1,1,-1]; N=N[:,[2,1,0]]*[1,1,-1]
        a,b=P.min(0),P.max(0); s=(np.array(ma)-mi)/(b-a); Q=(P-a)*s+mi; N=N/s; N/=np.linalg.norm(N,axis=1)[:,None]; ecrire(B+'jeu/'+JEU[nom]+'.glb',[dict(P=Q,N=N,UV=U,F=F,nom=nom)],nom); print(nom,'étirement',s.round(2))
