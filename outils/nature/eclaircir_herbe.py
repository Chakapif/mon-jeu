# eclaircir_herbe.py <entrée> <sortie> : pied des touffes éclairci, tiges noires relevées, gazon court aux bords rongés
import sys, numpy as np
from PIL import Image
a=np.asarray(Image.open(sys.argv[1]).convert('RGBA'),float)/255
lin=lambda c: np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4); srgb=lambda l: np.where(l<=.0031308,l*12.92,1.055*np.clip(l,0,1)**(1/2.4)-.055)
H,W=a.shape[:2]; n=W//4; rgb=lin(a[...,:3]); al=a[...,3].copy(); rng=np.random.default_rng(7); y=np.arange(H)/(H-1)
for k in range(4):
    s=slice(k*n,(k+1)*n); t=rgb[:,s]; m=al[:,s]>.36; l=t.mean(2)
    voulu=np.interp(y,[0,.45,.75,1],[.36,.25,.14,.085]); ligne=np.array([l[i][m[i]].mean() if m[i].sum()>3 else np.nan for i in range(H)])
    ok=~np.isnan(ligne); ligne=np.interp(np.arange(H),np.where(ok)[0],ligne[ok]); ligne=np.convolve(np.pad(ligne,12,'edge'),np.ones(25)/25,'valid')
    t=t*np.clip(voulu/ligne,1,5)[:,None,None]; l=t.mean(2)
    bas=.45*voulu[:,None]; paille=np.array([1.22,1.0,.70]); f=np.clip((bas-l)/bas,0,1)[...,None]   # rien de plus noir que 42 % de la moyenne
    t=t+f*paille*bas[...,None]*.9
    rgb[:,s]=t
# variante 3 (gazon court) : isolée, elle faisait une barre droite. À la place, une petite touffe basse et large,
# tirée des deux premières, retournée et plus courte
def petite(k,h,l):
    f=al[:,k*n:(k+1)*n]; t=np.dstack([rgb[:,k*n:(k+1)*n]*f[...,None],f])[:,::-1]   # couleur multipliée par la transparence : pas de bord noir
    im=[np.asarray(Image.fromarray(t[...,c].astype('float32')).resize((l,h),Image.LANCZOS)) for c in range(4)]
    o=np.zeros((H,n,4)); x=(n-l)//2; im=np.dstack(im); im[...,:3]/=np.maximum(im[...,3:],.02); o[H-h:,x:x+l]=im; return np.clip(o,0,1)
A,B=petite(1,int(H*.62),int(n*.92)),petite(0,int(H*.55),int(n*.80)); m=(B[...,3:]>.36)
C=np.where(m,B,A); rgb[:,2*n:3*n]=C[...,:3]; al[:,2*n:3*n]=C[...,3]
# les bords transparents prennent la couleur voisine : pas de liseré sombre dans les versions réduites
o=np.dstack([srgb(np.clip(rgb,0,1)),al]); Image.fromarray((o*255+.5).astype('uint8'),'RGBA').save(sys.argv[2],lossless=False,quality=92,method=6,exact=True)
