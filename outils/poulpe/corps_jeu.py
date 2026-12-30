# corps_jeu.py : le vieux poulpe (k1.py, variante 2) sans ses bras, allégé et à os, prêt pour boss_final/eau/kraken.gd du jeu.
# Sort : rendus/corps_poulpe.glb, rendus/corps_poulpe.json (racines des bras, yeux, bec, dans le repère de Godot)
import sys,json; sys.argv=sys.argv[:1]; from k1 import *
from scipy.spatial import cKDTree
TAILLE=int(os.environ.get('TAILLE','4096')); TRI=int(os.environ.get('TRI','26000')); D=B+'rendus/'; GO=lambda p:[round(float(p[0]),3),round(float(p[2]),3),round(float(-p[1]),3)]
scene(64,64,8); S=bpy.context.scene; S.cycles.samples=int(os.environ.get('ECH','12')); S.render.bake.margin=16
K=kraken1(**VIEUX); T,W,E=K['T'],K['W'],K['E']; G=.25; v0=K['v0']; xs=v0[:,0]
def seul(*os_): bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in os_]; bpy.context.view_layer.objects.active=os_[0]
def points(o,quoi='co'): a=np.empty(len(o.data.vertices)*3); o.data.vertices.foreach_get(quoi,a); return a.reshape(-1,3)@np.array(o.matrix_world)[:3,:3].T+np.array(o.matrix_world)[:3,3]
# --- Les yeux et leurs paupières, comme sur l'image choisie
e=[]
for sg in (-1,1):
    m=(xs>1.55)&(xs<2.75)&(v0[:,1]>-.45); w=np.where(m,v0[:,2]*sg,-9); k=np.argsort(-w)[:60]; c=v0[k].mean(0); e.append((T(c-np.array([0,0,sg*.175])),W([.02,-.75,sg])))
avant=set(bpy.data.objects); yeux(K,e,G*E,(.21,.125,.03)); yeux_=[o for o in bpy.data.objects if o not in avant]; pau=[]
for p,d in e:
    bpy.ops.mesh.primitive_torus_add(major_radius=G*E,minor_radius=.54*G*E,major_segments=48,minor_segments=16,location=np.array(p)+u(d)*.045*E); t_=bpy.context.object; t_.rotation_euler=Vector(d).to_track_quat('Z','Y').to_euler(); t_.scale=(1.08,.80,1.3); t_.data.materials.append(K['mb'][1]); bpy.ops.object.shade_smooth(); pau.append(t_)
# --- Les coquillages : allégés, une petite image
from balanes import balanes
rng=np.random.default_rng(5); avant=set(bpy.data.objects); balanes(K['v'],K['f'],lambda v:(xs>2.7)&((v[:,1]>2.6)|(v[:,2]>6.6)),70,1.05,rng); coq=[o for o in bpy.data.objects if o not in avant and not o.hide_render]; mod=bpy.data.objects['balane']
mod.hide_render=False; mod=mod.copy(); mod.data=mod.data.copy(); bpy.data.objects['balane'].hide_render=True; S.collection.objects.link(mod); seul(mod); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=.002); bpy.ops.object.mode_set(mode='OBJECT'); print('coquillage',len(mod.data.polygons))
import bmesh
bm=bmesh.new(); bm.from_mesh(mod.data); reste=set(bm.verts); ilots=[]
while reste:
    pile=[reste.pop()]; il=[pile[0]]
    while pile:
        for ar_e in pile.pop().link_edges:
            for w_ in ar_e.verts:
                if w_ in reste: reste.remove(w_); pile.append(w_); il.append(w_)
    ilots.append(il)
ilots.sort(key=len,reverse=True); print('îlots',len(ilots),[len(i) for i in ilots[:4]]); bmesh.ops.delete(bm,geom=[v_ for il in ilots[1:] for v_ in il],context='VERTS'); bm.to_mesh(mod.data); bm.free()
dd=mod.modifiers.new('d','DECIMATE'); dd.ratio=min(1,700/len(mod.data.polygons)); bpy.ops.object.modifier_apply(modifier='d')
large_=max(mod.dimensions)
for part in (.01,.02,.035,.05,.07):
    if len(mod.data.polygons)<=900: break
    seul(mod); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=large_*part/max(mod.scale)); bpy.ops.object.mode_set(mode='OBJECT')
    dd=mod.modifiers.new('d','DECIMATE'); dd.ratio=min(1,700/max(1,len(mod.data.polygons))); bpy.ops.object.modifier_apply(modifier='d')
