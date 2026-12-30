# preparer.py : un modèle de la banque, à l'échelle, posé au sol, allégé, pour le jeu.
#   blender -b --python outils/poseur/preparer.py -- <scene.gltf ou .glb ouvert> <sortie.glb> <échelle> [part gardée 1.0] [image 1024] [bloque] [haut_m]
# « bloque » : des formes simples, des nœuds « …-colonly » que Godot change en corps à l'import (rien à coder) :
#   boite  une boîte autour du modèle ; arche  deux piles et le haut, le passage libre ; rien (par défaut) : aucune.
# « haut_m » : la hauteur voulue ; l'échelle est alors calculée (l'échelle donnée ne sert plus).
# Une version de loin est écrite à côté, <sortie>_loin.glb : un dixième des triangles, images de 256, sans forme.
# Blender met à l'échelle, pose le bas du modèle à y = 0 et son milieu en x, z = 0, et fait prendre la lumière
# aux matières qui ne la prennent pas ; gltfpack (BANQUE/../outils/gltfpack, ou GLTFPACK) allège et réduit les images.
import bpy, sys, os, subprocess, mathutils
a = sys.argv[sys.argv.index('--') + 1:]
source, sortie, ECHELLE = a[0], a[1], float(a[2])
PART = float(a[3]) if len(a) > 3 else 1.0
IMAGE = int(a[4]) if len(a) > 4 else 1024
BLOQUE = a[5] if len(a) > 5 else 'rien'
HAUT = float(a[6]) if len(a) > 6 else 0.0

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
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
nom = os.path.splitext(os.path.basename(sortie))[0]
o.name = o.data.name = nom.capitalize()
if HAUT > 0.0:
    zs = [v.co.z for v in o.data.vertices]
    ECHELLE = HAUT / (max(zs) - min(zs))
for v in o.data.vertices:
    v.co *= ECHELLE
xs = [v.co.x for v in o.data.vertices]; ys = [v.co.y for v in o.data.vertices]; zs = [v.co.z for v in o.data.vertices]
decale = mathutils.Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs)))
for v in o.data.vertices:
    v.co -= decale
for m in o.data.materials:
    if m and m.use_nodes:
        for n in list(m.node_tree.nodes):
            if n.type == 'BSDF_PRINCIPLED':
                break
        else:
            print('matière sans lumière :', m.name)
xs = [v.co.x for v in o.data.vertices]; ys = [v.co.y for v in o.data.vertices]; zs = [v.co.z for v in o.data.vertices]
def boite(nom, x0, x1, y0, y1, z0, z1):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    b = bpy.context.object; b.name = nom + '-colonly'; b.data.name = nom
    b.scale = (x1 - x0, y1 - y0, z1 - z0); bpy.ops.object.transform_apply(scale=True)
    print('FORME', b.name, [round(c, 2) for c in (x1 - x0, y1 - y0, z1 - z0)])
H = max(zs)
if BLOQUE == 'boite':
    boite('Bloque', min(xs), max(xs), min(ys), max(ys), 0.0, H)
elif BLOQUE == 'arche':
    # Le long de l'axe le plus long : les piles sont là où il y a de la pierre à mi-hauteur.
    long = 0 if max(xs) - min(xs) > max(ys) - min(ys) else 1
    bas = sorted(v.co[long] for v in o.data.vertices if v.co.z < 0.4 * H)
    trou = max(range(len(bas) - 1), key=lambda i: bas[i + 1] - bas[i])
    g, d = bas[trou], bas[trou + 1]
    voute = min(v.co.z for v in o.data.vertices if abs(v.co[long] - (g + d) / 2) < 0.05 * (d - g) and v.co.z > 0.3 * H)
    autre = (min(xs), max(xs)) if long == 1 else (min(ys), max(ys))
    def pan(nom, a0, a1, z0, z1):
        if long == 0:
            boite(nom, a0, a1, autre[0], autre[1], z0, z1)
        else:
            boite(nom, autre[0], autre[1], a0, a1, z0, z1)
    lo = (min(xs), max(xs)) if long == 0 else (min(ys), max(ys))
    pan('PileGauche', lo[0], g, 0.0, voute)
    pan('PileDroite', d, lo[1], 0.0, voute)
    pan('Haut', lo[0], lo[1], voute, H)
    print('PASSAGE %.2f m de large, %.2f m de haut' % (d - g, voute))
triangles = sum(len(p.vertices) - 2 for p in o.data.polygons)
plein = sortie + '.plein.glb'
bpy.ops.export_scene.gltf(filepath=plein, export_format='GLB', export_animations=False, export_normals=True)
for x in [x for x in bpy.data.objects if x.name.endswith('-colonly')]:
    bpy.data.objects.remove(x)
loin = plein.replace('.plein.glb', '.loin.glb')
bpy.ops.export_scene.gltf(filepath=loin, export_format='GLB', export_animations=False, export_normals=True)
G = os.environ.get('GLTFPACK', os.path.join(os.environ.get('BANQUE', '.'), '..', 'outils', 'gltfpack', 'gltfpack'))
c = [G, '-i', plein, '-o', sortie, '-noq', '-kn', '-tw', '-tl', str(IMAGE)] + (['-si', str(PART)] if PART < 1.0 else [])
r = subprocess.run(c, capture_output=True, text=True); print(r.stdout[-400:], r.stderr[-400:]); os.remove(plein)
sortie_loin = sortie[:-4] + '_loin.glb'
r = subprocess.run([G, '-i', loin, '-o', sortie_loin, '-noq', '-tw', '-tl', '256', '-si', str(PART * 0.1)], capture_output=True, text=True)
print(r.stdout[-400:], r.stderr[-400:]); os.remove(loin)
print('RENDU %s : %d triangles avant gltfpack (part %.2f), échelle %g, image %d, taille %.2f x %.2f x %.2f m, %.1f Mo' % (
    sortie, triangles, PART, ECHELLE, IMAGE, max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs), os.path.getsize(sortie) / 1e6))
