# exporter.py role... : un .glb prêt pour le jeu par ennemi (sorties/<nom>.glb)
# une seule grande texture 2048, os et repos de KayKit, clips KayKit recalculés sur ses proportions, yeux à part (« Eyes »).
import os,sys; ICI=os.path.dirname(os.path.abspath(sys.argv[0])); JEU=os.path.abspath(ICI+'/../..')+'/'; ATELIER=os.path.join(os.environ.get('ATELIER') or os.path.expanduser('~/.cache/mon-jeu-tests/squelettes-realistes'),'')
import sys; ARG=sys.argv[1:]; sys.argv=['x']
exec(open(ICI+'/roles.py').read())
from PIL import Image as PI
KKS=JEU+'assets/kaykit/skeletons/Characters/gltf/Skeleton_Warrior.glb'; KKR=JEU+'assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_CombatRanged.glb'
COMMUN=['Idle','Idle_B','Idle_Combat','Walking_A','Walking_Backwards','Running_A','Running_B','Running_C','Hit_A','Hit_B','Death_A','Death_B','Death_C_Skeletons','Cheer','Taunt_Longer','1H_Melee_Attack_Jump_Chop','Dodge_Backward','Running_Strafe_Left','Running_Strafe_Right']   # tous ceux que le jeu tire au sort (animations.json, ennemi.gd)
MELEE=['1H_Melee_Attack_Chop','1H_Melee_Attack_Slice_Diagonal']; DEUX=['2H_Melee_Idle','2H_Melee_Attack_Chop','2H_Melee_Attack_Slice']; ECU=['Blocking','Block_Attack','Block_Hit']
CLIPS={'momie':['Walking_D_Skeletons']+MELEE,'guerrier':MELEE,'hache':MELEE+DEUX[1:2],'bouclier':MELEE+ECU,'briseur':MELEE+ECU,'archer':['Ranged_Bow_Idle','Ranged_Bow_Aiming_Idle','Ranged_Bow_Draw','Ranged_Bow_Release'],'mage':['Walking_D_Skeletons','Spellcast_Raise','Spellcast_Shoot','Spellcast_Summon','Spellcast_Long','Spellcasting'],'brute':DEUX+['2H_Melee_Attack_Spin']+MELEE[:1],'seigneur':DEUX+['2H_Melee_Attack_Spin']+MELEE}
NOMS={'momie':'corps-desseche','guerrier':'squelette-epee','hache':'squelette-hache','bouclier':'squelette-bouclier','briseur':'squelette-briseur','archer':'squelette-archer','mage':'mage-draugr','brute':'brute-draugr','seigneur':'chef-draugr'}
KOS=['root','hips','spine','chest','upperarm.l','lowerarm.l','wrist.l','hand.l','handslot.l','upperarm.r','lowerarm.r','wrist.r','hand.r','handslot.r','head','upperleg.l','lowerleg.l','foot.l','toes.l','upperleg.r','lowerleg.r','foot.r','toes.r']
def releve(fichier,clips):
    """rotation de chaque os depuis la pose T, image par image (30 par seconde)"""
    vider(); bpy.context.scene.render.fps=30; bpy.ops.import_scene.gltf(filepath=fichier); a=next(o for o in bpy.data.objects if o.type=='ARMATURE'); bpy.context.view_layer.update(); W=np.array(a.matrix_world); W3=W[:3,:3]/np.linalg.norm(W[:3,0])
    n3=lambda m:np.array(m.to_3x3().normalized()); rep={b:W3@n3(a.data.bones[b].matrix_local) for b in KOS}; par={b:(a.data.bones[b].parent.name if a.data.bones[b].parent else None) for b in KOS}; hz=(W@np.array([*a.data.bones['hips'].head_local,1]))[:3]; R={}
    for c in clips:
        A=[x for x in bpy.data.actions if x.name==c] or [x for x in bpy.data.actions if x.name.startswith(c+'_') and x.name[len(c)+1:] in ('Rig',a.name)] 
        if not A: print('CLIP ABSENT',c,[x.name for x in bpy.data.actions if c[:8] in x.name][:8],flush=True); continue
        a.animation_data_create(); [a.animation_data.nla_tracks.remove(t) for t in list(a.animation_data.nla_tracks)]; a.animation_data.action=A[0]
        if A[0].slots: a.animation_data.action_slot=A[0].slots[0]
        f0,f1=A[0].frame_range; I=[]
        for f in range(int(round(f0)),int(round(f1))+1):
            bpy.context.scene.frame_set(f); bpy.context.view_layer.update(); I.append(({b:W3@n3(a.pose.bones[b].matrix)@rep[b].T for b in KOS},(W@np.array([*a.pose.bones['hips'].head,1]))[:3]-hz))
        R[c]=I
    return rep,par,hz[2],R
def piece(o,W,T):
    """à quelle pièce appartient chaque triangle (pour le chef, qui tombe en morceaux à sa mort)"""
    n=(o.get('orig') or '')+' '+o.name
    if ROLE!='seigneur':   # comme les squelettes KayKit (« Head » et « Helmet » volent plus haut, effets_os.gd) : tête, corps, bras, jambes, arme (ils volent en morceaux à la mort)
        if o.get('piece'): return [o['piece']]*len(T)
        G={'head':'Head','chest':'Corps','spine':'Corps','hips':'Corps','upperarm':'Bras','lowerarm':'Bras','hand':'Bras'}; C={'l':'Gauche','r':'Droit'}; m=W[T].sum(1).argmax(1); return [G.get(OS[k].split('.')[0],'Jambe')+(C[OS[k][-1]] if '.' in OS[k] else '') for k in m]
    for a,b in (('helm','Helmet'),('scabbard','Fourreau'),('sword','Epee'),('cloth','Tissu'),('fourrure','Fourrure'),('cape','Cloak')):
        if a in n: return [b]*len(T)
    G={'chest':'Plastron','spine':'Plastron','head':'Plastron','hips':'Ceinture','upperarm':'Brassard','lowerarm':'Gantelet','hand':'Gantelet','upperleg':'Cuissarde','lowerleg':'Jambiere','foot':'Jambiere','toes':'Jambiere'}
    return [G[OS[k].split('.')[0]]+(OS[k][-2:].replace('.','_').upper() if '.' in OS[k] else '') for k in W[T].sum(1).argmax(1)]
