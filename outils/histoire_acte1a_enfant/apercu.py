# apercu.py -- modele.glb sortie_prefixe : rend chaque geste à mi-course (Blender workbench, sans carte graphique).
import bpy,sys,math
A=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=A[0])
arm=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
sc=bpy.context.scene; sc.render.engine='BLENDER_WORKBENCH'; sc.render.resolution_x=400; sc.render.resolution_y=500
sc.display.shading.light='STUDIO'; sc.display.shading.color_type='TEXTURE'
cam=bpy.data.objects.new('cam',bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera=cam
for ang in (25,):
    a=math.radians(ang); cam.location=(3.2*math.sin(a),-3.2*math.cos(a),0.9); cam.rotation_euler=(math.radians(85),0,a)
for act in bpy.data.actions:
    arm.animation_data_create(); arm.animation_data.action=act
    f0,f1=act.frame_range; sc.frame_set(int((f0+f1)/2))
    sc.render.filepath=f"{A[1]}-{act.name}.png"; bpy.ops.render.render(write_still=True); print('APERCU',act.name,sc.render.filepath)
