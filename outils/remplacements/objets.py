# objets.py (Blender) modeles.json famille sortie_dossier : les remplaçants d'objets peints (tonneau, caisse…), pris d'un modèle
# Poly Haven, avec leurs images. Chaque modèle : « source » (glTF), « copies » (décalage x, y, z en m du modèle d'origine et
# cap en degrés, pour en empiler plusieurs), « triangles » au plus par copie, et la boîte de l'ancien (« min », « max »,
# repère du jeu) que le remplaçant remplit, sans s'étirer de plus de « etirement_max » d'un axe à l'autre. « piece » : ne garder
# que cette maille, avec « uv » (son carré sur la planche d'images) et « images » (ce carré, recadré par recadre.py).
# « couche », « pivote » : la tourner d'abord de tant de degrés autour de x, de z ; « une_matiere » : toutes ses pièces sous la première ; « cote_images » : réduire les images à ce côté ; « format_images » : AUTO garde le PNG (une vitre et sa transparence).
# blender -b -P objets.py -- modeles.json marchands sortie
import bpy, json, math, os, sys
import numpy as np
a = sys.argv[sys.argv.index('--') + 1:]
LISTE = json.load(open(a[0]))[a[1]]; SORTIE = a[2]
os.makedirs(SORTIE, exist_ok=True)

def faire(nom, r):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.expandvars(r['source']), merge_vertices=True)
    if 'piece' in r:  # une seule pièce d'un modèle qui en a plusieurs sur une planche d'images
        for p in [p for p in bpy.data.objects if p.type == 'MESH' and p.name != r['piece']]:
            bpy.data.objects.remove(p)
        u0, v0, u1, v1 = r['uv']  # son carré sur la planche, en UV de Blender ; « images » : ce carré, recadré par recadre.py
        for d in bpy.data.objects[r['piece']].data.uv_layers.active.data:
            d.uv = ((d.uv[0] - u0) / (u1 - u0), (d.uv[1] - v0) / (v1 - v0))
        for m in bpy.data.materials:
            for n in (m.node_tree.nodes if m.node_tree else []):
                if n.type == 'TEX_IMAGE' and n.image:
                    for fichier in (os.path.basename(n.image.filepath), n.image.name):
                        nouveau = os.path.join(os.path.expandvars(r['images']), fichier)
                        if fichier and os.path.isfile(nouveau):
                            espace = n.image.colorspace_settings.name
                            n.image = bpy.data.images.load(nouveau); n.image.colorspace_settings.name = espace
                            break
    parts = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')  # les nœuds au-dessus (le glTF de Sketchfab est tourné)
    bpy.context.view_layer.objects.active = parts[0]; bpy.ops.object.join(); o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if 'couche' in r or 'pivote' in r:  # degrés autour de x (couche) et de z du jeu (pivote, l'axe -y de Blender), avant tout
        o.rotation_mode = 'XYZ'; o.rotation_euler = (math.radians(r.get('couche', 0)), math.radians(-r.get('pivote', 0)), 0)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    if r.get('une_matiere'):  # des pièces aux mêmes images : une seule matière, un seul appel de dessin
        for p in o.data.polygons: p.material_index = 0
        while len(o.data.materials) > 1: o.data.materials.pop()
    n0 = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if r['triangles'] < n0:
        m = o.modifiers.new('plan', 'DECIMATE'); m.decimate_type = 'DISSOLVE'; m.angle_limit = math.radians(r.get('plat_deg', 2))
        m.delimit = {'UV'}
        m = o.modifiers.new('d', 'DECIMATE'); m.ratio = 1.0
        bpy.ops.object.modifier_apply(modifier='plan')
        n1 = sum(len(p.vertices) - 2 for p in o.data.polygons)
        m.ratio = min(1.0, r['triangles'] / max(n1, 1)); m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier='d')
    copies = [o]
    for i, (x, y, z, cap) in enumerate(r.get('copies', [[0, 0, 0, 0]])):
        c = o if i == 0 else o.copy()
        if i: c.data = o.data; bpy.context.collection.objects.link(c)
        c.rotation_mode = 'XYZ'; c.location = (x, -z, y); c.rotation_euler = (0, 0, math.radians(cap))  # repère de Blender : z en haut
        if i: copies.append(c)
    bpy.ops.object.select_all(action='DESELECT')
    for c in copies: c.select_set(True)
    bpy.context.view_layer.objects.active = o
    for c in copies[1:]: c.data = c.data.copy()
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(copies) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    co = np.array([v.co[:] for v in o.data.vertices]); co = np.c_[co[:, 0], co[:, 2], -co[:, 1]]  # repère du jeu
    cmi, cma = np.array(r['min']), np.array(r['max']); mi, ma = co.min(0), co.max(0)
    k = (cma - cmi) / (ma - mi); g = np.exp(np.log(k).mean()); m = r.get('etirement_max', 1.2)
    k = np.clip(k, g / m ** .5, g * m ** .5)
    for v in o.data.vertices:  # repère de Blender : x, y = -z du jeu, z = y du jeu
        x, y, z = v.co; p = np.array([x, z, -y]); c = (mi + ma) / 2
        q = (p - np.array([c[0], mi[1], c[2]])) * k + np.array([(cmi[0] + cma[0]) / 2, cmi[1], (cmi[2] + cma[2]) / 2])
        v.co = (q[0], -q[2], q[1])
    o.name = nom; o.data.name = nom
    for mat in o.data.materials:
        if mat: mat.name = nom
    tri = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if 'cote_images' in r:  # un petit objet n'a pas besoin d'images de 1 024
        for i in bpy.data.images:
            if i.size[0] > r['cote_images']: i.scale(r['cote_images'], r['cote_images'])
    bpy.ops.export_scene.gltf(filepath=os.path.join(SORTIE, nom + '.glb'), export_format='GLB', use_selection=False,
        export_image_format=r.get('format_images', 'JPEG'), export_jpeg_quality=88, export_yup=True, export_apply=True, export_animations=False)
    q = np.array([v.co[:] for v in o.data.vertices]); q = np.c_[q[:, 0], q[:, 2], -q[:, 1]]
    print('REMPLACANT', nom, 'triangles', n0, '->', tri, 'boîte', q.min(0).round(3), q.max(0).round(3), 'ancienne', cmi, cma, flush=True)

for nom, r in LISTE.items():
    if not nom.startswith('_'): faire(nom, r)