def facteur(bs,e):
    """le nombre par lequel le modèle multiplie son image (0 : pas du métal du tout), que Blender met dans un nœud à part"""
    n=bs.inputs[e].links[0].from_node if bs.inputs[e].links else None
    return next((i.default_value for i in n.inputs if not i.links and i.enabled),1.) if n and n.type=='MATH' and n.operation=='MULTIPLY' else 1.
def atlas(p,cote=2048):
    """réunit toutes les images en une seule, et renvoie points, faces, coordonnées, poids"""
    G={}
    for o,V,W in p.M:
        if o.data.materials[0].name.startswith(('yeux','halo')): continue
        b=next(iter(image_de(o,'Base Color')),None); bs=next(n for n in o.data.materials[0].node_tree.nodes if n.type=='BSDF_PRINCIPLED')
        if b is None and not bs.inputs['Alpha'].links and bs.inputs['Alpha'].default_value<.05: print('INVISIBLE, retiré',o.name,flush=True); continue
        G.setdefault(b.name if b else o.name,[b,[]])[1].append((o,V,W))
    L=sorted(G.values(),key=lambda g:-triangles([x[0] for x in g[1]])); X=[np.zeros((cote,cote,4),'f4'),np.zeros((cote,cote,3),'f4'),np.zeros((cote,cote,3),'f4')]; X[1][...]=[1,.9,0]; X[2][...]=[.5,.5,1]; q=cote//2; place=[(0,0),(1,0)]+[(i/2,1+j/2) for j in (0,1) for i in (0,1,2,3)]; VV,FF,UU,WW,MM,PP=[],[],[],[],[],[]; n=0
    def lu(im,t):
        w,h=im.size; a=np.empty(w*h*4,'f4'); im.pixels.foreach_get(a); a=np.clip(a.reshape(h,w,4),0,1)
        return a if (h,w)==(t,t) else np.stack([np.asarray(PI.fromarray((a[...,i]*255).astype('u1')).resize((t,t),PI.LANCZOS),'f4')/255 for i in range(4)],2)
    for i,(b,S) in enumerate(L):
        t=q if i<2 else q//2; x,y=int(place[i][0]*q),int(place[i][1]*q); o=S[0][0]; bs=next(n for n in o.data.materials[0].node_tree.nodes if n.type=='BSDF_PRINCIPLED')
        a=lu(b,t) if b else np.broadcast_to(np.array([*(12.92*c if c<.0031308 else 1.055*c**(1/2.4)-.055 for c in bs.inputs['Base Color'].default_value[:3]),1.]),(t,t,4)); X[0][y:y+t,x:x+t]=a; m=X[1][y:y+t,x:x+t]
        for e,k in (('Roughness',1),('Metallic',2)):
            im=next(iter(image_de(o,e)),None); fa=facteur(bs,e); m[...,k]=lu(im,t)[...,k]*fa if im else bs.inputs[e].default_value; print('  ',e,'facteur',round(fa,2),'moyenne',round(float(m[...,k].mean()),2),flush=True)
        im=next(iter(image_de(o,'Normal')),None)
        if im: X[2][y:y+t,x:x+t]=lu(im,t)[...,:3]
        trou=bool(bs.inputs['Alpha'].links) and (a[...,3]<.5).mean()>.01; print('ATLAS',i,o.name,t,'triangles',triangles([x[0] for x in S]),'troué',trou,flush=True); mg=1.5/t
        for o,V,W in S:
            me=o.data; me.calc_loop_triangles(); uv=np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get('uv',uv); uv=uv.reshape(-1,2); T=np.array([x.vertices[:] for x in me.loop_triangles]); Lp=np.array([x.loops[:] for x in me.loop_triangles]); u=uv[Lp]; u=u-np.floor(u.mean(1,keepdims=True)); u=np.clip(u,mg,1-mg); u=(u*t+[x,y])/cote
            VV.append(V); WW.append(W); FF.append(T+n); UU.append(u); MM.append(np.full(len(T),int(trou))); PP+=piece(o,W,T); n+=len(V)
    V,F,U,W,M,P=np.concatenate(VV),np.concatenate(FF),np.concatenate(UU),np.concatenate(WW),np.concatenate(MM),np.array(PP)
    if ROLE=='brute': assert len(L)<=6,len(L); peau_des_bras(V,F,U,W,X,len(VV[0]))
    return V,F,U,W,M,X,P
