# cuire.py essence indice nb_grappes nb_modeles : dessine à plat des branches de l'arbre source (vue de dessus et de côté)
import os
import sys,numpy as np,json
from lire import Gltf
from PIL import Image
from scipy.spatial import cKDTree
from scipy.cluster.vq import kmeans2
n,i,NG,NM=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),int(sys.argv[4]); g=Gltf(n); B=os.environ['NATURE_TRAVAIL']+'/'; S=B+'brouillons/'
rng=np.random.default_rng(3); z=np.load(S+f'seg_{n}_{i}.npz'); q,lab,R,C=z['q'],z['lab'],z['R'],z['C']
axe=lambda y: C[np.clip((np.asarray(y)/.5).astype(int),0,len(C)-1)][:,:2]
att=np.where(R[:,8]<.35)[0]; att=att[R[att,9]>.35]
# rattache les morceaux orphelins à la grosse branche la plus proche, de proche en proche
maitre=np.full(len(R),-1); maitre[att]=att; reste=[k for k in range(len(R)) if maitre[k]<0]
base=R[:,2:5]
for tour in range(6):
    ok=np.isin(lab,np.where(maitre>=0)[0]); t=cKDTree(q[ok]); l2=lab[ok]; d,j=t.query(base[reste]); o=np.argsort(d); n2=max(1,len(reste)//(6-tour))
    for a in o[:n2]: maitre[reste[a]]=maitre[l2[j[a]]]
    reste=[k for k in reste if maitre[k]<0]
    if not reste: break
P,U,N,F=g.maille(i,'_twig'); F=np.asarray(F)
c0=P[F[:,0]]; d,j=cKDTree(q).query(c0,workers=4); proprio=maitre[lab[j]]
print('brindilles',len(F),'distance à la branche',np.round(np.percentile(d,[50,90,99]),3))
# grappes : branches voisines (même direction, même hauteur)
b=R[att]; a0=axe(b[:,3]); ang=np.arctan2(b[:,7]-a0[:,1],b[:,5]-a0[:,0]); L=b[:,9]
X=np.c_[np.cos(ang)*1.3,np.sin(ang)*1.3,b[:,3]*.9]; w=X
# Le regroupement choisi pour le jeu est enregistré : kmeans2 en donne un autre selon la version de SciPy, donc d'autres arbres.
GR=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'grappes.json'))).get(f'{n}_{i}')
if GR and len(GR)==len(att) and max(GR)<NG: gr=np.array(GR)
else: print('ATTENTION : regroupement recalculé, les arbres ne seront pas ceux du jeu'); _,gr=kmeans2(X,min(NG,len(att)),seed=2,minit='++')
gm={int(k):int(gr[a]) for a,k in enumerate(att)}
gt=np.array([gm[k] for k in proprio]); 
al=np.asarray(Image.open(B+f'sources/{n}/alpha/twig_alpha.png').convert('L')); di=np.asarray(Image.open(B+f'sources/{n}/textures/{n}_twig_diff_1k.jpg').convert('RGB')).astype(np.float32)/255
bd=np.asarray(Image.open(B+f'sources/{n}/textures/{n}_bark_diff_1k.jpg').convert('RGB')).astype(np.float32)/255
BP,BU,BN,BF=g.maille(i,'_bark'); inv=cKDTree(q).query(BP)[1]; bt=np.array([gm[maitre[k]] for k in lab[inv][BF[:,0]]])
infos=[]
for k in range(gr.max()+1):
    m=gt==k
    if m.sum()<2000: continue
    p=c0[m]; s=att[gr==k]; h0=(R[s,3]*R[s,9]).sum()/R[s,9].sum(); a=axe([h0])[0]; v=p[:,[0,2]].mean(0)-a; th=np.arctan2(v[1],v[0]); e=np.array([np.cos(th),np.sin(th)]); sd=np.array([-e[1],e[0]])
    r=(p[:,[0,2]]-a)@e; t=(p[:,[0,2]]-a)@sd; y=p[:,1]-h0; lon=np.percentile(r,99.8); pen=np.polyfit(r,y,1)
    infos.append(dict(k=k,h=float(h0),th=float(th),lon=float(lon),larg=float(np.percentile(np.abs(t-0*t),99.6)*2),pente=float(pen[0]),y0=float(pen[1]),ep=float(np.percentile(y-np.polyval(pen,r),99.7)-np.percentile(y-np.polyval(pen,r),.3)),tri=int(m.sum()),a=[float(x) for x in a]))
