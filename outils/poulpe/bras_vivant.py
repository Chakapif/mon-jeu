# bras_vivant.py : le bras du vieux poulpe, moins régulier, avec huit gestes de repos (Idle_0 à Idle_7) : les courbes de l'image choisie, en mouvement lent.
import sys; sys.argv=sys.argv[:1]; from monstre import *
from mathutils import Quaternion as Qn
scene(64,64,4); S=bpy.context.scene; bpy.ops.import_scene.gltf(filepath=B+'bras/bras_poulpe.glb'); o=[x for x in bpy.data.objects if x.type=='MESH' and len(x.data.vertices)>1000][0]; ar=[x for x in bpy.data.objects if x.type=='ARMATURE'][0]; me=o.data; n=len(me.vertices)
v=np.empty(n*3,np.float32); me.vertices.foreach_get('co',v); v=v.reshape(-1,3).astype(float); k=np.empty(len(me.loops),np.int32); me.loops.foreach_get('vertex_index',k); w=np.empty(len(me.loops)*2,np.float32); me.uv_layers[1].data.foreach_get('uv',w); w=w.reshape(-1,2); bou=np.zeros(n); bou[k]=1-w[:,1]; print('bras',v.min(0).round(2),v.max(0).round(2),'ventouses',(bou>.3).sum(),[l.name for l in me.uv_layers])
axe=int(np.ptp(v,axis=0).argmax()); assert axe==2,axe
from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
_,m=np.unique(np.round(v,3),axis=0,return_inverse=True); m=m.ravel(); f=m[k].reshape(-1,3); h=np.zeros(m.max()+1); np.maximum.at(h,m,bou); bon=(h[f]>.25).all(1); g=f[bon]; e=np.vstack((g[:,:2],g[:,1:])); N=len(h); lab=connected_components(coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(N,N)),directed=False)[1][m]
rng=np.random.default_rng(8); c=0
for l in np.unique(lab[bou>.25]):
    i=np.flatnonzero(lab==l)
    if len(i)<6: continue
    q=v[i].mean(0); r=rng.uniform(.55,1.35); base=np.array([q[0],q[1],0])*.82+np.array([0,0,q[2]]); p=np.clip(bou[i]/.6,0,1)[:,None]; v[i]+=((v[i]-base)*(r-1)+np.array([rng.normal()*.05,0,rng.normal()*.06])*(1-q[2]/22))*p; c+=1
print('ventouses reprises',c); z=v[:,2]; s=np.clip(z/20,0,1); b=1+.10*np.sin(z*1.9+.7)*np.sin(z*.83)+.06*np.sin(z*4.3+1.1); v[:,:2]*=(1+(b-1)*np.clip(z/1.5,0,1))[:,None]; me.vertices.foreach_set('co',v.astype(np.float32).ravel()); me.update()
ar.animation_data_clear(); [bpy.data.actions.remove(a) for a in list(bpy.data.actions)]
C=[((-1.5,5.8),(.9,-1.2)),((-.8,3.6),(.3,2.)),((-.5,-4.2),(.6,1.2)),((-1.2,5.),(-.2,-1.6)),((-.7,4.2),(.5,1.)),((-1.5,-3.8),(-.5,1.4)),((-.9,4.),(-.6,-1.2)),((-1.9,5.6),(-.9,1.8))]
noms=sorted(ar.data.bones.keys(),key=lambda x:int(''.join(ch for ch in x if ch.isdigit()) or 0)); OS=len(noms); IPS=30; S.render.fps=IPS; ar.animation_data_create()
for j,((o0,o1),(c0,c1)) in enumerate(C):
    duree=[9.,11.,10.,12.,9.5,11.5,10.5,12.5][j]; T_=int(duree*IPS); act=bpy.data.actions.new(f'Idle_{j}'); ar.animation_data.action=act; ph=j*2.4
    for t in list(range(0,T_,15))+[T_]:
        w=2*math.pi*t/T_
        for i,nom in enumerate(noms):
            q=ar.pose.bones[nom]; s=i/(OS-1); a=o0*(1-s)+o1*s*s*1.6+.9*math.sin(w-4.5*s+ph)*(.25+s)+.5*s*math.sin(2*w-7*s+ph); d=c0*(1-s)+c1*s**1.5*1.4+1.1*math.sin(w-3.6*s+ph+1.7)*(.2+s); a,d=(a/OS,d/OS) if i else (0,0); M=ar.data.bones[nom].matrix_local.to_3x3(); q.rotation_mode='QUATERNION'; q.rotation_quaternion=(M.inverted()@(Qn((1,0,0),a)@Qn((0,1,0),-d)).to_matrix()@M).to_quaternion(); q.keyframe_insert('rotation_quaternion',frame=t)
    ar.animation_data.action=None; tr=ar.animation_data.nla_tracks.new(); tr.name=f'Idle_{j}'; st=tr.strips.new(f'Idle_{j}',0,act); (st.action_slot is None) and setattr(st,'action_slot',act.slots[0])
for q in ar.pose.bones: q.rotation_quaternion=(1,0,0,0)
bpy.ops.object.select_all(action='DESELECT'); ar.select_set(True); o.select_set(True); s_=B+'bras/bras_vivant.glb'; bpy.ops.export_scene.gltf(filepath=s_,export_format='GLB',use_selection=True,export_image_format='AUTO',export_animations=True,export_animation_mode='NLA_TRACKS',export_tangents=False,export_yup=True); print('PHOTO',s_,round(os.path.getsize(s_)/1e6,1),'Mo',flush=True)