def peau_des_bras(V,F,U,W,X,nb,larg=1024,haut=512):
    """Les bras gonflés de la brute étirent l'image du corps. Chacun reçoit sa part d'image, déroulée autour de l'os : l'ancienne couleur, plus des tendons, des veines, des plis et des pores calculés dans l'espace, donc jamais étirés."""
    from scipy.ndimage import map_coordinates as mc, distance_transform_edt as edt, spline_filter
    g=spline_filter(np.random.default_rng(31).random((48,48,48)),order=3,mode='grid-wrap').astype('f4'); cote=X[0].shape[0]
    n3=lambda P,k: mc(g,(P*np.asarray(k,float)).T%48,order=3,mode='grid-wrap',prefilter=False)
    fbm=lambda P,k: (n3(P,k)+.5*n3(P+3.1,2*np.asarray(k,float))+.25*n3(P+7.7,4*np.asarray(k,float)))/1.75
    lis=lambda im,uv: np.stack([mc(im[...,i],((uv[:,1]*cote-.5),(uv[:,0]*cote-.5)),order=1,mode='nearest') for i in range(im.shape[2])],1)
    for c,x0 in (('r',0),('l',larg)):
        ids=[IX['upperarm.'+c],IX['lowerarm.'+c]]; k=np.nonzero((F<nb).all(1)&(W[F][:,:,ids].sum(2)>.5).all(1))[0]; T=F[k]; q=np.unique(T); ax=np.abs(V[:,0]); a0,a1=ax[q].min(),ax[q].max(); B=np.linspace(a0,a1,15); C=[]
        for i in range(14): m=q[(ax[q]>=B[i]-1e-6)&(ax[q]<=B[i+1]+1e-6)]; C.append((V[m,1:].min(0)+V[m,1:].max(0))/2 if len(m)>2 else (C[-1] if C else V[q,1:].mean(0)))
        C=np.array(C); mi=(B[1:]+B[:-1])/2; cy,cz=np.interp(ax,mi,C[:,0]),np.interp(ax,mi,C[:,1]); an=(np.arctan2(V[:,1]-cy,V[:,2]-cz)/(2*np.pi)+.5)[T]; large=np.ptp(an,axis=1)>.5; an[large]=np.where(an[large]<.5,an[large]+1,an[large]); s=(ax[T]-a0)/(a1-a0)
        N=np.stack([4+s*(larg-8),3+an*(haut-6)/1.45],2); PO=np.zeros((haut,larg,3),'f4'); UV=np.zeros((haut,larg,2),'f4'); vu=np.zeros((haut,larg),bool); print('BRAS',c,len(k),'triangles, tour au plus',round(float(an.max()),2),flush=True); assert an.max()<1.45
        for t in range(len(k)):
            A,b,d=N[t]; lo=np.maximum(np.floor(N[t].min(0)-1),0).astype(int); hi=np.minimum(np.ceil(N[t].max(0)+1),[larg-1,haut-1]).astype(int); xs,ys=np.meshgrid(np.arange(lo[0],hi[0]+1)+.5,np.arange(lo[1],hi[1]+1)+.5); e1,e2=b-A,d-A; D=e1[0]*e2[1]-e1[1]*e2[0]
            if abs(D)<1e-9: continue
            v=((xs-A[0])*e2[1]-(ys-A[1])*e2[0])/D; w=((ys-A[1])*e1[0]-(xs-A[0])*e1[1])/D; m=(v>-.02)&(w>-.02)&(v+w<1.02); K=np.stack([1-v-w,v,w],2)[m]; yy,xx=np.nonzero(m); yy+=lo[1]; xx+=lo[0]; PO[yy,xx]=K@V[T[t]]; UV[yy,xx]=K@U[k[t]]; vu[yy,xx]=True
        ii=edt(~vu,return_distances=False,return_indices=True); PO=PO[ii[0],ii[1]].reshape(-1,3).astype(float); UV=UV[ii[0],ii[1]].reshape(-1,2); sx=((np.arange(larg)+.5-4)/(larg-8))[None].repeat(haut,0).ravel(); fondu=np.clip(np.minimum(sx,1-sx)/.07,0,1); fondu=fondu*fondu*(3-2*fondu); tour=((np.arange(haut)+.5-3)*1.45/(haut-6))[:,None].repeat(larg,1).ravel()
        coul=lis(X[0],UV); mat=lis(X[1],UV); avant=np.clip((sx-.45)*4,.35,1)
        onde=.5+.5*np.sin(2*np.pi*(tour*11+1.5*fbm(PO,(14,60,60)))); tendon=onde**1.6*avant*(.4+.9*fbm(PO+1,(9,30,30))); r=1-np.abs(2*fbm(PO+5,(26,60,60))-1); veine=np.clip((r-.93)/.06,0,1)*np.clip((fbm(PO+9,20)-.42)*6,0,1); p_=np.abs(np.sin(np.pi*(np.abs(PO[:,0])*115+6.5*fbm(PO+2,(16,34,34))))); pli=.75*np.clip(1-p_/.30,0,1)*np.clip((fbm(PO+4,(20,34,34))-.50)*7,0,1); pore=fbm(PO+6,420); tache=fbm(PO+8,34)
        h=(.55*tendon+.45*veine-.55*pli+.30*(pore-.5)+.5*(fbm(PO+3,120)-.5)).reshape(haut,larg)*fondu.reshape(haut,larg); gy,gx=np.gradient(h); gx,gy=gx*3.2,gy*3.2; l=np.sqrt(gx*gx+gy*gy+1); nor=np.stack([-gx/l,-gy/l,1/l],2)*.5+.5
        f=(1-.42*pli)*(.80+.40*pore)*(.68+.64*tache)*(.86+.24*tendon); f=1+(f-1)*fondu; coul[:,:3]=np.clip(coul[:,:3]*f[:,None],0,1); v=(veine*.38*fondu)[:,None]; coul[:,:3]=coul[:,:3]*(1-v)+np.array([.21,.25,.27])*v
        y0=cote-haut; X[0][y0:,x0:x0+larg]=coul.reshape(haut,larg,4); X[1][y0:,x0:x0+larg]=mat.reshape(haut,larg,3); X[2][y0:,x0:x0+larg]=nor; U[k]=(N+[x0,y0])/cote
