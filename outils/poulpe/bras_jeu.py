# bras_jeu.py [gueule calmar poulpe] : le vrai bras de poulpe, allégé et à os, prêt pour ossature/tentacule.gd du jeu.
# Un seul morceau du scan est photographié (couleur, relief, brillance), puis répété de plus en plus petit : une image pour tout le bras.
# Le bras monte le long de +Z (Blender), donc +Y dans Godot. UV2.x : ventre ; UV2.y : ventouse.
import sys; from monstre import *
sys.argv=sys.argv[:1]+[a for a in sys.argv[1:] if not a.isdigit()]; QUI=sys.argv[1:] or ['gueule','calmar','poulpe']
T=int(os.environ.get('TAILLE','2048')); Q=.46; SUITE=7; LONG=20.; RAYON=1.3; OS=22; R1=1.2; D=B+'rendus/'
TR=[4200,3000,1700,1000,600,350,220]
PEAUX=dict(
 gueule=dict(pal=[(0,(.006,.005,.004)),(.35,(.040,.030,.022)),(.62,(.12,.095,.070)),(.85,(.27,.23,.17)),(1,(.45,.40,.31))],teinte=(.27,.215,.165),sature=.65,algues=.55,cicatrices=.7,pustules=.6,mouille=.5,vraie=.5,plis=.10),
 calmar=dict(pal=[(0,(.008,.004,.004)),(.32,(.045,.018,.016)),(.6,(.125,.055,.046)),(.85,(.27,.17,.145)),(1,(.44,.36,.32))],teinte=(.40,.25,.22),sature=.7,algues=.3,cicatrices=.7,pustules=.4,mouille=.6,vraie=.55,plis=.10),
 poulpe=dict(pal=[(0,(.006,.007,.005)),(.35,(.034,.032,.020)),(.62,(.095,.080,.048)),(.85,(.20,.165,.11)),(1,(.34,.29,.21))],teinte=(.36,.33,.26),sature=.75,algues=.85,cicatrices=.8,pustules=.7,vraie=.6))
scene(64,64,8); S=bpy.context.scene; S.cycles.samples=12; S.render.bake.margin=12
m=bras_modele(Q,1); v=m['v']*R1; f=m['f']; s=np.clip(v[:,2]/v[:,2].max(),0,1); v[:,:2]*=((1-.10*np.clip((s-.93)/.07,0,1))/(1-.32*np.clip((s-.95)/.05,0,1)))[:,None]; print('morceau',len(v),'points',len(f),'triangles',v.min(0).round(2),v.max(0).round(2)); lon=v[:,2].max()
im=[image(B+f'sources/7fb48f6c/im{i}.jpeg') for i in range(3)]
def seul(o): bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
haut=maille('haut',v,f,m['uv'],[peau(f'{QUI[0]}{i}',x,moy=.24,**PEAUX[QUI[0]]) for i,x in enumerate(im)],m['t'])
def allege(source,n,nom,deplie=False):
    o=source.copy(); o.data=source.data.copy(); o.name=nom; S.collection.objects.link(o); seul(o); d=o.modifiers.new('d','DECIMATE'); d.ratio=min(1,n/len(o.data.polygons)); d.use_collapse_triangulate=True; bpy.ops.object.modifier_apply(modifier='d'); bpy.ops.object.shade_smooth()
    if deplie:
        while o.data.uv_layers: o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name='UV'); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(66),island_margin=.004); bpy.ops.object.mode_set(mode='OBJECT'); l=o.data.uv_layers[0]; w=np.empty(len(o.data.loops)*2,np.float32); l.data.foreach_get('uv',w); w=w.reshape(-1,2); print('image couverte jusqu à',w.max(0).round(2)); w=(w-w.min(0))/np.ptp(w,axis=0)*.992+.004; l.data.foreach_set('uv',w.ravel())
    print(nom,len(o.data.polygons),'triangles'); return o
bas=[allege(haut,TR[0],'bas0',True)]
for i in range(1,SUITE): bas.append(allege(bas[-1],TR[i],f'bas{i}'))
def cuire(genre,nom,couleur,mats=None):
    i=bpy.data.images.new(nom,T,T,float_buffer=False); i.colorspace_settings.name='sRGB' if couleur else 'Non-Color'; t0=time.time()
    x=bpy.data.materials.new('cuisson'); x.use_nodes=True; n=x.node_tree.nodes.new('ShaderNodeTexImage'); n.image=i; x.node_tree.nodes.active=n; bas[0].data.materials.clear(); bas[0].data.materials.append(x); bas[0].data.polygons.foreach_set('material_index',np.zeros(len(bas[0].data.polygons),np.int32))
    seul(bas[0]); haut.select_set(True); [setattr(o,'hide_render',o not in (haut,bas[0])) for o in S.objects if o.type=='MESH']
    bpy.ops.object.bake(type=genre,pass_filter={'COLOR'} if genre=='DIFFUSE' else set(),use_selected_to_active=True,cage_extrusion=.10*R1,max_ray_distance=.25*R1,margin=12,use_clear=True); print('cuit',nom,round(time.time()-t0),'s',flush=True); return i
