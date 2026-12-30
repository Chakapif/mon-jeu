"""Vues d'un modèle : face, profil, trois-quarts, tête de près. Arguments après -- :
   modele.glb sortie_prefixe [action] [image] [longueur_cible_m]"""
import bpy, sys, math, mathutils
argv = sys.argv[sys.argv.index("--")+1:]
src, pre = argv[0], argv[1]
action = argv[2] if len(argv) > 2 else ""
frame = float(argv[3]) if len(argv) > 3 else 0
cible = float(argv[4]) if len(argv) > 4 else 17.0
if src.endswith(".blend"):
    bpy.ops.wm.open_mainfile(filepath=src)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
for o in bpy.data.objects:
    if o.type == 'ARMATURE' and action:
        acts = [a for a in bpy.data.actions if action.lower() in a.name.lower()]
        if acts:
            o.animation_data_create(); o.animation_data.action = acts[0]
            if hasattr(o.animation_data, "action_slot") and acts[0].slots:
                o.animation_data.action_slot = acts[0].slots[0]
if action == "REPOS":
    for o in bpy.data.objects:
        if o.animation_data: o.animation_data.action = None
        if o.type=='ARMATURE':
            for pb in o.pose.bones: pb.matrix_basis.identity()
        if o.type=='MESH' and o.data.shape_keys:
            if o.data.shape_keys.animation_data: o.data.shape_keys.animation_data.action=None
            for kb in o.data.shape_keys.key_blocks: kb.value = 0
sc.frame_set(int(frame))
# racine pour l'échelle
racine = bpy.data.objects.new("RACINE", None); sc.collection.objects.link(racine)
for o in list(bpy.data.objects):
    if o.parent is None and o is not racine: o.parent = racine
dg = bpy.context.evaluated_depsgraph_get()
def bornes():
    pts = []
    for o in bpy.data.objects:
        if o.type != 'MESH' or o.hide_render: continue
        if o.name.startswith('Icosphere'): o.hide_render = True; continue
        if max(o.dimensions) > 1e5: continue
        ev = o.evaluated_get(dg); m = ev.to_mesh()
        mw = ev.matrix_world
        pts += [mw @ v.co for i,v in enumerate(m.vertices) if i % 7 == 0]
        ev.to_mesh_clear()
    xs=[p.x for p in pts]; ys=[p.y for p in pts]; zs=[p.z for p in pts]
    return mathutils.Vector((min(xs),min(ys),min(zs))), mathutils.Vector((max(xs),max(ys),max(zs))), pts
lo, hi, pts = bornes()
L = max(hi.x-lo.x, hi.y-lo.y)
k = cible / L
racine.scale = (k,k,k); dg.update(); sc.frame_set(int(frame)); dg = bpy.context.evaluated_depsgraph_get()
lo, hi, pts = bornes()
racine.location.z -= lo.z; racine.location.x -= (lo.x+hi.x)/2; racine.location.y -= (lo.y+hi.y)/2
dg.update(); lo, hi, pts = bornes()
print("BORNES", tuple(round(v,2) for v in lo), tuple(round(v,2) for v in hi))
long_axe = 'x' if hi.x-lo.x > hi.y-lo.y else 'y'
# où est la tête : le bout le plus haut parmi les deux extrémités
def bout(signe):
    if long_axe=='x': sel=[p for p in pts if (p.x-lo.x if signe<0 else hi.x-p.x) < 0.15*(hi.x-lo.x)]
    else: sel=[p for p in pts if (p.y-lo.y if signe<0 else hi.y-p.y) < 0.15*(hi.y-lo.y)]
    return max(p.z for p in sel), sum(sel, mathutils.Vector())/len(sel)
(zm, cm), (zp, cp) = bout(-1), bout(1)
tete = cm if zm > zp else cp
if __import__('os').environ.get('TETE'): tete = cm if __import__('os').environ['TETE'] == '-' else cp
dirt = (tete - mathutils.Vector(((lo.x+hi.x)/2,(lo.y+hi.y)/2,tete.z))); dirt.z=0; dirt.normalize()
print("TETE", tuple(round(v,2) for v in tete), "dir", tuple(round(v,2) for v in dirt))
# sol, lumières
bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,0))
sol = bpy.context.object; ms = bpy.data.materials.new("sol"); ms.use_nodes=True
ms.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(0.32,0.30,0.27,1)
ms.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value=1
sol.data.materials.append(ms)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes=True
w.node_tree.nodes["Background"].inputs[0].default_value=(0.55,0.6,0.68,1); w.node_tree.nodes["Background"].inputs[1].default_value=0.6
sun = bpy.data.lights.new("soleil","SUN"); sun.energy=3.2; sun.angle=0.15
so = bpy.data.objects.new("soleil", sun); sc.collection.objects.link(so)
so.rotation_euler = (math.radians(50), 0, math.radians(35))
sc.render.engine=__import__('os').environ.get('MOTEUR','CYCLES'); sc.cycles.samples=int(__import__('os').environ.get('ECH','24')); sc.cycles.use_denoising=True
sc.cycles.device='CPU'
sc.render.resolution_x=1000; sc.render.resolution_y=700
sc.view_settings.view_transform='AgX' if 'AgX' in [x for x in ('AgX','Filmic')] else 'Filmic'
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera=cam
cam.data.lens=50
centre = mathutils.Vector((0,0,(hi.z)/2))
cote = mathutils.Vector((-dirt.y, dirt.x, 0))
def viser(pos, cib, lens=50):
    cam.location = pos; cam.data.lens=lens
    cam.rotation_euler = (cib-pos).to_track_quat('-Z','Y').to_euler()
D = cible*1.25
vues = {
 "face": (centre + dirt*D + mathutils.Vector((0,0,hi.z*0.3)), centre, 50),
 "profil": (centre + cote*D*1.25 + mathutils.Vector((0,0,1)), centre, 50),
 "trois_quarts": (centre + (dirt*0.8+cote*0.7).normalized()*D*1.2 + mathutils.Vector((0,0,hi.z*0.5)), centre, 50),
 "tete": (tete + (dirt*0.6+cote*0.8).normalized()*cible*0.32 + mathutils.Vector((0,0,0.6)), tete, 50),
}
seule = __import__('os').environ.get('VUES')
for nom,(p,c,l) in vues.items():
    if seule and nom not in seule.split(','): continue
    viser(p,c,l); sc.render.filepath=f"{pre}_{nom}.jpg"; sc.render.image_settings.file_format='JPEG'
    bpy.ops.render.render(write_still=True)
if __import__('os').environ.get('BLEND'):
    bpy.ops.wm.save_as_mainfile(filepath=__import__('os').environ['BLEND'])
