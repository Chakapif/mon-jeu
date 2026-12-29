# variation.png : deux nappes de taches larges (R 5 à 12 m, G 15 à 40 m), répétée tous les 128 m
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
def nappe(g,L):
    r=np.random.default_rng(g); a=0
    for s,p in L: b=gaussian_filter(r.random((256,256)),s,mode='wrap'); a=a+p*(b-b.mean())/b.std()
    a=(a-a.mean())/a.std(); return np.clip(.5+.17*a,0,1)
im=np.dstack([nappe(5,[(3,.6),(8,1),(1.2,.35)]),nappe(6,[(12,1),(26,.8)]),np.zeros((256,256))])
Image.fromarray((im*255).astype('u1')).save(os.environ['NATURE_TRAVAIL']+'/produits/variation.png'); print(im[...,:2].mean((0,1)),im[...,:2].std((0,1)))