def image(nom,a,couleur):
    h,w=a.shape[:2]; im=bpy.data.images.new(nom,w,h,alpha=a.shape[2]==4); im.colorspace_settings.name='sRGB' if couleur else 'Non-Color'; b=np.ones((h,w,4),'f4'); b[...,:a.shape[2]]=a; im.pixels.foreach_set(b.ravel()); im.update(); im.pack(); return im
def materiau(nom,I,trou):
    m=bpy.data.materials.new(nom); m.use_nodes=True; N=m.node_tree.nodes; K=m.node_tree.links; b=next(n for n in N if n.type=='BSDF_PRINCIPLED'); T=[]
    for im in I: t=N.new('ShaderNodeTexImage'); t.image=im; T.append(t)
    K.new(T[0].outputs['Color'],b.inputs['Base Color']); s=N.new('ShaderNodeSeparateColor'); K.new(T[1].outputs['Color'],s.inputs[0]); K.new(s.outputs[1],b.inputs['Roughness']); K.new(s.outputs[2],b.inputs['Metallic']); q=N.new('ShaderNodeNormalMap'); K.new(T[2].outputs['Color'],q.inputs['Color']); K.new(q.outputs[0],b.inputs['Normal'])
    if trou: c=N.new('ShaderNodeMath'); c.operation='GREATER_THAN'; c.inputs[1].default_value=.5; K.new(T[0].outputs['Alpha'],c.inputs[0]); K.new(c.outputs[0],b.inputs['Alpha'])
    m.use_backface_culling=not trou; return m
def normales(V,F):
    N=np.zeros_like(V); n=np.cross(V[F[:,1]]-V[F[:,0]],V[F[:,2]]-V[F[:,0]]); [np.add.at(N,F[:,i],n) for i in range(3)]; return N/np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-12)
def objet(nom,V,F,U,W,mats,M,arm,nor=None):
    me=bpy.data.meshes.new(nom); me.vertices.add(len(V)); me.vertices.foreach_set('co',V.ravel()); me.loops.add(len(F)*3); me.loops.foreach_set('vertex_index',F.ravel()); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start',np.arange(len(F))*3); me.uv_layers.new(name='UVMap').data.foreach_set('uv',U.ravel()); [me.materials.append(m) for m in mats]; me.polygons.foreach_set('material_index',M); me.update(calc_edges=True); me.validate(); me.shade_smooth()
    if nor is not None: me.normals_split_custom_set_from_vertices(nor.tolist())   # pas de couture entre deux pièces
    o=bpy.data.objects.new(nom,me); bpy.context.scene.collection.objects.link(o)
    for b,i in IX.items():
        g=o.vertex_groups.new(name=b); w=W[:,i]
        for v in np.nonzero(w>.004)[0]: g.add([int(v)],float(w[v]),'REPLACE')
    o.parent=arm; o.modifiers.new('os','ARMATURE').object=arm; return o
# ---------------------------------------------------------------- gestes retouchés
def unit(v): v=np.asarray(v,float); return v/np.linalg.norm(v)
def repere(a,b): a=unit(a); b=np.asarray(b,float); b=unit(b-(b@a)*a); return np.stack([a,b,np.cross(a,b)],1)
AD=repere([-1,0,0],[0,-1,0]); AG=repere([1,0,0],[0,-1,0]); HAUT=np.array([0,0,1.])   # bras tendus de la pose T : direction du bras, puis axe du poing
def poser_bras(Rm,c,u=None,f=None,main=None):
    A=AD if c=='r' else AG
    if u is not None: Rm['upperarm.'+c]=repere(u[0],u[1])@A.T
    if f is not None: Rm['lowerarm.'+c]=repere(f[0],f[1])@A.T
    if main is not None:
        for b in ('wrist.','hand.','handslot.'): Rm[b+c]=main
def avec_baton(c,I,hz):
    """Le mage tient son bâton presque debout, dans tous les gestes : au repos et en marche l'avant-bras est devant lui, dans un sort il garde le bras de KayKit."""
    fixe=c.startswith(('Idle','Walking','Running','Hit','Taunt')); S=[(Rm['upperarm.r']@[-1,0,0])[1] for Rm,_ in I]; m=float(np.mean(S)); J_=[]
    for (Rm,h),s in zip(I,S):
        Rm=dict(Rm); C=Rm['chest']; s=s-m; av=C@[0,-1,0]; t=math.atan2(av[0],-av[1]); Y=np.array([[math.cos(t),-math.sin(t),0],[math.sin(t),math.cos(t),0],[0,0,1]])
        if fixe:
            cours=c.startswith('Running'); u,f,a=((-.34,.04+.2*s,-.94),(-.20,-.88,.42),(-.06,-.42,.90)) if cours else ((-.34,-.10+.40*s,-.93),(-.22,-.96,.08+.1*s),(-.05,-.08-.10*s,1))
            u,f,a=C@np.array(u),C@np.array(f),unit(Y@np.array(a)); poser_bras(Rm,'r',u=(u,C@[0,-1,0]))
        else:
            f=Rm['lowerarm.r']@[-1,0,0]; a0=Rm['hand.r']@[0,-1,0]; w=float(np.clip(-h[2]/(hz*.55),0,1)) if c.startswith('Death') else 0.; w=w*w*(3-2*w); pl=np.array([a0[0],a0[1],0])+1e-3*av; a=unit((1-w)*HAUT+w*unit(pl)*1.0+1e-6)
        g=math.degrees(math.acos(np.clip(a@f,-1,1)))
        if g<50 or g>130: n=a-(a@f)*f; n=unit(n) if np.linalg.norm(n)>.05 else unit(np.cross(f,[1,0,0])); q=math.radians(50 if g<50 else 130); a=math.cos(q)*f+math.sin(q)*n
        poser_bras(Rm,'r',f=(f,a),main=repere(f-(f@a)*a,a)@AD.T); J_.append((Rm,h))
    return J_
