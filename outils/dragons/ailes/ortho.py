"""Vues orthographiques (dessus, côté, face, dos) d'un modèle, pour relever des repères au quadrillage.

    [SEUL=objet] [GRIS=1] [CENTRE=x,y,z] python3 ortho.py <modele|x.blend> <sortie_prefixe> [largeur]
"""
import bpy, sys, math, mathutils
src, out = sys.argv[1], sys.argv[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
if src.endswith('.blend'): bpy.ops.wm.open_mainfile(filepath=src)
else: bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'; sc.display.shading.light = 'STUDIO'; sc.display.shading.color_type = 'TEXTURE'
import os
SEUL=os.environ.get('SEUL')
if SEUL:
    for o in sc.objects: o.hide_render = (o.type=='MESH' and o.name!=SEUL)
    sc.display.shading.color_type = 'SINGLE' if os.environ.get('GRIS') else 'TEXTURE'
    sc.display.shading.single_color = (0.6,0.6,0.62)
sc.render.resolution_x = 1000; sc.render.resolution_y = 1000
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = float(sys.argv[3]) if len(sys.argv) > 3 else 1.1
CX,CY,CZ=[float(x) for x in os.environ.get("CENTRE","0,0,0").split(",")]
cam.data.clip_end = 100
for nom, loc, rot in [("dessus", (0,0,10), (0,0,0)), ("cote", (0,-10,0), (math.pi/2,0,0)), ("face", (10,0,0), (math.pi/2,0,math.pi/2)), ("dos", (-10,0,0), (math.pi/2,0,-math.pi/2))]:
    cam.location = (loc[0]+CX,loc[1]+CY,loc[2]+CZ); cam.rotation_euler = rot
    sc.render.filepath = f"{out}_{nom}.png"; bpy.ops.render.render(write_still=True)
