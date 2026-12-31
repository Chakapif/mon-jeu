# Version de loin du phare : allège le modèle, puis remet ses normales à l'endroit.
# blender -b --factory-startup --python phare_loin.py -- <modele.glb> <loin.glb> <triangles> <taille_image>
# Après l'allègement, quelques faces se retournent et les normales importées ne
# collent plus : on les efface, on retourne chaque face qui regarde à l'opposé de
# toutes les faces voisines du modèle d'origine, puis on lisse à 40°.
import bpy, bmesh, sys, math
from mathutils.kdtree import KDTree

a = sys.argv[sys.argv.index('--') + 1:]
src, dst, but, taille = a[0], a[1], int(a[2]), int(a[3])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
maillages = [o for o in bpy.context.scene.objects if o.type == 'MESH']

def faces_du_monde(o):
	m = o.matrix_world
	r = m.to_3x3().inverted().transposed()
	return [(m @ p.center, (r @ p.normal).normalized()) for p in o.data.polygons]

reference = []
for o in maillages:
	reference += faces_du_monde(o)
arbre = KDTree(len(reference))
for i, (c, _n) in enumerate(reference):
	arbre.insert(c, i)
arbre.balance()

total = 0
retournees = 0
for o in maillages:
	bpy.context.view_layer.objects.active = o
	o.select_set(True)
	t = sum(len(p.vertices) - 2 for p in o.data.polygons)
	d = o.modifiers.new('d', 'DECIMATE')
	d.ratio = min(1.0, but / t)
	d.use_collapse_triangulate = True
	bpy.ops.object.modifier_apply(modifier='d')
	if o.data.has_custom_normals:
		bpy.ops.mesh.customdata_custom_splitnormals_clear()
	m = o.matrix_world
	r = m.to_3x3().inverted().transposed()
	bm = bmesh.new()
	bm.from_mesh(o.data)
	a_retourner = []
	for f in bm.faces:
		c = m @ f.calc_center_median()
		n = (r @ f.normal).normalized()
		# Les murs fins ont deux faces dos à dos : on ne retourne que si
		# aucune face voisine du modèle ne regarde du même côté.
		meilleur = max(n.dot(reference[i][1]) for (_p, i, _d) in arbre.find_n(c, 8))
		if meilleur < -0.3:
			a_retourner.append(f)
	bmesh.ops.reverse_faces(bm, faces=a_retourner)
	retournees += len(a_retourner)
	bm.to_mesh(o.data)
	bm.free()
	o.data.update()
	bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
	o.select_set(False)
	total += sum(len(p.vertices) - 2 for p in o.data.polygons)
print('triangles', total, 'faces retournées', retournees)
for i in bpy.data.images:
	if i.size[0] > taille:
		i.scale(taille, taille)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_image_format='WEBP', export_image_quality=80, export_yup=True, export_apply=True)