def avec_arc(c,I):
    """L'archer, hors du tir : le bras gauche le long du corps, l'avant-bras plié devant lui, l'arc debout. KayKit le tient à plat, comme une arbalète."""
    if not c.startswith(('Idle','Walking','Running','Hit','Taunt','Dodge')): return I
    S=[(Rm['upperarm.l']@[1,0,0])[1] for Rm,_ in I]; m=float(np.mean(S)); J_=[]; T0=repere([1,0,0],[0,0,1]).T
    for (Rm,h),s in zip(I,S):
        Rm=dict(Rm); C=Rm['chest']; s=.30*(s-m); av=C@[0,-1,0]; t=math.atan2(av[0],-av[1]); Y=rot((0,0,1),math.degrees(t)); u=unit(C@np.array([.24,.05+s,-.96])); f=unit(C@np.array([.05,-.78+.3*s,-.60])); d=unit(Y@np.array([-.10,-.95,-.24])); H=repere(d,HAUT)@T0
        Ru=aligner(Rm['upperarm.l']@[1,0,0],u)@Rm['upperarm.l']; Rn=aligner(u,f)@Ru; Rh=aligner(d,f)@H; D=Rh@Rn.T; q=math.degrees(math.atan2(f@np.array([D[2,1]-D[1,2],D[0,2]-D[2,0],D[1,0]-D[0,1]])/2,(np.trace(D)-1)/2)); Rm['upperarm.l']=Ru; Rm['lowerarm.l']=rot(f,q/2)@Rn   # la torsion se partage entre le coude et le poignet
        for b in ('wrist.l','hand.l','handslot.l'): Rm[b]=H
        J_.append((Rm,h))
    return J_
def deux_mains(c,I,J,places,ecart,essai=False):
    """La main gauche rejoint vraiment le manche : ses proportions ne sont pas celles de KayKit."""
    a,b=np.linalg.norm(J['lowerarm.l']-J['upperarm.l']),np.linalg.norm(J['hand.l']-J['lowerarm.l']); g=J['handslot.l']-J['hand.l']; gr=J['handslot.r']-J['hand.r']; J_,D,K=[],[],[]
    for Rm,h in I:
        Rm=dict(Rm); N=places(Rm,h); ax=Rm['hand.r']@[0,-1,0]; Q=N['hand.r']+Rm['hand.r']@gr; QL=N['hand.l']+Rm['hand.l']@g; D.append((QL-Q)@ax); T=Q+ax*ecart; S=N['upperarm.l']; H=T.copy(); p0=N['lowerarm.l']-S
        for _ in range(6):
            d=H-S; L=min(np.linalg.norm(d),(a+b)*.998); d=unit(d); x=(a*a-b*b+L*L)/(2*L); y=math.sqrt(max(a*a-x*x,0)); po=p0-(p0@d)*d; E=S+d*x+unit(po if np.linalg.norm(po)>1e-4 else [0,1,0])*y; f=unit(S+d*L-E); h1=f-(f@ax)*ax; Rg=repere(h1 if np.linalg.norm(h1)>.2 else -(S-T)+1e-3,ax)@AG.T; H=T-Rg@g
        K.append(np.linalg.norm(S+d*L+Rg@g-T)); poser_bras(Rm,'l',u=(E-S,Rm['upperarm.l']@[0,-1,0]),f=(f,ax),main=Rg); J_.append((Rm,h))
    if essai: return K
    print('DEUX MAINS',c,'KayKit à',round(float(np.median(D)),3),'m du poing droit ; voulu',round(ecart,3),'; reste au pire',round(max(K),3),'m',flush=True); return J_
def tir(c,I,J,places):
    """La corde et la flèche, image par image : (place de la corde, place de la flèche, son orientation, sa taille)."""
    X=[]; n=len(I); g=J['handslot.l']-J['hand.l']; gr=J['handslot.r']-J['hand.r']
    for i,(Rm,h) in enumerate(I):
        N=places(Rm,h); Rl=Rm['hand.l']; S=N['hand.l']+Rl@(J['corde']-J['hand.l']); G=N['hand.l']+Rl@g; Q=N['hand.r']+Rm['hand.r']@gr; d0=np.linalg.norm(S-G); q=Q-G; L=np.linalg.norm(q); cs=float(unit(S-G)@unit(q)); w=0.; t=1.
        if 'Draw' in c or 'Aiming' in c or (c=='Tir_Arc' and i<=10): w=float(np.clip((L-d0)/.05,0,1)*np.clip((cs-.80)/.12,0,1))
        lache=i-(10 if c=='Tir_Arc' else 0) if ('Release' in c or c=='Tir_Arc') else None
        if lache is not None and lache>=0:
            w=float(np.clip((L-d0)/.05,0,1)) if lache==0 else 0.; t=1. if lache==0 else float(np.clip((i-(n-7))/6,.001,1))
        P=S+w*(Q-S); d1=Rl@[1,0,0]; cible=G+Rl@(J['fleche']-J['corde']); A=P+Rl@(J['fleche']-J['corde']); d2=unit((1-w)*d1+w*unit(cible-A)); X.append((P,A,aligner(d1,d2)@Rl,t,w))
    print('CORDE',c,'tirée au plus de',round(max(np.linalg.norm(x[0]-(places(*I[k])['hand.l']+I[k][0]['hand.l']@(J['corde']-J['hand.l']))) for k,x in enumerate(X)),2),'m, images tirées',sum(x[4]>.5 for x in X),'sur',n,flush=True); return X