def ecrire(i,nom,a=None):
    if a is not None: i=bpy.data.images.new(nom,T,T); i.colorspace_settings.name='Non-Color'; i.pixels.foreach_set(a.ravel())
    p=D+f'bras_{nom}.png'; i.filepath_raw=p; i.file_format='PNG'; i.save(); j=bpy.data.images.load(p); j.colorspace_settings.name=i.colorspace_settings.name; return j
nor=ecrire(cuire('NORMAL','relief',False),'relief'); r=np.empty(T*T*4,np.float32); cuire('ROUGHNESS','rug',False).pixels.foreach_get(r); r=r.reshape(-1,4); a=np.ones_like(r); a[:,1]=np.clip(.42+.55*r[:,0],.5,1); a[:,2]=0; orm=ecrire(None,'orm',a)
# --- Les morceaux bout à bout, un seul maillage
P=[];F=[];UV=[];o0=0.;e=1.;b=0; lr=np.linspace(0,lon,40); ray=np.array([np.median(np.linalg.norm(v[np.abs(v[:,2]-z)<lon/30][:,:2],axis=1)) for z in lr])
def profil(a,b):
    # rayon moyen selon l'angle, entre deux hauteurs (0 à 1), rapporté au rayon du bras ; adouci
    k=(v[:,2]>a*lon)&(v[:,2]<b*lon); t=np.arctan2(v[k,1],v[k,0]); q=np.linalg.norm(v[k,:2],axis=1)/np.interp(v[k,2],lr,ray); A=np.column_stack([np.ones(k.sum())]+[g(n*t) for n in (1,2) for g in (np.cos,np.sin)]); c=np.linalg.lstsq(A,q,rcond=None)[0]; return lambda t: np.column_stack([np.ones(len(t))]+[g(n*t) for n in (1,2) for g in (np.cos,np.sin)])@c
FIN=profil(.82,.93); DEBUT=profil(.06,.18); FIN_=float(np.interp(.9*lon,lr,ray)/(np.interp(.1*lon,lr,ray)*Q)); print('raccord',round(FIN_,2)); ratio=(RAYON/np.interp(0,lr,ray))/(LONG/(lon*(1+sum(.9*Q**i for i in range(1,SUITE))))); print('grossi en travers',round(ratio,2))
for i,o in enumerate(bas):
    d=o.data; n=len(d.vertices); x=np.empty(n*3); d.vertices.foreach_get('co',x); x=x.reshape(-1,3); g=np.empty(len(d.loops),np.int32); d.loops.foreach_get('vertex_index',g); w=np.empty(len(d.loops)*2,np.float32); d.uv_layers[0].data.foreach_get('uv',w); g=g.reshape(-1,3); w=w.reshape(-1,3,2)
    vent=np.clip(-x[:,1]/(np.linalg.norm(x[:,:2],axis=1)+1e-9),0,1); bouton=vent*np.clip((np.linalg.norm(x[:,:2],axis=1)/np.interp(x[:,2],lr,ray)-1.05)/.2,0,1)
    R_=np.linalg.norm(x[:,:2],axis=1); m_=np.interp(x[:,2],lr,ray); x[:,:2]*=(np.where(R_>m_,m_+(R_-m_)/ratio,R_)/(R_+1e-9))[:,None]  # les ventouses gardent leur forme
    if i: t=np.arctan2(x[:,1],x[:,0]); a=np.clip(x[:,2]/lon/.4,0,1); a=a*a*(3-2*a); x[:,:2]*=((1-a)*np.clip(FIN(np.pi-t)/DEBUT(t)*min(FIN_,1.),.7,1.35)+a)[:,None]  # la peau suit celle du morceau d'avant
    if i%2: x[:,0]*=-1; g=g[:,::-1]; w=w[:,::-1]
    x*=e; x[:,2]+=o0-.10*e*lon*(i>0); P.append(np.column_stack((x,vent,bouton))); F.append(g+b); UV.append(w); b+=n; o0=x[:,2].max(); e*=Q
