# arbres.py : une seule image pour tous les arbres (écorces + branches), et leurs maillages légers
import os
import sys,json,numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt,gaussian_filter
from glb import ecrire
B=os.environ['NATURE_TRAVAIL']+'/'; S=B+'brouillons/'; O=B+'produits/'; rng=np.random.default_rng(11)
T=2048; TX=4096; atlas=np.zeros((T,TX,4),np.uint8); ECH=2.35  # échelle moyenne des arbres dans la carte
def ecorce(nom,teinte,sat,x,rep=2):
    a=Image.open(B+f'sources/{nom}/textures/{nom}_diff_1k.jpg').convert('RGB').resize((512//rep,512//rep),Image.LANCZOS); a=np.tile(np.asarray(a,np.float32)/255,(rep,rep,1)); g=a.mean(2,keepdims=True); a=np.clip((g+(a-g)*sat)*np.array(teinte),0,1); atlas[0:512,x:x+512,:3]=a*255; atlas[0:512,x:x+512,3]=255
ecorce('bark_brown_02',[.86,.86,.86],.4,0); ecorce('pine_bark',[.86,.82,.78],.28,512); ecorce('bark_willow_02',[.50,.47,.43],.5,1024)
EC=dict(sapin=0,pin=512,mort=1024)
# --- les branches ---
CH=[('fir_tree_01_0','sapin',[1,2,3,4,5,7,14],[2,3,4,7,14]),('pine_tree_01_0','pin',json.loads(sys.argv[1]),json.loads(sys.argv[2]))]
M={'sapin':[],'pin':[],'nu':[]}; blocs=[]
for f,e,ip,ic in CH:
    z=np.load(S+f'branches_{f}.npz'); inf=json.load(open(S+f'branches_{f}.json')); cot=[]
    for k in ic: c=dict(lc=inf[k]['cote'][1],lon=inf[k]['cote'][0]); cot.append(c); blocs.append((c,'cote',z[f'{k}_cote'],e))
    for i,k in enumerate(ip): d=dict(lon=inf[k]['plat'][0],lp=inf[k]['plat'][1]); d['c']=cot[ic.index(k)] if k in ic else min(cot,key=lambda c:abs(c['lon']-d['lon'])); M[e].append(d); blocs.append((d,'plat',z[f'{k}_plat'],e))
try:
    z=np.load(S+'branches_nues.npz'); inf=json.load(open(S+'branches_nues.json'))
    for k,x in enumerate(inf):
        d=dict(lon=x['plat'][0],lp=x['plat'][1],lc=x['cote'][1]); d['c']=d; M['nu'].append(d)
        for v in ('plat','cote'): blocs.append((d,v,z[f'{k}_{v}'],'nu'))
except FileNotFoundError: print('pas encore de branches nues')
def poser(den):
    # rangement par ligne d'horizon : chaque image va au plus haut possible
    G=8; n=TX//G; nh=T//G; ciel=np.zeros(n,int); ciel[:1536//G]=512//G; r=[]
    L=sorted(((int((d['lp'] if v=='plat' else d['lc'])*den*(.75 if e=='nu' else 1)),int(d['lon']*den*(.75 if e=='nu' else 1)),i,d,v,a,e) for i,(d,v,a,e) in enumerate(blocs)),key=lambda t:-t[0])
    for hh,w,i,d,v,a,e in L:
        gw,gh=(w+4+G-1)//G,(hh+4+G-1)//G; m=[(ciel[x:x+gw].max(),x) for x in range(n-gw+1)]; y,x=min(m)
        if y+gh>nh: return None
        ciel[x:x+gw]=y+gh; r.append((x*G+2,y*G+2,w,hh,d,v,a,e))
    return r
den=150.
while (r:=poser(den)) is None: den-=2
print('densité',den,'px/m',flush=True)
TE=dict(sapin=([.86,.90,.80],.72),pin=([1.02,1.18,1.05],.62),nu=([1.7,1.65,1.6],.35))
for x,y,w,h,d,v,a,e in r:
    a=a.astype(np.float32)/255; p=a.copy(); p[...,:3]*=p[...,3:]; q=np.dstack([np.asarray(Image.fromarray(p[...,c]).resize((w,h),Image.LANCZOS)) for c in range(4)]); al=np.clip(q[...,3],0,1); c=np.clip(q[...,:3]/np.maximum(al,.02)[...,None],0,1)
    ok=al>.35; i=distance_transform_edt(~ok,return_distances=False,return_indices=True) if ok.any() else None
    c=c[i[0],i[1]]; g=c.mean(2,keepdims=True); t,s=TE[e]; c=np.clip((g+(c-g)*s)*np.array(t),0,1); fl=np.dstack([gaussian_filter(c[...,k],2.2) for k in range(3)]); c=np.clip(c+(c-fl)*1.1,0,1)
    al=np.clip((al-.12)*1.6,0,1); al[:1]=0; al[-1:]=0; al[:,-1:]=0
    atlas[y:y+h,x:x+w,:3]=c*255; atlas[y:y+h,x:x+w,3]=al*255; d[v+'_uv']=(x/TX,y/T,(x+w)/TX,(y+h)/T)
# fond : couleur moyenne des feuilles là où rien n'est posé, contre les liserés
v=atlas[...,3]==0; m=(atlas[...,:3].sum(2)==0)&v; atlas[m,:3]=(44,50,34)
Image.fromarray(atlas).save(O+'arbres.png'); 
class Maille:
    def __init__(s): s.P=[];s.N=[];s.UV=[];s.C=[];s.F=[];s.n=0
    def aj(s,P,N,UV,C,F):
        s.P.append(P);s.N.append(N);s.UV.append(UV);s.C.append(C);s.F.append(np.asarray(F)+s.n);s.n+=len(P)
    def surf(s,ech): return dict(P=np.concatenate(s.P)/ech,N=np.concatenate(s.N),UV=np.concatenate(s.UV),C=np.concatenate(s.C),F=np.concatenate(s.F),nom='arbre')
def tronc(m,H,prof,essence,cotes=8,courbe=0.,graine=0,sec=2.2,casse=False,racines=5):
    # prof : [(hauteur, rayon)] ; anneaux tous les « sec » m, l'image de l'écorce se répète à chaque étage
    g=np.random.default_rng(graine); ph=g.random()*6.28; dec=lambda y: np.array([np.sin(y*.55+ph)*courbe*min(y,4)/4,0,np.cos(y*.43+ph*2)*courbe*min(y,4)/4])
    hs=sorted(set(([-.7,0.,.45,1.0,1.8] if cotes<9 else [-.7,0.,.25,.6,1.1,1.8])+list(np.arange(3.2,H,sec))+[H])); ry=np.interp(hs,*np.array(prof).T); x0=EC[essence]/TX; du=512/TX; lo=[]
    for a,b,ra,rb in zip(hs[:-1],hs[1:],ry[:-1],ry[1:]):
        t=np.linspace(0,1,cotes+1); an=t*2*np.pi; V=[];Nn=[];UV=[];C=[]
        for y,r,vv in ((a,ra,min((b-a)/2.6,1)),(b,rb,0)):
            fl=np.clip(1-max(y,0)/1.25,0,1)**1.7; lob=np.cos(an*racines+.5*np.sin(an*2+ph)); d_lob=-np.sin(an*racines+.5*np.sin(an*2+ph))*(racines+np.cos(an*2+ph)); rr=r*(1+fl*(.30*lob+.10*np.cos(an*2+ph*3))+.05*np.sin(an*3+ph+y)); dr=fl*.30*d_lob+.15*np.cos(an*3+ph+y); o=dec(y); fin=0
            if casse and y==hs[-1]: fin=np.where(np.arange(cotes+1)%cotes%3==0,.9,-.35)*np.random.default_rng(graine+1).random(cotes+1); fin[-1]=fin[0]
            V.append(np.c_[o[0]+np.cos(an)*rr,y+fin*np.ones(cotes+1),o[2]+np.sin(an)*rr]); nx=np.cos(an)+dr*np.sin(an); nz=np.sin(an)-dr*np.cos(an); Nn.append(np.c_[nx,np.full(cotes+1,.12)+.5*fl,nz]/np.sqrt(nx**2+nz**2+(.12+.5*fl)**2)[:,None]); e=2/TX; UV.append(np.c_[x0+e+t*(du-2*e),np.full(cotes+1,vv*(512/T)*.98+.002)]); ao=np.clip(.45+.55*(y+.7)/1.6,.4,1)*(1 if y<H*.45 else .8); C.append(np.c_[(ao*(1-fl*.45*(.5-.5*lob)))[:,None],np.zeros((cotes+1,1)),np.full((cotes+1,1),.5),np.ones((cotes+1,1))])
        k=cotes+1; F=[[i,i+k,i+1] for i in range(cotes)]+[[i+1,i+k,i+k+1] for i in range(cotes)]; m.aj(np.concatenate(V),np.concatenate(Nn),np.concatenate(UV),np.concatenate(C),F)
    return dec
def branche(m,o,az,lon,pente,mod,retombe,roulis,H,lat=1.,cote=True,ao0=.62,larg=1.):
    e=np.array([np.cos(az),0,np.sin(az)]); sd=np.array([-e[2],0,e[0]]); up=np.array([0,1.,0]); k=lon/mod['lon']; sd2=sd*np.cos(roulis)+up*np.sin(roulis)
    def pt(t): return o+e*lon*t*np.cos(np.arctan(pente))+up*(lon*t*np.sin(np.arctan(pente))-retombe*lon*t*t)
    u0,v0,u1,v1=mod['plat_uv']; w=mod['lp']*k*.5*larg; P=[];UV=[];C=[];N=[]
    for t in (0,.5,1.):
        c=pt(t)
        for s in (-1,1): P.append(c-sd2*w*s if False else c+sd2*w*s); UV.append((u0+(u1-u0)*t,v0 if s>0 else v1)); a=ao0+(1-ao0)*t; C.append((a,t*t,rng.random(),1)); n=e*(.35+.5*t)+up*.75+sd*s*.35; N.append(n/np.linalg.norm(n))
    m.aj(np.array(P),np.array(N),np.array(UV),np.array(C),[[0,2,1],[1,2,3],[2,4,3],[3,4,5]])
    if cote:
        u0,v0,u1,v1=mod['c']['cote_uv']; w=mod['c']['lc']*lon/mod['c']['lon']*.5*larg; P=[];UV=[];C=[];N=[]
        for t in (0,1.):
            c=pt(t)
            for s in (-1,1): P.append(c+up*w*s); UV.append((u0+(u1-u0)*t,v0 if s>0 else v1)); a=(ao0+(1-ao0)*t)*(.72 if s<0 else 1.); C.append((a,t*t,rng.random(),1)); n=e*(.5+.4*t)+up*(.55 if s>0 else .15); N.append(n/np.linalg.norm(n))
        m.aj(np.array(P),np.array(N),np.array(UV),np.array(C),[[0,2,1],[1,2,3]])
def conifere(nom,ess,H,r,h0,nb,lmax,forme,graine,ech=ECH,leger=False,courbe=.12,moignons=7):
    global rng; rng=np.random.default_rng(graine); m=Maille(); p=[(-.7,r*1.10),(0,r*1.03),(.25,r*(.86 if r>.7 else .95)),(.6,r*(.74 if r>.7 else .89)),(1.1,r*(.67 if r>.7 else .84)),(1.8,r*.61 if r>.7 else r*.8),(4,r*.46 if r>.7 else r*.66),(H,.03)]
    dec=tronc(m,H,p,ess,6 if leger else 15,courbe,graine,4.4 if leger else 2.2); L=M[ess]; az=rng.random()*6.28
    for i in range(nb):
        t=(i+.5)/nb; t=t**.88; y=h0+(H*.985-h0)*t; az+=2.39996+rng.normal(0,.35)
        if forme=='cone': l=lmax*(1-t)**.72*(.72+.28*min(t/.08,1))+.45; pe=-.30+.95*t**1.6; ret=.13*(1-t)
        else: l=lmax*(np.sin(np.pi*np.clip(.18+.80*t,0,1))**.75)*(.75+.5*rng.random())+.3; pe=-.12+.75*t**1.5; ret=.05
        l*=rng.uniform(.82,1.12); mod=min(rng.permutation(len(L)),key=lambda k:abs(L[k]['lon']-l*1.15)+rng.random()*1.2); branche(m,dec(y)+[0,y,0],az,l,pe+rng.normal(0,.1),L[mod],ret,rng.normal(0,.22),H,cote=True,larg=1.12)
    # la flèche
    for k in range(2 if leger else 3): branche(m,dec(H*.93)+[0,H*.93,0],az+k*2.1,H*.075+.5,2.6,L[int(rng.integers(3))],0,0,H,cote=False,larg=.8)
    if M['nu'] and not leger:
        for k in range(moignons): y=rng.uniform(1.9,h0+1.5); branche(m,dec(y)+[0,y,0],rng.random()*6.28,rng.uniform(.8,1.7),rng.uniform(-.35,.1),M['nu'][int(rng.integers(len(M['nu'])))],.05,0,H,cote=True,ao0=.8)
    s=m.surf(ech); ecrire(O+nom+'.glb',[s],nom); print(nom,'triangles',len(s['F']),'haut %.1f m'%H); return s
def mort(nom,H,r,nb,graine,leger=False,lmax=2.4,h0=2.0,courbe=.3,casse=True):
    global rng; rng=np.random.default_rng(graine); m=Maille(); p=[(-.7,r*1.10),(0,r*1.03),(.25,r*(.87 if r>.7 else .96)),(.6,r*(.76 if r>.7 else .91)),(1.1,r*(.70 if r>.7 else .87)),(1.8,r*.65 if r>.7 else r*.84),(4,r*.5 if r>.7 else r*.7),(H*.55,r*.46 if r>.7 else r*.6),(H,r*.38)]
    dec=tronc(m,H,p,'mort',6 if leger else 15,courbe,graine,4.4 if leger else 2.2,casse); az=0
    for i in range(nb if M['nu'] else 0):
        t=(i+.5)/nb; y=h0+(H*.97-h0)*t; az+=2.39996+rng.normal(0,.5); l=lmax*(1-.55*t)*rng.uniform(.5,1.15); L=M['nu']; branche(m,dec(y)+[0,y,0],az,l,rng.uniform(-.25,.5),L[int(rng.integers(len(L)))],.04,rng.normal(0,.4),H,cote=True,ao0=.85)
    s=m.surf(ECH); ecrire(O+nom+'.glb',[s],nom); print(nom,'triangles',len(s['F']),'haut %.1f m'%H); return s
R={}
for lg,suf in ((False,''),(True,'_leger')):
    q=lambda n: int(n*.5) if lg else n
    R['sapin_vieux'+suf]=conifere('sapin_vieux'+suf,'sapin',15.5,1.02,2.9,q(58),3.5,'cone',5,leger=lg)
    R['sapin_fin'+suf]=conifere('sapin_fin'+suf,'sapin',12.5,.46,2.6,q(48),2.7,'cone',8,leger=lg)
    R['pin_vieux'+suf]=conifere('pin_vieux'+suf,'pin',13.5,1.02,4.6,q(40),4.0,'rond',21,leger=lg,courbe=.35)
    R['pin_fin'+suf]=conifere('pin_fin'+suf,'pin',14.5,.46,5.6,q(38),3.2,'rond',33,leger=lg,courbe=.25)
    R['mort_vieux'+suf]=mort('mort_vieux'+suf,6.5,1.02,q(22),41,lg,3.0,1.9,.3)
    R['mort_fin'+suf]=mort('mort_fin'+suf,9.5,.5,q(26),44,lg,2.3,2.2,.18)
import pickle; pickle.dump(R,open(S+'maillages.pkl','wb'))

# buisson nu, buisson de jeunes sapins
def buisson(nom,ess,nb,l,graine):
    global rng; rng=np.random.default_rng(graine); m=Maille(); L=M[ess]
    for k in range(nb): branche(m,np.array([rng.normal(0,.06),-.03,rng.normal(0,.06)]),k*2.4+rng.normal(0,.3),l*rng.uniform(.7,1.2),rng.uniform(.5,2.2),L[int(rng.integers(len(L)))],.05,rng.normal(0,.3),1,cote=True,ao0=.6)
    s=m.surf(1.); ecrire(O+nom+'.glb',[s],nom); print(nom,'triangles',len(s['F']))
buisson('buisson_nu','nu',9,.75,3); buisson('buisson_sapin','sapin',9,.8,4)
# --- panneaux lointains : l'arbre proche redessiné de deux côtés
PW,PH=256,512; pan=np.zeros((PH*1,PW*8,4),np.float32); NOMS=['sapin_vieux','sapin_fin','pin_vieux','pin_fin']; tex=atlas.astype(np.float32)/255; info={}
for k,n in enumerate(NOMS):
    s=R[n]; P=s['P']*ECH; U=s['UV']; C=s['C'][:,0]; F=s['F']; larg=np.abs(P[:,[0,2]]).max()*2.02; ht=P[:,1].max()*1.01; info[n]=[float(larg/ECH),float(ht/ECH)]; ar=np.linalg.norm(np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]),axis=1); ix=rng.choice(len(F),1600000,p=ar/ar.sum()); w=rng.random((len(ix),2)); w[w.sum(1)>1]=1-w[w.sum(1)>1]; w=np.c_[1-w.sum(1),w]
    p=np.einsum('nv,nvd->nd',w,P[F[ix]]); u=np.einsum('nv,nvd->nd',w,U[F[ix]]); c=np.einsum('nv,nv->n',w,C[F[ix]]); q=tex[np.clip((u[:,1]*T).astype(int),0,T-1),np.clip((u[:,0]*TX).astype(int),0,TX-1)]; ok=(q[:,3]>.45)&(p[:,1]>0); p,c,q=p[ok],c[ok],q[ok]; ray=np.hypot(p[:,0],p[:,2])/(larg*.5)
    for v,(ax,pr,sg) in enumerate(((0,2,1),(2,0,-1))):
        SS=2; W,H=PW*SS,PH*SS; x=((p[:,ax]*sg/larg+.5)*W).astype(int); y=((1-p[:,1]/ht)*H).astype(int); ok=(x>=0)&(x<W)&(y>=0)&(y<H); z=p[ok,pr]; o=np.argsort(z,kind='stable'); im=np.zeros((H*W,4),np.float32); fl=(y[ok]*W+x[ok])[o]; im[fl,:3]=(q[ok,:3]*(c[ok]*(.55+.45*np.clip(ray[ok]*1.6,0,1)))[:,None])[o]; im[fl,3]=1; A=im.reshape(PH,SS,PW,SS,4); a=A[...,3].mean((1,3)); co=(A[...,:3]*A[...,3:]).sum((1,3))/np.maximum(A[...,3:].sum((1,3)),1e-6); i=distance_transform_edt(~(a>.2),return_distances=False,return_indices=True); a=np.clip(a*1.35,0,1); a[:,:2]=0; a[:,-2:]=0; x0=(k*2+v)*PW; pan[:,x0:x0+PW,:3]=co[i[0],i[1]]; pan[:,x0:x0+PW,3]=a
    m=Maille()
    for v in range(2):
        e=np.array([0,0,-1.]) if v else np.array([1.,0,0]); x0=(k*2+v)/8; P4=[];U4=[];N4=[]
        for yy in (-.15/ECH,ht/ECH):
            for s2 in (-1,1): P4.append(e*s2*larg/ECH*.5+[0,yy,0]); U4.append((x0+(.5+.5*s2)/8,1-max(yy,0)/(ht/ECH))); nn=e*s2*.55+np.array([0,.75,0])+np.cross(e,[0,1,0])*.2; N4.append(nn/np.linalg.norm(nn))
        m.aj(np.array(P4),np.array(N4),np.array(U4),np.ones((4,4)),[[0,2,1],[1,2,3]])
    ecrire(O+n+'_loin.glb',[m.surf(1.)],n)
Image.fromarray((pan*255).astype(np.uint8)).save(O+'panneaux.png'); print(info)
a=Image.open(O+'arbres.png'); b=Image.new('RGB',(1500,1390),(120,130,150)); c=a.resize((1500,750)); b.paste(c,(0,0),c.split()[3].point(lambda t:255 if t>100 else 0)); c=Image.open(O+'panneaux.png').resize((1500,375)); b.paste(c,(0,800),c.split()[3].point(lambda t:255 if t>100 else 0)); b.save(S+'atlas.jpg',quality=88)
