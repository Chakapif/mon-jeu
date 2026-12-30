# k1.py : le grand poulpe des abysses, d'après un vrai poulpe géant du Pacifique
from bec import *
def kraken1(E=2.6,bascule=-28,pal=None,large=1.25,long=1.,plie=.35,penche=.0,**kw):
    z=np.load(B+'sources/7fb48f6c/arbre.npz'); q,f,D,uv,t=z['q'],z['f'],z['D'],z['uv'],z['t']; bouche=np.array([1.17,-.80,.11])
    tete=q[:,0]>1.0; D2=np.where(tete,0,D); k=(D2[f]<3.15).all(1); f=f[k]; uv=uv[k]; t=t[k]; g=np.unique(f); n=np.full(len(q),-1); n[g]=np.arange(len(g)); v=q[g]
    R=np.array([[0,0,-1],[0,1,0],[1,0,0]],float); a=math.radians(bascule); RX=np.array([[1,0,0],[0,math.cos(a),-math.sin(a)],[0,math.sin(a),math.cos(a)]]); M=RX@R; T=lambda p:(np.asarray(p)-bouche)@M.T*E; W=lambda d:np.asarray(d)@M.T
    
    v0=v.copy()
    # le manteau : plus gros, affaissé vers l'arrière, un peu de travers
    x=v[:,0]; s=np.clip((x-1.95)/1.6,0,1); s=s*s*(3-2*s); cy,cz=v[x>3][:,1].mean(),v[x>3][:,2].mean(); g=1+(large-1)*s; 
    aa=np.arctan2(v[:,1]-cy,v[:,2]-cz); rr=np.hypot(v[:,1]-cy,v[:,2]-cz); xb=np.linspace(2.4,x.max(),40); rm=np.array([rr[np.abs(x-c)<.12].mean() if (np.abs(x-c)<.12).any() else 0 for c in xb]); ro=np.interp(x,xb,rm); nr=rr*(1-.62*s)+ro*.62*s; v[:,1]=cy+np.sin(aa)*nr; v[:,2]=cz+np.cos(aa)*nr  # la numérisation était à plat sur une table : on lui rend sa rondeur
    pli=np.sin(x*3.1+2*np.sin(aa*2+x))*np.sin(aa*5+1.7*np.sin(x*1.9)); nr=.045*s*np.clip(pli,-1,.4); v[:,1]+=np.sin(aa)*nr; v[:,2]+=np.cos(aa)*nr
    v[:,1]=cy*s+v[:,1]*(1-s)+(v[:,1]-cy)*g*s; v[:,2]=cz*s+v[:,2]*(1-s)+(v[:,2]-cz)*g*(1+.10*np.sin(x*1.3+1))*s; X0=1.9; h=np.clip(x-X0,0,None)*long; th=plie*h/5; te=penche*h/5; y,zz=v[:,1].copy(),v[:,2].copy(); m=h>0; r=np.where(np.abs(th)<1e-6,h,np.sin(th)/np.maximum(np.abs(th),1e-6)*h); b_=(1-np.cos(th))/np.maximum(np.abs(th),1e-6)*h
    v[:,0]=np.where(m,X0+r-(y+.2)*np.sin(th)*1.,x); v[:,1]=np.where(m,b_+(y+.2)*np.cos(th)-.2,y); v[:,2]=np.where(m,zz+te*h*.5,zz)
    im=[image(B+f'sources/7fb48f6c/im{i}.jpeg') for i in range(3)]; PAL=pal or [(0,(.006,.008,.012)),(.35,(.026,.024,.031)),(.62,(.070,.056,.060)),(.85,(.17,.145,.14)),(1,(.30,.27,.25))]
    ms=[peau(f'peau{i}',x,PAL,moy=.24,**kw) for i,x in enumerate(im)]; o=maille('corps',T(v),n[f],uv,ms,t); mb=ms; bp,bf=boucher(T(v),n[f]); maille('bouchons',np.vstack((T(v),bp)),bf,np.full((len(bf),3,2),.35),[ms[1]],lisse=False) if len(bf) else None
    # racines des bras : au bord de la membrane
    P=np.array([[-1.2,-.35,-1.85],[-1.2,.0,-1.45],[-1.3,.5,-.8],[-1.3,.75,-.2],[-1.4,.55,.7],[-1.3,.3,1.1],[-1.2,.05,1.5],[-1.0,-.9,1.7]]); b=(D>3.0)&(D<3.3)&(q[:,0]<1); Q=q[b]
    for _ in range(12):
        l=((Q[:,None]-P[None])**2).sum(2).argmin(1); P=np.array([Q[l==i].mean(0) if (l==i).any() else P[i] for i in range(8)])
    b=(D>2.5)&(D<2.75)&(q[:,0]<1.2); Q2=q[b]; A=np.array([Q2[np.argsort(((Q2-p)**2).sum(1))[:400]].mean(0) for p in P]); r=[np.sqrt(((Q[l==i]-P[i])**2).sum(1).mean()) for i in range(8)]; print('racines',P.round(2),'rayons',np.round(r,2))
    return dict(v0=v0,v=T(v),f=n[f],xs=x,o=o,T=T,W=W,P=P,A=A,mb=mb,bouche=bouche,PAL=PAL,E=E)
