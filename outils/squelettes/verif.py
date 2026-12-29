# verif.py modele clip:image[:tete] ... : relit un .glb exporté et le photographie en petit
import os,sys; ICI=os.path.dirname(os.path.abspath(sys.argv[0])); JEU=os.path.abspath(ICI+'/../..')+'/'; ATELIER=os.path.join(os.environ.get('ATELIER') or os.path.expanduser('~/.cache/mon-jeu-tests/squelettes-realistes'),'')
exec(open(ICI+'/monter.py').read())
from PIL import Image,ImageDraw
A=sys.argv[1:]; m=A[0]; vider(); bpy.context.scene.render.fps=30; bpy.ops.import_scene.gltf(filepath=R_+f'sorties/{m}.glb'); a=next(o for o in bpy.data.objects if o.type=='ARMATURE'); O=[o for o in bpy.data.objects if o.type=='MESH' and not o.name.startswith('Icosphere')]
for o in bpy.data.objects:
    if o.name.startswith('Icosphere'): o.hide_render=True
decor(); L=[]; print('OBJETS',[o.name for o in O],'ACTIONS',[x.name for x in bpy.data.actions],flush=True)
for t in list(a.animation_data.nla_tracks): a.animation_data.nla_tracks.remove(t)
for i,q in enumerate(A[1:]):
    c,f,*v=q.split(':'); act=next(x for x in bpy.data.actions if x.name==c or x.name.startswith(c+'_Rig')); a.animation_data.action=act
    if act.slots: a.animation_data.action_slot=act.slots[0]
    r=act.frame_range; bpy.context.scene.frame_set(int(r[0]+(r[1]-r[0])*float(f))); bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get(); P=np.concatenate([np.array([o.matrix_world@x.co for x in o.evaluated_get(dg).data.vertices]) for o in O]); h=max(o.dimensions.z for o in O) if 0 else 2.4
    print('CLIP',c,'image',f,'min',P.min(0).round(2),'max',P.max(0).round(2),flush=True); ce=(P.min(0)+P.max(0))/2; T=max(np.ptp(P[:,2]),np.ptp(P[:,0])*1.2); photo(f'v_{i}',(ce[0],ce[1],ce[2]) if not v else tuple(np.mean([np.array(y.matrix_world@x.co) for y in [o.evaluated_get(dg) for o in O if o.name.startswith('Eyes')] for x in y.data.vertices],0)),T*2.6 if not v else 2.2,20,haut=.08,taille=(200,250)); L.append((q,Image.open(R_+f'rendus/v_{i}.png').convert('RGB')))
n=min(7,len(L)); im=Image.new('RGB',(200*n,250*((len(L)+n-1)//n)))
for i,(q,x) in enumerate(L): ImageDraw.Draw(x).text((4,4),q,fill='yellow'); im.paste(x,(i%n*200,i//n*250))
im.save(R_+f'brouillons/v_{m}.png'); print('VERIF FINIE',flush=True)