seul(mod); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
print('images du coquillage',[l.name for l in mod.data.uv_layers]); mod.data.uv_layers.active.name='UV'
bpy.ops.object.shade_smooth(); print('coquillage allégé',len(mod.data.polygons))
im=[n.image for n in mod.data.materials[0].node_tree.nodes if n.type=='TEX_IMAGE'][0]; from PIL import Image as PI
q=PI.open(bpy.path.abspath(im.filepath)).convert('RGB').resize((512,512)); a=np.asarray(q)*np.array([.75,.80,.80]); PI.fromarray(a.astype(np.uint8)).save(D+'coquillages.jpg',quality=88)
mc=bpy.data.materials.new('coquillages'); mc.use_nodes=True; n=mc.node_tree.nodes.new('ShaderNodeTexImage'); n.image=bpy.data.images.load(D+'coquillages.jpg'); mc.node_tree.links.new(n.outputs[0],mc.node_tree.nodes['Principled BSDF'].inputs['Base Color']); mc.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.75
mod.hide_render=True
coq=sorted(coq,key=lambda o:-o.matrix_world.to_scale()[0]); incrustes=coq[20:]; coq=coq[:20]
for o in incrustes: o.data=mod.data.copy(); o.matrix_world=o.matrix_world@Matrix.Diagonal((1,1,.3,1)); o.data.materials.clear(); o.data.materials.append(mc)
seul(*incrustes); bpy.ops.object.join(); incrustes=bpy.context.object; bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
for o in coq: o.data=mod.data.copy(); o.data.materials.clear(); o.data.materials.append(mc)
seul(*coq); bpy.ops.object.join(); coq=bpy.context.object; coq.name='Coquillages'; bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
# --- Le bec
be=uni('bec',(.012,.010,.010),.34); vb,hb=W([-.25,-1,0]),W([1,0,0]); lieu=T(K['bouche']); bc=bec(be,2.6,lieu,vb,hb,7000); bc.name='Bec'; seul(bc); dd=bc.modifiers.new('d','DECIMATE'); dd.ratio=min(1,5000/len(bc.data.polygons)); bpy.ops.object.modifier_apply(modifier='d'); bpy.ops.object.shade_smooth()
# --- La peau : la numérisation entière en haut, une copie allégée en bas, et trois images prises de l'une sur l'autre
haut=K['o']; autres=[bpy.data.objects[n] for n in ('bouchons',) if n in bpy.data.objects]; vh=points(haut); arbre=cKDTree(vh)
def epaule(i,fin=6):
    p,a=K['P'][i],K['A'][i]; t=u(p-a); bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=fin,radius=1); o=bpy.context.object; v=points(o); n=len(o.data.polygons); f=np.empty(n*3,np.int32); o.data.polygons.foreach_get('vertices',f); bpy.data.objects.remove(o)
    b=1+.07*np.sin(v@np.array([5.1,3.3,2.2])+i)*np.sin(v@np.array([-2.4,6.2,3.1]))+.035*np.sin(v@np.array([13.,-9.,7.])+2*i)*np.sin(v@np.array([4.,11.,-12.])); v=v*b[:,None]; z=v[:,2]; et=1.12*np.where(z>0,1-.10*z,1); w=u(W(t)); x_=u(np.cross(w,[.3,.2,1.])); y_=np.cross(w,x_)
    q=T(p-t*.30)+np.outer(v[:,0]*et,x_)+np.outer(v[:,1]*et,y_)+np.outer(z*1.7,w); f=f.reshape(-1,3); return maille(f'epaule{i}',q,f,(np.array([.35,.35])+.03*v[:,:2])[f],[K['mb'][0]])
