#!/usr/bin/env python3
# bronze.py entree.glb sortie.glb : le bronze de Benkei, plus sombre. Le vert-de-gris reste sur les coulures claires, le métal brun revient sur le reste ; un peu de métal pour qu'il accroche la lune.
import sys,os; A_=os.path.dirname(os.path.abspath(__file__)); sys.path[:0]=[A_,os.path.dirname(A_),os.path.dirname(A_)+'/orque']; import numpy as np
from glbmat import lire,ecrire,img,ajoute_img; from fabrique import srgb; from PIL import Image
j,B=lire(sys.argv[1]); B=bytearray(B); lin=lambda a:np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4)
for m in j['materials']:
    if m['name'] in('fer_vieux','bois_noir'): continue
    p=m['pbrMetallicRoughness']; C=lin(np.asarray(img(j,B,p['baseColorTexture']['index']).convert('RGB'),float)/255); L=C@[.2126,.7152,.0722]; lo,hi=np.percentile(L,[8,92]); t=np.clip((L-lo)/(hi-lo+1e-6),0,1)[...,None]
    brun=np.array([.050,.036,.022]); vert=np.array([.105,.135,.105]); teinte=C/(L[...,None]+1e-4); teinte/=teinte.mean((0,1)); N=(brun*(1-t**1.6)+vert*t**1.6)*(.55+.45*teinte)*(.55+.9*t); print(m['name'],'lumière',L.mean().round(3),'->',(N@[.2126,.7152,.0722]).mean().round(3))
    p['baseColorTexture']=dict(index=ajoute_img(j,B,Image.fromarray(srgb(N)),90)); p.pop('metallicRoughnessTexture',None); p.pop('baseColorFactor',None); p['metallicFactor']=.45; p['roughnessFactor']=.62
from elaguer import elaguer; j,B=elaguer(j,B); ecrire(sys.argv[2],j,B)