infos.sort(key=lambda x:x['h']); json.dump(infos,open(S+f'grappes_{n}_{i}.json','w'))
print('grappes',len(infos),'longueur',np.round([x['lon'] for x in infos],1),'pente',np.round([x['pente'] for x in infos],2))
# modèles : bien fournis, longueurs réparties
S2=sorted(infos,key=lambda x:-x['tri']/max(x['lon']*x['larg'],.3)); S2=sorted(S2[:max(NM,int(len(S2)*.75))],key=lambda x:x['lon']); ch=[S2[int(round(t))] for t in np.linspace(len(S2)*.12,len(S2)-1,NM)]
D=float(sys.argv[5]) if len(sys.argv)>5 else 160.; SS=2; pl=[]
def points(P,U,N,F,tex,alpha,nb):
    V=P[F]; UV=U[F]; NN=N[F]; o=[]
    for _ in range(nb):
        w=rng.random((len(F),2)); w[w.sum(1)>1]=1-w[w.sum(1)>1]; w=np.c_[1-w.sum(1),w]
        x=(V*w[:,:,None]).sum(1); u=(UV*w[:,:,None]).sum(1); nn=(NN*w[:,:,None]).sum(1); H=tex.shape[0]; ix=np.clip((u[:,0]%1*H).astype(int),0,H-1); iy=np.clip((u[:,1]%1*H).astype(int),0,H-1)
        ok=np.ones(len(x),bool) if alpha is None else alpha[np.clip(iy*alpha.shape[0]//H,0,alpha.shape[0]-1),np.clip(ix*alpha.shape[1]//H,0,alpha.shape[1]-1)]>100
        o.append((x[ok],tex[iy,ix][ok],nn[ok]))
    return [np.concatenate(t) for t in zip(*o)]
for x in ch:
    m=np.where(gt==x['k'])[0]; mb=np.where(bt==x['k'])[0]; nb=int(np.clip(2.2e6/len(m),2,40))
    p,c,nn=points(P,U,N,F[m],di,al,nb); p2,c2,n2=points(BP,BU,BN,BF[mb],bd,None,250); p=np.r_[p,p2]; c=np.r_[c,c2*.8]; nn=np.r_[nn,n2]
    e=np.array([np.cos(x['th']),0,np.sin(x['th'])]); sd=np.array([-e[2],0,e[0]]); up=np.array([0,1.,0]); pe=x['pente']; ax=(e+pe*up)/np.hypot(1,pe); no=(up-pe*e)/np.hypot(1,pe); o=np.array([x['a'][0],x['h']+x['y0'],x['a'][1]])
    X=(p-o)@ax; Y=(p-o)@sd; Z=(p-o)@no; im={}
    for vue,(u,v,pr) in dict(plat=(X,Y,Z),cote=(X,Z,-Y)).items():
        L=x['lon']*np.hypot(1,pe)*1.02; l=x['larg']*1.08 if vue=='plat' else max(x['ep']*1.25,.35); W,H=int(L*D*SS),int(l*D*SS); ix=(u*D*SS).astype(int); iy=(H/2-v*D*SS).astype(int); ok=(ix>=0)&(ix<W)&(iy>=0)&(iy<H); ix,iy,zz,cc,n3=ix[ok],iy[ok],pr[ok],c[ok],nn[ok]
        o2=np.argsort(zz,kind='stable'); fl=(iy*W+ix)[o2]; img=np.zeros((H*W,4),np.float32); prof=np.full(H*W,-9.,np.float32); q1,q2=np.percentile(zz,[4,96]); oc=.5+.5*np.clip((zz-q1)/(q2-q1+1e-6),0,1); lum=.8+.2*np.clip(n3[:,1],0,1)
        img[fl,:3]=(cc*(oc*lum)[:,None])[o2]; img[fl,3]=1; img=img.reshape(H,W,4)
        A=img[:H//SS*SS,:W//SS*SS].reshape(H//SS,SS,W//SS,SS,4); al2=A[...,3].mean((1,3)); co=(A[...,:3]*A[...,3:]).sum((1,3))/np.maximum(A[...,3:].sum((1,3)),1e-6); im[vue]=np.dstack([co,al2]); x[vue]=[L,l]
        x['couv_'+vue]=float((al2>.4).mean())
    x['im']=im; pl.append(x); print({k:(round(v,2) if isinstance(v,float) else v) for k,v in x.items() if k in('k','h','lon','larg','pente','ep','plat','cote','couv_plat','couv_cote')})
np.savez_compressed(S+f'branches_{n}_{i}.npz',**{f'{k}_{v}':(x['im'][v]*255).astype(np.uint8) for k,x in enumerate(pl) for v in ('plat','cote')}); json.dump([{k:v for k,v in x.items() if k!='im'} for x in pl],open(S+f'branches_{n}_{i}.json','w'))
from PIL import ImageDraw
W=1800; pg=Image.new('RGB',(W,1700),(120,130,150)); x0=y0=hm=0; dr=ImageDraw.Draw(pg)
for k,x in enumerate(pl):
    for v in ('plat','cote'):
        a=Image.fromarray((x['im'][v]*255).astype(np.uint8)); a=a.resize((a.width*2//3,a.height*2//3))
        if x0+a.width>W: x0=0; y0+=hm+4; hm=0
        pg.paste(a,(x0,y0),a.split()[3].point(lambda t:255 if t>100 else 0)); dr.text((x0+4,y0+4),f'{k}{v[0]}',fill=(255,255,0)); x0+=a.width+4; hm=max(hm,a.height)
pg.crop((0,0,W,min(1700,y0+hm))).save(S+f'branches_{n}_{i}.jpg',quality=88)