def copie(o): c=o.copy(); c.data=o.data.copy(); S.collection.objects.link(c); return c
bas=[copie(o) for o in [haut,*autres,*pau]]; seul(*bas); bpy.ops.object.join(); bas=bpy.context.object; bas.name='Corps'; bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
autres+=[epaule(i) for i in range(8)]+[incrustes]
seul(haut,*autres,*pau); bpy.ops.object.join(); haut=bpy.context.object; bpy.ops.object.transform_apply(location=True,rotation=True,scale=True); print('peau entière',len(haut.data.polygons),'triangles',points(haut).min(0).round(1),points(haut).max(0).round(1),flush=True)
seul(bas); print('peau à alléger',len(bas.data.polygons),flush=True)
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=.004); bpy.ops.object.mode_set(mode='OBJECT')
dd=bas.modifiers.new('d','DECIMATE'); dd.ratio=min(1,TRI/len(bas.data.polygons)); dd.use_collapse_triangulate=True; bpy.ops.object.modifier_apply(modifier='d'); print('peau seule',len(bas.data.polygons),flush=True); ep=[epaule(i,4) for i in range(8)]; EP=np.vstack([points(o) for o in ep]); seul(bas,*ep); bpy.ops.object.join(); bas=bpy.context.object; bas.name='Corps'; bpy.ops.object.shade_smooth()
while bas.data.uv_layers: bas.data.uv_layers.remove(bas.data.uv_layers[0])
bas.data.uv_layers.new(name='UV'); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(66),island_margin=.003); bpy.ops.object.mode_set(mode='OBJECT'); print('peau allégée',len(bas.data.polygons),flush=True)
def cuire(genre,nom,couleur,t=TAILLE):
    i=bpy.data.images.new(nom,t,t); i.colorspace_settings.name='sRGB' if couleur else 'Non-Color'; t0=time.time(); x=bpy.data.materials.new('cuisson'); x.use_nodes=True; n=x.node_tree.nodes.new('ShaderNodeTexImage'); n.image=i; x.node_tree.nodes.active=n
    bas.data.materials.clear(); bas.data.materials.append(x); bas.data.polygons.foreach_set('material_index',np.zeros(len(bas.data.polygons),np.int32)); seul(bas); haut.select_set(True); [setattr(o,'hide_render',o not in (haut,bas)) for o in S.objects if o.type=='MESH']
    bpy.ops.object.bake(type=genre,pass_filter={'COLOR'} if genre=='DIFFUSE' else set(),use_selected_to_active=True,cage_extrusion=.22,max_ray_distance=.6,margin=16,use_clear=True); print('cuit',nom,round(time.time()-t0),'s',flush=True); return i
def ecrire(i,nom,a=None,t=TAILLE):
    if a is not None: i=bpy.data.images.new(nom,t,t); i.colorspace_settings.name='Non-Color'; i.pixels.foreach_set(a.ravel())
    p=D+f'corps_{nom}.png'; i.filepath_raw=p; i.file_format='PNG'; i.save(); j=bpy.data.images.load(p); j.colorspace_settings.name=i.colorspace_settings.name; return j