# une allure par ennemi : le dos et la tête, ajoutés à tous ses gestes. +X : penché en avant ; +Y : tête ou épaule qui tombe à sa gauche ; +Z : tourné vers sa gauche
ALLURE={'guerrier':{'spine':((1,0,0),7),'chest':((0,1,0),5),'head':((0,1,0),14)},'hache':{'spine':((1,0,0),13),'chest':((1,0,0),10),'head':((1,0,0),-14)},'bouclier':{'spine':((1,0,0),9),'chest':((1,0,0),7),'head':((1,0,0),4)},'briseur':{'spine':((1,.5,0),8),'chest':((0,0,1),8),'head':((1,-1.4,0),12)},'archer':{'chest':((0,1,0),-4),'head':((0,1,0),-11)}}
def allure(r,I,par):
    A=ALLURE.get(r)
    if not A: return I
    def sous(x,b):
        while x: 
            if x==b: return True
            x=par.get(x)
        return False
    J_=[]
    for Rm,h in I:
        Rm=dict(Rm)
        for b,(ax,deg) in A.items():
            C=Rm[b]; q=C@rot(ax,deg)@C.T
            for x in Rm:
                if sous(x,b): Rm[x]=q@Rm[x]
        J_.append((Rm,h))
    return J_
def un_seul_halo(f):
    """Le halo éclaire seul. Blender range deux fois l'image du halo (couleur et transparence) sous le même nom : le fichier n'en garde qu'une."""
    import json
    b=open(f,'rb').read(); k=int.from_bytes(b[12:16],'little'); j=json.loads(b[20:20+k]); I=[i for i,m in enumerate(j['images']) if m['name']=='halo']
    if len(I)<2: return
    m=next(m for m in j['materials'] if m['name']=='halo'); m['pbrMetallicRoughness']['baseColorTexture']['index']=m['emissiveTexture']['index']; assert I[1]==len(j['images'])-1; j['images'].pop(); j['textures']=[t for t in j['textures'] if t.get('source',t.get('extensions',{}).get('EXT_texture_webp',{}).get('source'))!=I[1]]
    assert all(q['index']<len(j['textures']) for m in j['materials'] for q in (*[v for v in m.values() if isinstance(v,dict) and 'index' in v],*[v for v in m.get('pbrMetallicRoughness',{}).values() if isinstance(v,dict) and 'index' in v]))
    m.pop('emissiveFactor',None); m.pop('emissiveTexture',None); m['extensions']={'KHR_materials_unlit':{}}; m['pbrMetallicRoughness']={'baseColorFactor':[1,1,1,1],'baseColorTexture':{'index':m['pbrMetallicRoughness']['baseColorTexture']['index']},'metallicFactor':0,'roughnessFactor':1}; j['extensionsUsed']=sorted({*j['extensionsUsed'],'KHR_materials_unlit'})   # une lueur : ni ombre ni reflet du ciel
    s=json.dumps(j,separators=(',',':')).encode(); s+=b' '*(-len(s)%4); r=b[20+k:]; open(f,'wb').write(b'glTF'+(2).to_bytes(4,'little')+(20+len(s)+len(r)).to_bytes(4,'little')+len(s).to_bytes(4,'little')+b'JSON'+s+r)
def centrer(f):
    """Certains gestes de KayKit posent tout le corps à côté de sa place. Sur ces grands corps, il glisserait d'un coup au changement de geste : chaque geste part du même endroit que la pose de repos."""
    import json
    b=bytearray(open(f,'rb').read()); k=int.from_bytes(b[12:16],'little'); j=json.loads(b[20:20+k]); o=20+k+8; N=j['nodes']; P={c:i for i,n in enumerate(N) for c in n.get('children',[])}; h=next(i for i,n in enumerate(N) if n.get('name')=='hips'); chaine=[h]; vus={}
    while chaine[-1] in P: chaine.append(P[chaine[-1]])
    def mat(q): x,y,z,w=q; return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
    def cles(a,i,quoi):   # les valeurs d'un os dans un geste : on écrit directement dans le fichier
        s=next((a['samplers'][c['sampler']] for c in a['channels'] if c['target'].get('node')==i and c['target']['path']==quoi),None)
        if s is None: return None,None
        q=j['accessors'][s['output']]; v=j['bufferViews'][q['bufferView']]; assert q['componentType']==5126 and s.get('interpolation')!='CUBICSPLINE' and 'byteStride' not in v; n=3 if quoi=='translation' else 4
        return s['output'],np.frombuffer(b,'<f4',q['count']*n,o+v.get('byteOffset',0)+q.get('byteOffset',0)).reshape(-1,n)
    def depart(a):   # place du bassin à la première image, et le tour de chaque parent
        v=np.zeros(3); tours={}
        for i in chaine:
            t=r=None
            if a: t,r=cles(a,i,'translation')[1],cles(a,i,'rotation')[1]
            v=mat(N[i].get('rotation',(0,0,0,1)) if r is None else r[0])@v+np.array(N[i].get('translation',(0,0,0)) if t is None else t[0])
        M=np.eye(3)
        for i in chaine[:0:-1]: r=cles(a,i,'rotation')[1] if a else None; M=M@mat(N[i].get('rotation',(0,0,0,1)) if r is None else r[0])
        return v,M
    repos=depart(None)[0]
    for a in j['animations']:
        v,M=depart(a); d=(v-repos)*[1,0,1]; s,K=cles(a,h,'translation')
        if np.hypot(d[0],d[2])<.005 or K is None: continue
        assert s not in vus,(a['name'],vus.get(s)); vus[s]=a['name']; q=j['accessors'][s]; K=(K-M.T@d).astype('<f4'); p=o+j['bufferViews'][q['bufferView']].get('byteOffset',0)+q.get('byteOffset',0); b[p:p+K.nbytes]=K.tobytes(); print('CENTRE',a['name'],(d*100).round().tolist())
        if 'min' in q: q['min'],q['max']=K.min(0).tolist(),K.max(0).tolist()
    s=json.dumps(j,separators=(',',':')).encode(); s+=b' '*(-len(s)%4); r=bytes(b[20+k:]); open(f,'wb').write(b'glTF'+(2).to_bytes(4,'little')+(20+len(s)+len(r)).to_bytes(4,'little')+len(s).to_bytes(4,'little')+b'JSON'+s+r)
