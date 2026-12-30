# scierie.py : la scierie de Trenta (fotogram, CC-BY 4.0), allégée pour la carte d'essai.
#   blender -b --python outils/poseur/scierie.py -- <dossier où scene.gltf est ouvert> <sortie.glb> [part gardée 0.2] [image 2048]
# Blender coupe le bas et refait la matière ; gltfpack (outils/gltfpack) allège sans déchirer les images
# (le « Decimate » de Blender les étire sur ce scan). Environ 49 000 triangles au bout.
# Le plancher de la scierie est à y = 0 ; ce qui descend plus bas que BAS est coupé (sous la terre).
# La matière du scan ne prend pas la lumière (KHR_materials_unlit) : elle devient une matière ordinaire.
import bpy, bmesh, sys, os, subprocess
a = sys.argv[sys.argv.index('--') + 1:]
dossier, sortie = a[0], a[1]
PART = float(a[2]) if len(a) > 2 else 0.2
IMAGE = int(a[3]) if len(a) > 3 else 2048
BAS = -2.5  # m sous le plancher

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(dossier, 'scene.gltf'))
mailles = [o for o in bpy.data.objects if o.type == 'MESH']
for o in mailles:
    o.select_set(True)
bpy.context.view_layer.objects.active = mailles[0]
bpy.ops.object.join()
o = bpy.context.view_layer.objects.active
bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for vide in [x for x in bpy.data.objects if x.type != 'MESH']:
    bpy.data.objects.remove(vide)
o.name = o.data.name = 'Scierie'

b = bmesh.new(); b.from_mesh(o.data)
bmesh.ops.delete(b, geom=[v for v in b.verts if v.co.z < BAS], context='VERTS')
bmesh.ops.remove_doubles(b, verts=b.verts, dist=0.0005)
b.to_mesh(o.data); b.free()
avant = sum(len(p.vertices) - 2 for p in o.data.polygons)

# La couleur, réduite ; une matière qui prend la lumière, mate.
img = next(i for i in bpy.data.images if i.size[0] > 0)
img.scale(IMAGE, IMAGE)
m = bpy.data.materials.new('scierie'); m.use_nodes = True
n = m.node_tree.nodes; bsdf = n['Principled BSDF']
t = n.new('ShaderNodeTexImage'); t.image = img
m.node_tree.links.new(t.outputs['Color'], bsdf.inputs['Base Color'])
bsdf.inputs['Roughness'].default_value = 0.95; bsdf.inputs['Metallic'].default_value = 0.0
o.data.materials.clear(); o.data.materials.append(m)

plein = sortie + '.plein.glb'
bpy.ops.export_scene.gltf(filepath=plein, export_format='GLB', export_image_format='WEBP',
    export_image_quality=82, use_selection=False, export_animations=False, export_normals=True)
GLTFPACK = os.path.join(os.environ.get('BANQUE', '.'), '..', 'outils', 'gltfpack', 'gltfpack')
GLTFPACK = os.environ.get('GLTFPACK', GLTFPACK)
r = subprocess.run([GLTFPACK, '-i', plein, '-o', sortie, '-noq', '-kn', '-tw', '-tl', str(IMAGE), '-si', str(PART)], capture_output=True, text=True)
print(r.stdout[-400:], r.stderr[-400:]); os.remove(plein)
x = [v.co.x for v in o.data.vertices]; y = [v.co.y for v in o.data.vertices]; z = [v.co.z for v in o.data.vertices]
print('RENDU %s : %d triangles avant gltfpack (part %.2f), image %d, boite x %.1f..%.1f  y %.1f..%.1f  haut %.1f..%.1f, %.1f Mo' % (
    sortie, avant, PART, IMAGE, min(x), max(x), min(y), max(y), min(z), max(z), os.path.getsize(sortie) / 1e6))