alb=ecrire(cuire('DIFFUSE','couleur',True),'couleur'); nor=ecrire(cuire('NORMAL','relief',False),'relief'); r=np.empty(TAILLE*TAILLE*4,np.float32); cuire('ROUGHNESS','rug',False).pixels.foreach_get(r); r=r.reshape(TAILLE,TAILLE,4)[::2,::2].reshape(-1,4); a=np.ones_like(r); a[:,1]=np.clip(.42+.55*r[:,0],.5,1); a[:,2]=0; orm=ecrire(None,'orm',a,TAILLE//2)
mt=bpy.data.materials.new('peau'); mt.use_nodes=True; nt=mt.node_tree; BS=nt.nodes['Principled BSDF']; tx=lambda i: (lambda n:(setattr(n,'image',i),n)[1])(nt.nodes.new('ShaderNodeTexImage')); nt.links.new(tx(alb).outputs[0],BS.inputs['Base Color']); sp=nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(tx(orm).outputs[0],sp.inputs[0]); nt.links.new(sp.outputs[1],BS.inputs['Roughness']); nt.links.new(sp.outputs[2],BS.inputs['Metallic']); nm=nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(tx(nor).outputs[0],nm.inputs['Color']); nt.links.new(nm.outputs[0],BS.inputs['Normal']); bas.data.materials.clear(); bas.data.materials.append(mt)
# --- Les os : la tête, puis trois pour le manteau ; la bouche et les deux moitiés du bec
c_=lambda x:vh[np.abs(xs-x)<.12].mean(0); X=[1.15,1.65,2.3,3.0,float(np.quantile(xs,.985))]; J=[c_(x) for x in X]; print('os',np.round(J,1).tolist())
ar_=bpy.data.armatures.new('Poulpe'); ar=bpy.data.objects.new('PoulpeArmature',ar_); S.collection.objects.link(ar); seul(ar); bpy.ops.object.mode_set(mode='EDIT')
def os_(nom,a,b,pere=None): q=ar_.edit_bones.new(nom); q.head=Vector(a); q.tail=Vector(b); q.parent=ar_.edit_bones[pere] if pere else None
os_('corps',J[0],J[1]); os_('tete',J[1],J[2],'corps'); os_('manteau1',J[2],J[3],'tete'); os_('manteau2',J[3],(J[3]+J[4])/2,'manteau1'); os_('manteau3',(J[3]+J[4])/2,J[4],'manteau2')
vb,hb=u(vb),u(hb-u(vb)*(hb@u(vb))); pb=points(bc); av=(pb-lieu)@vb; ha=(pb-lieu)@hb; fond=lieu+vb*np.quantile(av,.12); os_('bouche',fond-vb*.6,fond,'corps'); os_('bec_haut',fond,fond+vb*1.4+hb*.01,'bouche'); os_('bec_bas',fond,fond+vb*1.4-hb*.01,'bouche'); bpy.ops.object.mode_set(mode='OBJECT')
def lier(o,poids):
    for nom,p in poids.items():
        g=o.vertex_groups.new(name=nom)
        for i in np.flatnonzero(p>.002): g.add([int(i)],float(p[i]),'REPLACE')
    o.parent=ar; m=o.modifiers.new('os','ARMATURE'); m.object=ar
def poids_corps(p):
    x=xs[arbre.query(p)[1]]; c=[1.2,1.75,2.5,3.2,X[4]-.2]; noms=['corps','tete','manteau1','manteau2','manteau3']; R={}
    for i,nom in enumerate(noms):
        h=np.interp(x,[c[i-1],c[i]] if i else [0,c[0]],[0,1] if i else [1,1]); 
        if i<4: h=np.where(x>c[i],np.interp(x,[c[i],c[i+1]],[1,0]),h)
        R[nom]=h
    return R
pc=points(bas); R=poids_corps(pc); dl=np.linalg.norm(pc-lieu,axis=1); k=np.clip(1-(dl-1.2)/1.8,0,1); k=k*k*(3-2*k)*.85; de_l_epaule=cKDTree(EP).query(pc)[0]<1e-3; k[de_l_epaule]=0; R={n:p*(1-k) for n,p in R.items()}; R['bouche']=k; [p.__setitem__(de_l_epaule,1. if n=='corps' else 0.) for n,p in R.items()]; print('sommets des épaules',int(de_l_epaule.sum())); lier(bas,R); lier(coq,poids_corps(points(coq)))
lo=np.clip((av-np.quantile(av,.10))/(np.quantile(av,.45)-np.quantile(av,.10)),0,1); mi=np.median(ha); lier(bc,{'bouche':1-lo,'bec_haut':lo*(ha>=mi),'bec_bas':lo*(ha<mi)})
seul(*yeux_)
for o in yeux_: seul(o); bpy.ops.object.transform_apply(location=True,rotation=True,scale=True); o.name=('Oeil' if 'iris' in o.data.materials[0].name else 'Pupille')+('_g' if points(o)[:,0].mean()>0 else '_d'); lier(o,{'tete':np.ones(len(o.data.vertices))})
# --- Les gestes
from mathutils import Quaternion as Qn
def geste(nom,duree,f,boucle=False,ips=30):
    act=bpy.data.actions.new(nom); ar.animation_data_create(); ar.animation_data.action=act; N=int(duree*ips); S.render.fps=ips
    for t in range(0,N+1,3):
        h=f(t/ips,t/N)
        for q in ar.pose.bones:
            tour,taille,avance=h.get(q.name,((0,0,0),(1,1,1),(0,0,0))); q.rotation_mode='QUATERNION'; M=ar_.bones[q.name].matrix_local.to_3x3(); a,b,c=map(math.radians,tour)
            q.rotation_quaternion=(M.inverted()@(Qn((1,0,0),a)@Qn((0,1,0),b)@Qn((0,0,1),c)).to_matrix()@M).to_quaternion(); q.scale=taille; q.location=M.inverted()@Vector(avance)
            if not q.name.startswith('bec'): [q.keyframe_insert(z,frame=t) for z in ('rotation_quaternion','scale','location')]
    ar.animation_data.action=None; tr=ar.animation_data.nla_tracks.new(); tr.name=nom; st=tr.strips.new(nom,0,act); (st.action_slot is None) and setattr(st,'action_slot',act.slots[0])
G_=lambda x,c,l:math.exp(-((x-c)/l)**2); Z0=(0,0,0); U1=(1,1,1); gros=lambda k,l=0:(1+k,1+l,1+k)
def repos(t,s):
    w=2*math.pi*s; sou=.5+.5*math.sin(2*w); return dict(corps=((1.2*math.sin(w),0,1.5*math.sin(w+1)),U1,(0,0,.18*math.sin(w))),tete=((1.5*math.sin(w-.6),0,2*math.sin(w+.4)),gros(.015*sou),Z0),manteau1=((2.5*math.sin(w-1.),0,1.5*math.sin(w)),gros(.05*sou),Z0),manteau2=((3*math.sin(w-1.6),0,2*math.sin(w-.6)),gros(.035*math.sin(2*w-.7)),Z0),manteau3=((3*math.sin(w-2.2),0,0),gros(.02*math.sin(2*w-1.3)),Z0),bouche=(Z0,gros(.03*math.sin(4*w)),Z0))
def avaler(t,s):
    # la bouche happe, puis la bouchée remonte dans la tête et le manteau
    a=G_(t,.18,.12); return dict(bouche=(Z0,gros(.30*a-.12*G_(t,.42,.1)),tuple(vb*(1.1*a-.9*G_(t,.42,.12)))),corps=((-7*a+4*G_(t,.55,.15),0,0),gros(.16*G_(t,.42,.12)),Z0),tete=((-4*a,0,0),gros(.20*G_(t,.62,.13)),Z0),manteau1=((6*G_(t,.8,.2),0,0),gros(.17*G_(t,.85,.16)),Z0),manteau2=((4*G_(t,.95,.2),0,0),gros(.13*G_(t,1.05,.18)),Z0))
def crier(t,s):
    a=G_(t,.35,.22); b=G_(t,.95,.32); return dict(corps=((9*a-16*b,0,0),U1,tuple(-vb*.8*a+vb*1.7*b)),tete=((5*a-8*b,0,0),gros(.10*b),Z0),manteau1=((7*a-9*b,0,0),gros(.22*a-.16*b),Z0),manteau2=((5*a-7*b,0,0),gros(.18*a-.14*b),Z0),bouche=(Z0,gros(.35*b),tuple(vb*.9*b)))
def blesse(t,s):
    a=G_(t,.12,.10); b=G_(t,.40,.22); return dict(corps=((13*a+5*b,6*a,-9*a),U1,tuple(-vb*1.3*a)),tete=((8*a,0,-8*a+4*b),gros(-.08*a),Z0),manteau1=((-10*a+6*b,0,7*a),gros(-.22*a+.05*b),Z0),manteau2=((-12*a+8*b,0,6*b),gros(-.18*a),Z0),bouche=(Z0,gros(-.2*a),Z0))
def mort(t,s):
    k=min(1,t/2.6); k=k*k*(3-2*k); tr_=math.sin(26*t)*max(0,1-t/.9); return dict(corps=((24*k+2*tr_,8*k,14*k),U1,Z0),tete=((14*k,0,10*k+2*tr_),gros(-.05*k),Z0),manteau1=((20*k,0,12*k),gros(-.24*k,-.05*k),Z0),manteau2=((24*k,0,8*k),gros(-.30*k,-.08*k),Z0),manteau3=((18*k,0,0),gros(-.25*k),Z0),bouche=(Z0,gros(.15*k),tuple(vb*.5*k)))
for nom,duree,f in (('Flying_Idle',5.,repos),('HitReact',1.4,avaler),('Headbutt',1.7,crier),('Blessure',.9,blesse),('Death',3.2,mort)): geste(nom,duree,f)
for q in ar.pose.bones: q.rotation_quaternion=(1,0,0,0); q.scale=U1; q.location=Z0
# --- Là où tiennent les huit bras
rac=[]
for i in range(8):
    p,a=K['P'][i],K['A'][i]; t=u(p-a); o=np.array([0,-1.,0])+.5*u(K['bouche']-p); d=u(W(t)); w=W(o); w=u(w-d*(w@d)); rac.append(dict(ou=GO(T(p-t*.95)),vers=GO(d),ventre=GO(w)))
info=dict(racines=rac,yeux=[GO(p) for p,d in e],bec=GO(lieu),bec_vers=GO(vb),charniere=GO(np.cross(vb,hb)),bas=float(pc[:,2].min()),haut=float(pc[:,2].max())); json.dump(info,open(D+'corps_poulpe.json','w'),indent=1); print(json.dumps(info))
seul(ar,bas,coq,bc,*yeux_); S.frame_set(0); s_=D+'corps_poulpe.glb'
bpy.ops.export_scene.gltf(filepath=s_,export_format='GLB',use_selection=True,export_image_format='JPEG',export_image_quality=88,export_animations=True,export_animation_mode='NLA_TRACKS',export_tangents=False,export_yup=True); print('PHOTO',s_,round(os.path.getsize(s_)/1e6,1),'Mo',sum(len(o.data.polygons) for o in (bas,coq,bc,*yeux_)),'triangles',flush=True)