def exporter(r):
    global ROLE; ROLE=r
    t0=time.time(); arc=r=='archer'; rep,par,hz,R=releve(KKS,COMMUN+([] if arc else CLIPS[r]))
    if arc: R.update(releve(KKR,CLIPS[r])[3])
    print('CLIPS',{c:len(i) for c,i in R.items()},round(time.time()-t0),flush=True); FAITES.clear(); vider(); bpy.context.scene.render.fps=30; p,taille,_,_=ROLES[r](); bpy.context.scene.render.fps=30  # le fichier du squelette de base remet 24, et tous les gestes ralentissent
    V,F,U,W,M,X,PI_=atlas(p); Y=[(o,v,w) for o,v,w in p.M if o.data.materials[0].name.startswith('yeux')]; YV=np.concatenate([v for _,v,_ in Y]) if Y else None; YF=[]; k=0
    for o,v,_ in Y: o.data.calc_loop_triangles(); YF+=[np.array(x.vertices[:])+k for x in o.data.loop_triangles]; k+=len(v)
    coul=tuple(next(n for n in Y[0][0].data.materials[0].node_tree.nodes if n.type=='BSDF_PRINCIPLED').inputs['Emission Color'].default_value)[:3] if Y else None; libre=np.array([not o.get('arme') for o,v,w in p.M if not o.data.materials[0].name.startswith('yeux') for _ in range(len(v))]) if 0 else None
    J={b:v*taille for b,v in p.J.items()}; J['root']=np.zeros(3); NV=normales(V,F)
    for c in 'lr': J['wrist.'+c]=J['hand.'+c]*.999+J['lowerarm.'+c]*.001; J['handslot.'+c]=J.get('prise.'+c,J['hand.'+c])
    if r in ALLURE: X[0][...,:3]=np.clip(X[0][...,:3]**.80*1.06,0,1)   # os et haillons plus clairs : on doit les voir venir de nuit
    HA=[(v,o.data.materials[0]) for o,v,w in p.M if o.data.materials[0].name.startswith('halo')]
    bpy.data.batch_remove([*bpy.data.objects]); demi=lambda a:(a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4; I=[image(r+'_couleur',X[0],True),image(r+'_matiere',demi(X[1]),False),image(r+'_relief',demi(X[2]),False)]
    ad=bpy.data.armatures.new('Rig'); arm=bpy.data.objects.new('Rig',ad); bpy.context.scene.collection.objects.link(arm); seul(arm); bpy.ops.object.mode_set(mode='EDIT')
    from mathutils import Matrix,Quaternion
    for b in KOS: e=ad.edit_bones.new(b); e.head=(0,0,0); e.tail=(0,.08*taille/2,0); e.matrix=Matrix.Translation(Vector(J[b]))@Matrix(rep[b].tolist()).to_4x4(); e.parent=ad.edit_bones[par[b]] if par[b] else None
    PLUS=['corde','fleche'] if arc else []
    for b in PLUS: rep[b]=np.eye(3); par[b]='hand.l'; e=ad.edit_bones.new(b); e.head=(0,0,0); e.tail=(0,.05,0); e.matrix=Matrix.Translation(Vector(J[b])); e.parent=ad.edit_bones['hand.l']
    bpy.ops.object.mode_set(mode='OBJECT'); mats=[materiau(r,I,False),materiau(r+'_troue',I,True)]
    for nom in sorted(set(PI_)):
        k=np.ones(len(F),bool) if nom is None else PI_==nom; q,f=np.unique(F[k],return_inverse=True); objet(nom or NOMS[r],V[q]*taille,f.reshape(-1,3),U[k],W[q],mats if M[k].any() and not M[k].all() else [mats[int(M[k][0])]],M[k] if M[k].any() and not M[k].all() else np.zeros(int(k.sum()),int),arm,NV[q]); print('PIECE',nom,int(k.sum()),flush=True)
    if Y:   # surface 0 : les yeux ; surface 1 : leur halo, s'ils n'ont pas de fumée
        k=len(YV); n=len(YF); U0=[np.zeros((n,3,2))]; F0=[np.array(YF)]; carre=np.array([(0,0),(1,0),(1,1),(0,1)],float)
        for v,_ in HA: F0.append(np.array([(0,1,2),(0,2,3)])+k); U0.append(carre[[(0,1,2),(0,2,3)]]); k+=4
        EV=np.concatenate([YV]+[v for v,_ in HA]); EF=np.concatenate(F0); WY=np.zeros((len(EV),len(OS))); WY[:,IX['head']]=1; objet('Eyes',EV*taille,EF,np.concatenate(U0),WY,[matiere('Eyes',tuple(c*.15 for c in coul),.5,0,coul,1.2)]+[m for _,m in HA[:1]],np.array([0]*n+[1]*(len(EF)-n)),arm)
    if arc:
        for nom,b in (('Corde','corde'),('Fleche','fleche')):
            o=bpy.data.objects[nom]; P_=np.array([v.co for v in o.data.vertices]); K=[i for i,v in enumerate(P_) if nom=='Fleche' or abs(v[2]-J['corde'][2])<.03*taille]; g=o.vertex_groups.new(name=b); [x.remove(K) for x in o.vertex_groups if x.name!=b]; g.add(K,1.,'REPLACE'); print('LIE',nom,len(K),'points sur',len(P_),flush=True)
    # clips : mêmes rotations dans le monde, hanches à l'échelle, pieds jamais sous le sol
    corps=np.random.default_rng(1).permutation(np.nonzero(W[:,[IX[b] for b in OS if not b.startswith('hand')]].sum(1)>.9)[0])[:900]; Vs,Ws=V[corps]*taille,W[corps]; loc={b:(rep[par[b]].T@rep[b] if par[b] else rep[b]) for b in KOS+PLUS}; arm.animation_data_create()
    def places(Rm,h):
        N={}
        for b in KOS: N[b]=J[b]*1. if par[b] is None else N[par[b]]+Rm[par[b]]@(J[b]-J[par[b]])+(np.array(h)*(J['hips'][2]/hz) if b=='hips' else 0)
        return N
    if arc: D_,L_=R['Ranged_Bow_Draw'],R['Ranged_Bow_Release']; R['Tir_Arc']=[D_[int(round(i))] for i in np.linspace(0,len(D_)-1,11)]+L_[1:]   # le jeu lâche la flèche 0,35 s après le début du geste
    R={c:allure(r,I_,par) for c,I_ in R.items()}
    if arc: R={c:avec_arc(c,I_) for c,I_ in R.items()}
    if r=='mage': R={c:avec_baton(c,I_,hz) for c,I_ in R.items()}
    if r=='brute':   # où sa main gauche atteint vraiment le manche : on essaie plusieurs places
        essais={x:[float(np.percentile(deux_mains(c,R[c],J,places,x*taille/2,True),90)) for c in ('2H_Melee_Idle','2H_Melee_Attack_Chop','2H_Melee_Attack_Slice')] for x in np.arange(.17,.50,.03).round(2)}; print('PRISE GAUCHE',{float(x):np.round(v,3).tolist() for x,v in essais.items()},flush=True); bon=min(essais,key=lambda x:sum(essais[x])+essais[x][0]); print('CHOISIE',bon,flush=True)
    if r in ('brute','seigneur','hache'): R={c:deux_mains(c,I_,J,places,{'brute':bon if r=='brute' else 0,'seigneur':-.045,'hache':.13}[r]*taille/2) if c.startswith('2H') else I_ for c,I_ in R.items()}
    for c,Im in R.items():
        TIR=tir(c,Im,J,places) if arc else None
        act=bpy.data.actions.new(c); arm.animation_data.action=act; P=[]; bas=[]
        for Rm,h in Im:
            N=places(Rm,h); P.append(N); bas.append(sum(Ws[:,i:i+1]*((Vs-J[b])@Rm[b].T+N[b]) for i,b in enumerate(OS))[:,2].min())
        bas=np.array(bas); bas=bas-.3*(bas-bas.min()) if c.startswith(('Running','Walking')) else np.convolve(np.pad(bas,2,'edge'),np.ones(5)/5,'valid')
        for f,((Rm,h),N) in enumerate(zip(Im,P)):
            for b in KOS:
                pb=arm.pose.bones[b]; pb.rotation_mode='QUATERNION'; B=loc[b].T@((Rm[par[b]]@rep[par[b]]).T if par[b] else np.eye(3))@Rm[b]@rep[b]; q=Matrix(B.tolist()).to_quaternion(); 
                if f and q.dot(pb.rotation_quaternion)<0: q=-q
                pb.rotation_quaternion=q; pb.keyframe_insert('rotation_quaternion',frame=f)
            for b,k in zip(PLUS,(0,1)):
                X_=TIR[f]; pb=arm.pose.bones[b]; pb.rotation_mode='QUATERNION'; Q_=Rm['hand.l']@rep['hand.l']@loc[b]; Rn=X_[2] if b=='fleche' else Rm['hand.l']; q=Matrix((Q_.T@Rn).tolist()).to_quaternion()
                if f and q.dot(pb.rotation_quaternion)<0: q=-q
                pb.rotation_quaternion=q; pb.location=Vector(Q_.T@(X_[k]-(N['hand.l']+Rm['hand.l']@(J[b]-J['hand.l'])))); pb.scale=(X_[3],)*3 if b=='fleche' else (1,1,1); [pb.keyframe_insert(x,frame=f) for x in ('rotation_quaternion','location','scale')]
            d=np.array(h)*(J['hips'][2]/hz)-[0,0,bas[f]]; pb=arm.pose.bones['hips']; pb.location=Vector(rep['hips'].T@(Rm['root'].T@d)); pb.keyframe_insert('location',frame=f)
        tr=arm.animation_data.nla_tracks.new(); tr.name=c; st=tr.strips.new(c,0,act); arm.animation_data.action=None
        if act.slots: st.action_slot=act.slots[0]
        tr.mute=True
    for pb in arm.pose.bones: pb.rotation_quaternion=(1,0,0,0); pb.location=(0,0,0); pb.scale=(1,1,1)
    s=R_+f'sorties/{NOMS[r]}.glb'; bpy.ops.export_scene.gltf(filepath=s,export_format='GLB',export_animations=True,export_animation_mode='NLA_TRACKS',export_image_format='WEBP',export_image_quality=88,export_optimize_animation_size=True,export_yup=True,export_def_bones=False,export_all_influences=False)
    un_seul_halo(s); centrer(s); B=V*taille; print('BOITE pose T',B.min(0).round(2),B.max(0).round(2)); print('EXPORTE',s,os.path.getsize(s)//1024,'Ko','triangles',len(F),'taille',taille,round(time.time()-t0),'s',flush=True)
for r in ARG:
    try: exporter(r)
    except Exception: print('RATE',r); traceback.print_exc()
print('TOUT FINI',flush=True)
