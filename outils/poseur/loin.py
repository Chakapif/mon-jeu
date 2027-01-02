# loin.py : la version de loin d'un modèle scanné, quelques milliers de triangles.
#   blender -b --python outils/poseur/loin.py -- <modele.glb> <modele_loin.glb> [triangles 5000] [image 512] [soudure 0.01 m]
# Le modèle est allégé par Blender (« Decimate »), déplié à neuf, puis sa couleur est recuite depuis
# le modèle de près (Cycles, « selected to active ») : les images ne s'étirent pas, comme elles le font
# quand on allège un scan en gardant ses anciennes coutures. Le nœud garde le nom du modèle, « _loin » en plus.
import bpy, sys, os
a = sys.argv[sys.argv.index('--') + 1:]
source, sortie = a[0], a[1]
TRIANGLES = int(a[2]) if len(a) > 2 else 5000
IMAGE = int(a[3]) if len(a) > 3 else 512
SOUDURE_M = float(a[4]) if len(a) > 4 else 0.01

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
haut = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = haut
bpy.ops.object.select_all(action='DESELECT'); haut.select_set(True)
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
avant = sum(len(p.vertices) - 2 for p in haut.data.polygons)

bas = haut.copy(); bas.data = haut.data.copy(); bpy.context.collection.objects.link(bas)
bas.name = bas.data.name = haut.name + '_loin'
bpy.context.view_layer.objects.active = bas
bpy.ops.object.select_all(action='DESELECT'); bas.select_set(True)
# Les coutures des images coupent le scan en mille îlots : soudés d'abord, sinon il part en éclats.
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.mesh.remove_doubles(threshold=SOUDURE_M)
bpy.ops.mesh.delete_loose()
bpy.ops.object.mode_set(mode='OBJECT')
mod = bas.modifiers.new('allege', 'DECIMATE'); mod.ratio = min(1.0, TRIANGLES / avant); mod.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier=mod.name)
while bas.data.uv_layers:
    bas.data.uv_layers.remove(bas.data.uv_layers[0])
bas.data.uv_layers.new(name='UVMap')
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004)
bpy.ops.object.mode_set(mode='OBJECT')

image = bpy.data.images.new(bas.name, IMAGE, IMAGE)
m = bpy.data.materials.new(bas.name); m.use_nodes = True
n = m.node_tree.nodes; bsdf = n['Principled BSDF']
t = n.new('ShaderNodeTexImage'); t.image = image  # relié après la cuisson : il ne se lit pas lui-même
bsdf.inputs['Roughness'].default_value = 0.95; bsdf.inputs['Metallic'].default_value = 0.0
bas.data.materials.clear(); bas.data.materials.append(m)
n.active = t

sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 4
sc.render.bake.use_pass_direct = False; sc.render.bake.use_pass_indirect = False; sc.render.bake.use_pass_color = True
sc.render.bake.use_selected_to_active = True; sc.render.bake.cage_extrusion = 0.15; sc.render.bake.max_ray_distance = 0.8
sc.render.bake.margin = 4
bpy.ops.object.select_all(action='DESELECT'); haut.select_set(True); bas.select_set(True)
bpy.context.view_layer.objects.active = bas
bpy.ops.object.bake(type='DIFFUSE')
image.pack()
m.node_tree.links.new(t.outputs['Color'], bsdf.inputs['Base Color'])

bpy.data.objects.remove(haut)
bpy.ops.export_scene.gltf(filepath=sortie, export_format='GLB', export_image_format='WEBP',
    export_image_quality=82, use_selection=False, export_animations=False, export_normals=True)
apres = sum(len(p.vertices) - 2 for p in bas.data.polygons)
print('LOIN %s : %d triangles (de %d), image %d, %.2f Mo' % (sortie, apres, avant, IMAGE, os.path.getsize(sortie) / 1e6))