P=np.vstack(P);F=np.vstack(F);UV=np.vstack(UV); L=P[:,2].max(); kz=LONG/L; kr=RAYON/(np.interp(0,lr,ray)); s=np.clip(P[:,2]/L,0,1); P[:,:2]*=(kr*(1-np.clip((s-.985)/.015,0,1)))[:,None]; P[:,2]*=kz; print('bras : longueur/rayon',round(L/ray[0],1),'étiré',round(kz,2),'grossi',round(kr,2),'triangles',len(F))
def armature():
    a=bpy.data.armatures.new('Tentacule'); o=bpy.data.objects.new('TentacleArmature',a); S.collection.objects.link(o); seul(o); bpy.ops.object.mode_set(mode='EDIT'); z=np.linspace(0,LONG,OS); av=None
    for i in range(OS): q=a.edit_bones.new(f'Tentacle{i+1}'); q.head=(0,0,z[i]); q.tail=(0,0,z[i]+(z[1]-z[0])*(1 if i<OS-1 else .2)); q.roll=0; q.parent=av; q.use_connect=False; av=q
    bpy.ops.object.mode_set(mode='OBJECT'); return o
def bouger(o,duree=6.,ips=30):
    """Vivante au repos : une houle lente descend le bras, le bout s'enroule et se déroule."""
    N=int(duree*ips); S.render.fps=ips; S.frame_start=0; S.frame_end=N; act=bpy.data.actions.new('Tentacle_Idle'); o.animation_data_create(); o.animation_data.action=act
    for t in range(0,N+1,6):
        w=2*math.pi*t/N
        for i,q in enumerate(o.pose.bones):
            s=i/(OS-1); q.rotation_mode='QUATERNION'; a=math.radians(2.+7.*s*s+ (1.5+6.*s)*math.sin(w-5.*s)+2.5*s*math.sin(2*w-7*s+1)); c=math.radians((1.+5.*s)*math.sin(w-4.*s+1.7)); M=o.data.bones[i].matrix_local.to_3x3(); from mathutils import Quaternion as Qn
            q.rotation_quaternion=(M.inverted()@(Qn((1,0,0),a if i else a*.3).to_matrix()@Qn((0,1,0),c if i else 0).to_matrix())@M).to_quaternion(); q.keyframe_insert('rotation_quaternion',frame=t)
[o.__setattr__('hide_render',True) for o in S.objects]; ar=armature(); bouger(ar)
for qui in QUI:
    if qui!=QUI[0]:
        for i,x in enumerate(im): haut.data.materials[i]=peau(f'{qui}{i}',x,moy=.24,**PEAUX[qui])
    haut.hide_render=False; alb=ecrire(cuire('DIFFUSE',f'couleur_{qui}',True),f'couleur_{qui}')
    mt=bpy.data.materials.new(f'peau_{qui}'); mt.use_nodes=True; nt=mt.node_tree; BS=nt.nodes['Principled BSDF']; tx=lambda i: (lambda n:(setattr(n,'image',i),n)[1])(nt.nodes.new('ShaderNodeTexImage')); nt.links.new(tx(alb).outputs[0],BS.inputs['Base Color']); sp=nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(tx(orm).outputs[0],sp.inputs[0]); nt.links.new(sp.outputs[1],BS.inputs['Roughness']); nt.links.new(sp.outputs[2],BS.inputs['Metallic']); nm=nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(tx(nor).outputs[0],nm.inputs['Color']); nt.links.new(nm.outputs[0],BS.inputs['Normal'])
    w=UV.copy(); w[...,1]=1-w[...,1]; o=maille('Tentacule',P[:,:3],F,w,[mt],np.zeros(len(F),np.int32)); l=o.data.uv_layers.new(name='VENTRE'); g=np.empty(len(o.data.loops),np.int32); o.data.loops.foreach_get('vertex_index',g); q=P[g][:,3:5].astype(np.float32).copy(); q[:,1]=1-q[:,1]; l.data.foreach_set('uv',q.ravel())
    k=np.clip(P[:,2]/LONG,0,1)*(OS-1); i0=np.minimum(k.astype(int),OS-2); fr=k-i0
    for i in range(OS): o.vertex_groups.new(name=f'Tentacle{i+1}')
    for j in range(len(P)): o.vertex_groups[int(i0[j])].add([j],float(1-fr[j]),'REPLACE'); o.vertex_groups[int(i0[j])+1].add([j],float(fr[j]),'REPLACE')
    o.parent=ar; md=o.modifiers.new('os','ARMATURE'); md.object=ar; seul(ar); o.select_set(True); S.frame_set(0)
    s_=D+f'bras_{qui}.glb'; bpy.ops.export_scene.gltf(filepath=s_,export_format='GLB',use_selection=True,export_image_format='JPEG',export_image_quality=90,export_animations=True,export_animation_mode='ACTIVE_ACTIONS',export_nla_strips_merged_animation_name='Tentacle_Idle',export_tangents=False,export_yup=True); print('PHOTO',s_,round(os.path.getsize(s_)/1e6,1),'Mo',flush=True); bpy.data.objects.remove(o)
