"""alleger_blender.py : dans Blender, allège un modèle et le photographie avant et après, sous la même lumière.
  blender -b --factory-startup -P alleger_blender.py -- <source.gltf> <sortie.gltf> <triangles au plus> <dossier des photos> [rotation en degrés] [échantillons] [version de loin.gltf]
Le modèle sort posé au sol, centré, entrée vers l'avant de Godot (+Z). Sa taille reste celle de l'auteur : la carte la règle.
On soude avant d'alléger (sinon des fentes s'ouvrent). Aucune forme n'est touchée si le modèle est déjà assez léger."""
import bpy, json, math, os, sys, time
from mathutils import Matrix, Vector

source, sortie, limite, photos = sys.argv[sys.argv.index('--') + 1:][:4]
reste = sys.argv[sys.argv.index('--') + 5:]
tour, echantillons = float(reste[0]) if reste else 0.0, int(reste[1]) if len(reste) > 1 else 24
loin = reste[2] if len(reste) > 2 else ''
limite = int(limite)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source, merge_vertices=True)
scene = bpy.context.scene
mailles = [o for o in scene.objects if o.type == 'MESH']
if not mailles:
    sys.exit('aucune maille')

# Une seule transformation par maille, les objets vides partent.
for o in mailles:
    o.data = o.data.copy()
    m = o.matrix_world.copy()
    o.parent = None
    o.data.transform(Matrix.Rotation(math.radians(tour), 4, 'Z') @ m)
    o.matrix_world = Matrix.Identity(4)
    o.modifiers.clear()
for o in [o for o in scene.objects if o.type != 'MESH']:
    bpy.data.objects.remove(o)


def triangles():
    return sum(len(p.vertices) - 2 for o in mailles for p in o.data.polygons)


def bords_ouverts():
    n = 0
    for o in mailles:
        vus = {}
        for p in o.data.polygons:
            for a in p.edge_keys:
                vus[a] = vus.get(a, 0) + 1
        n += sum(1 for v in vus.values() if v == 1)
    return n


points = [v.co for o in mailles for v in o.data.vertices]
bas = Vector(min(p[i] for p in points) for i in range(3))
haut = Vector(max(p[i] for p in points) for i in range(3))
pied = Vector(((bas.x + haut.x) / 2, (bas.y + haut.y) / 2, bas.z))
for o in mailles:
    o.data.transform(Matrix.Translation(-pied))
taille = haut - bas

# --- Les photos : mêmes vues, même lumière, avant et après
monde = bpy.data.worlds.new('monde'); scene.world = monde; monde.use_nodes = True
monde.node_tree.nodes['Background'].inputs[0].default_value = (0.55, 0.62, 0.72, 1)
monde.node_tree.nodes['Background'].inputs[1].default_value = 0.7
soleil = bpy.data.objects.new('soleil', bpy.data.lights.new('soleil', 'SUN')); scene.collection.objects.link(soleil)
soleil.data.energy = 3.5; soleil.rotation_euler = (math.radians(50), 0, math.radians(35))
camera = bpy.data.objects.new('camera', bpy.data.cameras.new('camera')); scene.collection.objects.link(camera)
scene.camera = camera; camera.data.angle = math.radians(40); camera.data.clip_end = 1e5
scene.render.engine = 'CYCLES'; scene.cycles.samples = echantillons; scene.cycles.device = 'CPU'
scene.cycles.use_denoising = True; scene.render.threads_mode = 'FIXED'; scene.render.threads = int(os.environ.get('FILS', '4'))
scene.render.resolution_x, scene.render.resolution_y = 900, 675
scene.render.image_settings.file_format = 'JPEG'
VUES = {'face': (0, 12, 1.0), 'droite': (90, 12, 1.0), 'dos': (180, 12, 1.0), 'gauche': (270, 12, 1.0), 'pres': (25, 8, 0.45)}


def photographier(quand, lesquelles):
    rayon = taille.length / 2
    for nom in lesquelles:
        autour, plonge, part = VUES[nom]
        a, e = math.radians(autour), math.radians(plonge)
        cible = Vector((0, 0, taille.z * 0.5))
        d = rayon / math.sin(math.radians(17)) * part
        camera.location = cible + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * d
        camera.data.clip_start = d / 1000
        camera.rotation_euler = (cible - camera.location).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = os.path.join(photos, f'{quand}-{nom}.jpg')
        bpy.ops.render.render(write_still=True)


os.makedirs(photos, exist_ok=True)
debut = time.time()
avant = {'triangles': triangles(), 'bords': bords_ouverts()}
photographier('avant', ['face', 'pres'])
if avant['triangles'] > limite:
    part = limite / avant['triangles']
    for o in mailles:
        bpy.context.view_layer.objects.active = o
        m = o.modifiers.new('alleger', 'DECIMATE'); m.ratio = part; m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
apres = {'triangles': triangles(), 'bords': bords_ouverts()}
photographier('apres', ['face', 'pres', 'droite', 'dos', 'gauche'])
for o in (soleil, camera):
    bpy.data.objects.remove(o)


def ecrire(ou):
    os.makedirs(os.path.dirname(ou), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=ou, export_format='GLTF_SEPARATE', export_animations=False, export_yup=True,
                              export_cameras=False, export_lights=False)


ecrire(sortie)
# De loin, la carte montre tous les bâtiments à la fois : une forme très simple de chacun.
LOIN = 8000
if loin and apres['triangles'] > LOIN * 2:
    for o in mailles:
        bpy.context.view_layer.objects.active = o
        m = o.modifiers.new('loin', 'DECIMATE'); m.ratio = LOIN / apres['triangles']
        bpy.ops.object.modifier_apply(modifier=m.name)
    ecrire(loin)
bilan = {'avant': avant, 'apres': apres, 'taille_auteur': [round(v, 3) for v in (taille.x, taille.z, taille.y)],
         'mailles': len(mailles), 'matieres': len({m.name for o in mailles for m in o.data.materials if m}),
         'images': [[i.name, *i.size] for i in bpy.data.images if i.size[0]], 'secondes': round(time.time() - debut)}
with open(os.path.join(photos, 'bilan.json'), 'w', encoding='utf-8') as f:
    json.dump(bilan, f, ensure_ascii=False, indent=1)
print('BILAN', json.dumps(bilan, ensure_ascii=False))
