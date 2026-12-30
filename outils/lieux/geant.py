"""geant.py os.npz sortie.glb : le géant assis dans sa tombe, un seul morceau et sa version de loin.
Os : BodyParts3D (CC-BY 4.0), agrandis, assis, rangés comme sur l'image acceptée. Il regarde vers +Z, posé sur y = 0."""
import sys, math, bpy, numpy as np
from mathutils import Matrix, Vector
src, sortie = sys.argv[-2:]
PRES, LOIN = 46000, 7000
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
Z = np.load(src); S = .017
RX = lambda a, p, ax='X': Matrix.Translation(p) @ Matrix.Rotation(math.radians(a), 4, ax) @ Matrix.Translation(-p)
monde = Matrix.Rotation(math.radians(9), 4, 'X').inverted() @ Matrix.Rotation(math.radians(2), 4, 'Y') @ Matrix.Scale(S, 4) @ Matrix.Translation((0, 80, -985))
cou = Vector((0, -55, 1400)); nuq = Vector((0, -62, 1470)); mach = Vector((0, -98, 1490))
C1 = RX(15, cou); T1 = C1 @ RX(17, nuq) @ RX(11, nuq, 'Y') @ RX(9, nuq, 'Z'); J1 = T1 @ RX(13, mach)
def bras(c, ep, cd, po, ab):
    cote = 'left' if c > 0 else 'right'; O = {k.split('|')[1]: Z[k] for k in Z.files if k.endswith('|p')}; hu, ra, ul = (O[f'{cote} {q}'] for q in ('humerus', 'radius', 'ulna')); av = np.concatenate([ra, ul])
    V = lambda a: Vector([float(x) for x in a.mean(0)])
    u = V(np.concatenate([hu[hu[:, 2] < 1052], av[av[:, 2] > 1020]])); w = V(av[av[:, 2] < 825]); e = V(hu[hu[:, 2] > 1300])
    A = RX(ab * c, e, 'Y') @ RX(ep, e); B = A @ RX(cd, u); ax = (w - u).normalized(); PR = Matrix.Translation(u) @ Matrix.Rotation(math.radians(168 * c), 4, ax) @ Matrix.Translation(-u)
    H = PR @ Matrix.Translation(w) @ Matrix.Rotation(math.radians(-po), 4, 'X') @ Matrix.Translation(-w); return A, B @ PR, B @ H
BR = {-1: bras(-1, -20, -44, 10, 1), 1: bras(1, -26, -34, 10, -3)}; objets = []
for k in Z.files:
    if not k.endswith('|p'): continue
    nom = k.split('|')[1]; P = Z[k]; m = P.mean(0); c = 1 if 'left' in nom else -1; M = Matrix.Identity(4)
    if 'pronator' in nom or 'levator' in nom: continue
    if m[2] < 900 and abs(m[0]) < 190 and 'hip bone' not in nom and 'sacrum' not in nom: continue
    if 'cervical' in nom or nom in ('atlas', 'axis'): M = C1
    elif m[2] > 1425: M = J1 if ('mandible' in nom or 'lower' in nom and 'tooth' in nom) else T1
    elif 'humerus' in nom: M = BR[c][0]
    elif nom.endswith(('radius', 'ulna')): M = BR[c][1]
    elif abs(m[0]) > 190 and m[2] < 830: M = BR[c][2]
    if nom in ('left ninth rib', 'right fourth rib'): continue
    me = bpy.data.meshes.new('os'); me.from_pydata(P.tolist(), [], Z[k[:-1] + 't'].tolist()); me.transform(monde @ M); me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    q = bpy.data.objects.new(nom, me); sc.collection.objects.link(q); objets.append(q)
mat = bpy.data.materials.new('os')
for q in objets: q.data.materials.append(mat)
bpy.context.view_layer.objects.active = objets[0]
for q in objets: q.select_set(True)
bpy.ops.object.join(); g = bpy.context.view_layer.objects.active; g.name = 'geant'; total = len(g.data.polygons)
loin = g.copy(); loin.data = g.data.copy(); loin.name = 'geant_loin'; sc.collection.objects.link(loin)
for o, n in ((g, PRES), (loin, LOIN)):
    bpy.context.view_layer.objects.active = o; d = o.modifiers.new('d', 'DECIMATE'); d.ratio = min(1, n / total); bpy.ops.object.modifier_apply(modifier='d'); print('GEANT', o.name, total, '->', len(o.data.polygons), [round(x, 2) for x in o.dimensions], [round(min(v.co[i] for v in o.data.vertices), 2) for i in range(3)])
bpy.ops.export_scene.gltf(filepath=sortie, export_format='GLB', export_yup=True, export_texcoords=False, export_materials='EXPORT')