def yeux(K,places,r,iris=(.30,.20,.05),pupille=(.64,.20)):
    noir=uni('pupille',(.002,.002,.003),.05); ir=uni('iris',iris,.18,bosse=.4,ech=30); ir.node_tree.nodes['Principled BSDF'].inputs['Coat Weight'].default_value=1
    for p,d in places:
        p=np.array(p,float); d=u(d); bpy.ops.mesh.primitive_uv_sphere_add(radius=r,segments=32,ring_count=20,location=p); o=bpy.context.object; o.data.materials.append(ir); bpy.ops.object.shade_smooth()
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1,segments=32,ring_count=16,location=p+d*r*.62); e=bpy.context.object; e.scale=(r*pupille[0],r*pupille[1],r*.42); e.rotation_euler=Vector(d).to_track_quat('Z','Y').to_euler(); e.data.materials.append(noir); bpy.ops.object.shade_smooth()
SOMBRE=dict(E=2.6,large=1.3,plie=.45,plis=.12,teinte=(.34,.25,.22),sature=.6,algues=.35,cicatrices=.75,pustules=.6,mouille=.55,vraie=.55,pal=[(0,(.006,.004,.004)),(.32,(.030,.019,.017)),(.6,(.085,.055,.047)),(.85,(.20,.145,.125)),(1,(.36,.29,.26))])
VIEUX=dict(E=2.7,bascule=-24,large=1.95,long=.85,plie=1.25,penche=.35,teinte=(.36,.33,.26),sature=.75,algues=.85,cicatrices=.8,pustules=.7,vraie=.6,pal=[(0,(.006,.007,.005)),(.35,(.034,.032,.020)),(.62,(.095,.080,.048)),(.85,(.20,.165,.11)),(1,(.34,.29,.21))])
PALE=dict(E=2.5,bascule=-34,large=1.1,long=1.15,plie=.9,penche=-.5,teinte=(.62,.68,.64),sature=.16,algues=.45,cicatrices=.6,pustules=.1,vraie=.62,mouille=.4,pal=[(0,(.016,.021,.021)),(.3,(.075,.090,.086)),(.6,(.20,.225,.205)),(.85,(.36,.38,.34)),(1,(.52,.52,.46))])
if __name__=='__main__':
    l,h,ech=map(int,sys.argv[1:4]); q=sys.argv[4]; quoi=sys.argv[5:]; scene(l,h,ech); K=kraken1(**dict(zip('123',(SOMBRE,VIEUX,PALE)))[q]); T,W,E=K['T'],K['W'],K['E']; rng=np.random.default_rng(3+int(q))
    # courbures : (vers les ventouses, bout), (de côté, bout), longueur
    C=[((-1.6,4.5),(.8,-1.5),23),((-1.0,-3.5),(.3,2.5),21),((-.6,5.),(.2,-1.),19),((-1.0,3.8),(-.3,1.6),21),((-.8,-3.2),(.4,-2.),20),((-1.3,4.6),(-.5,1.),18),((-1.1,-4.2),(-.5,-1.8),22),((-1.7,5.2),(-.8,1.5),23)]
    if q=='2': C=[((-1.5,5.8),(.9,-1.2),20),((-.8,3.6),(.3,2.),8),((-.5,-4.2),(.6,1.2),19),((-1.2,5.),(-.2,-1.6),19),((-.7,4.2),(.5,1.),21),((-1.5,-3.8),(-.5,1.4),18),((-.9,4.),(-.6,-1.2),9),((-1.9,5.6),(-.9,1.8),21)]
    RAY={'1':[.26,.25,.27,.28,.27,.26,.27,.27],'2':[.36,.33,.34,.36,.35,.34,.33,.37],'3':[.21,.20,.21,.22,.21,.20,.21,.22]}[q]
    def un(nom,i,L,r,o0,o1,c0,c1,dt=0,dp=0):
        p,a=K['P'][i]+dp,K['A'][i]; t=u(u(p-a)+dt); o=np.array([0,-1.,0])+.5*u(K['bouche']-p)
        bras(nom,K['mb'],T(p-t*1.05),W(t),W(o),L,r*E,lambda s:o0*(1-s)+o1*s**2*1.6,lambda s:c0*(1-s)+c1*s**1.5*1.4,ouvre=.40,q={'1':.5,'2':.36,'3':.62}[q])
    for i in range(8):
        (o0,o1),(c0,c1),L=C[i]
        if q=='3': L*=1.25; o1*=1.15; c1*=1.4
        un(f'bras{i}',i,L,RAY[i],o0,o1,c0,c1)
    if q=='3':
        for j in range(8): un(f'fil{j}',j,rng.uniform(17,30),rng.uniform(.09,.13),rng.uniform(-2.6,-.4),rng.choice([-1,1])*rng.uniform(3,6),rng.normal()*.8,rng.normal()*3,dt=rng.normal(size=3)*.35,dp=rng.normal(size=3)*.10)
    be=uni('bec',(.012,.010,.010),.34,bosse=.5,ech=5); bec(be,2.0,T(K['bouche']+[0,-.0,0]),W([-.25,-1,0]),W([1,0,0]))
    v0=K['v0']; e=[]
    for sg in (-1,1):
        m=(v0[:,0]>1.55)&(v0[:,0]<2.75)&(v0[:,1]>-.45); w=np.where(m,v0[:,2]*sg,-9); k=np.argsort(-w)[:60]; c=v0[k].mean(0); print('oeil',c.round(2)); e.append((T(c-np.array([0,0,sg*.175])),W([.02,-.30,sg])))
    G=.19 if q=='2' else .14; yeux(K,e,G*E,(.40,.42,.36) if q=='3' else (.21,.125,.03) if q=='2' else (.26,.17,.05)); 
    for p,d in e:
        bpy.ops.mesh.primitive_torus_add(major_radius=G*E,minor_radius=.54*G*E,major_segments=48,minor_segments=16,location=np.array(p)+u(d)*.045*E); t_=bpy.context.object; t_.rotation_euler=Vector(d).to_track_quat('Z','Y').to_euler(); t_.scale=(1.08,.80,1.3); t_.data.materials.append(K['mb'][1]); bpy.ops.object.shade_smooth()
    if q=='2':
        from balanes import balanes
        xs=K['xs']; balanes(K['v'],K['f'],lambda v:(xs>2.7),70,1.05,rng)
    lumieres(2.4)
    print('triangles',sum(len(o.data.polygons) for o in bpy.data.objects if o.type=='MESH'),flush=True)
    vues={'face':((5,-52,0),(-.5,0,-1),50),'cote':((38,-38,6),(0,0,-1),50),'trois':((20,-35,0),(-1.2,0,-2.6),50),'tete':((15,-13,6),(0,1.6,4.2),50),'dessous':((6,-15,-4),(0,0,-1),50),'gueule':((1,-16,-3),(0,0,-1.5),50)}
    oe=max(e,key=lambda x:x[1][0]); vi=oe[0]*.6+T(K['bouche'])*.4+np.array([0,0,.6]); ca=vi+26*u(np.array([.70,-.70,.08])); vues['regard']=(tuple(ca),tuple(vi),44); temoin(ca,vi,-7.6,-3.6) if 'hero' in quoi else None
    for n in quoi:
        if n in vues: camera(*vues[n]); photo(B+f'rendus/k{q}_{n}.png')
