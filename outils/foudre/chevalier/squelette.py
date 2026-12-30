"""squelette.py B.glb sortie.glb : le chevalier sans tête, allégé, sur les os des gestes KayKit.
Chaque pièce d'armure garde le nom que lui a donné son auteur : une pièce ne suit que les os de son membre.
L'épée a son propre os, « arme ». Repère des mesures : celui du jeu (X vers sa gauche, Y en haut, Z devant), en mètres."""
import bpy, bmesh, math, random, sys, numpy as np
from mathutils import Vector
def V(p): return Vector((p[0], -p[2], p[1]))
J = {'hips': (0, 2.45, -.25), 'spine': (0, 2.78, -.25), 'chest': (0, 3.08, -.25), 'head': (0, 4.12, -.33), 'sommet': (0, 4.6, -.36),
     'upperarm.r': (-.62, 3.72, -.18), 'lowerarm.r': (-.82, 3.12, .0), 'hand.r': (-.2, 3.02, .46), 'doigts.r': (.08, 2.98, .5),
     'upperarm.l': (.65, 3.7, -.18), 'lowerarm.l': (.82, 2.97, .0), 'hand.l': (.2, 2.76, .45), 'doigts.l': (-.06, 2.65, .48),
     'arme': (-.02, 3.0, .49), 'pointe': (-.03, .02, .2)}
for s, c in ((1, '.l'), (-1, '.r')): J |= {'upperleg' + c: (.25 * s, 2.4, -.25), 'lowerleg' + c: (.4 * s, 1.38, -.27), 'foot' + c: (.5 * s, .35, -.28), 'orteils' + c: (.52 * s, .06, .35)}
OS = [('root', None, None), ('hips', 'root', 'spine'), ('spine', 'hips', 'chest'), ('chest', 'spine', 'head'), ('head', 'chest', 'sommet')]
for c in ('.l', '.r'): OS += [('upperarm' + c, 'chest', 'lowerarm' + c), ('lowerarm' + c, 'upperarm' + c, 'hand' + c), ('hand' + c, 'lowerarm' + c, 'doigts' + c), ('upperleg' + c, 'hips', 'lowerleg' + c), ('lowerleg' + c, 'upperleg' + c, 'foot' + c), ('foot' + c, 'lowerleg' + c, 'orteils' + c)]
OS += [('arme', 'hand.r', 'pointe')]
# La pièce -> les os qu'elle suit, avec leur rayon ; {} : le côté du corps, selon la place du point. « left_arm » est le bras à gauche de l'image, donc son bras droit.
SUIT = {'torso': {'chest': .5, 'spine': .3}, 'waist': {'hips': .45, 'spine': .3, 'upperleg{}': .16}, 'legs': {'upperleg{}': .2, 'lowerleg{}': .17}, 'shoes': {'foot{}': .2, 'lowerleg{}': .12},
        'left_arm': {'chest': .12, 'upperarm.r': .2, 'lowerarm.r': .15, 'hand.r': .15}, 'right_arm': {'chest': .12, 'upperarm.l': .2, 'lowerarm.l': .15, 'hand.l': .15}, 'sword': {'arme': 1}, 'coeur': {'chest': 1}}
ALLEGE = {'left_arm': .34, 'right_arm': .34, 'waist': .5, 'cassure': .6}

bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=sys.argv[1]); bpy.context.view_layer.update()
O = {o.name: o for o in bpy.data.objects if o.type == 'MESH'}; mats = {m.name: m for m in bpy.data.materials}
vieux = O.pop('eclairs'); bpy.data.objects.remove(vieux)
def monde(o): b = bmesh.new(); b.from_mesh(o.data); b.transform(o.matrix_world); return b
# Une pièce = une matière, toutes les cassures du corps comprises.
pieces = {}
for n, o in O.items():
    for i, m in enumerate(o.data.materials):
        b = monde(o); bmesh.ops.delete(b, geom=[f for f in b.faces if f.material_index != i], context='FACES')
        if n.startswith('coeur'): bmesh.ops.delete(b, geom=[f for f in b.faces if f.calc_center_median().z < 2.45], context='FACES')
        if not b.faces: b.free(); continue
        if n.startswith('coeur'):  # plus mince : il débordait quand le buste se tourne
            for v in b.verts:
                if v.co.z < 3.9: v.co.x *= .65; v.co.y = .04 + (v.co.y - .04) * .65
        me = bpy.data.meshes.new('t'); b.to_mesh(me); b.free(); pieces.setdefault(m.name.split('.')[0].replace('chevalier_', ''), []).append((me, m))
for o in O.values(): bpy.data.objects.remove(o)
L = {}
for nom, l in pieces.items():
    b = bmesh.new(); [b.from_mesh(me) for me, _ in l]; bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-4) if nom != 'cassure' else None
    for f in b.faces: f.material_index = 0; f.smooth = nom != 'cassure'
    me = bpy.data.meshes.new(nom); b.to_mesh(me); b.free(); me.materials.append(l[0][1]); o = bpy.data.objects.new(nom, me); bpy.context.scene.collection.objects.link(o); avant = len(me.polygons)
    if nom in ALLEGE:
        d = o.modifiers.new('d', 'DECIMATE'); d.ratio = ALLEGE[nom]; d.use_collapse_triangulate = True; bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier='d')
    L[nom] = o; print('PIECE', nom, avant, '->', len(o.data.polygons), flush=True)
# Les os
ar = bpy.data.armatures.new('Squelette'); a = bpy.data.objects.new('Squelette', ar); bpy.context.scene.collection.objects.link(a); bpy.context.view_layer.objects.active = a; bpy.ops.object.mode_set(mode='EDIT')
for n, p, f in OS:
    e = ar.edit_bones.new(n); e.head = V(J[n]) if n in J else Vector(); e.tail = V(J[f]) if f else Vector((0, 0, .3)); e.parent = ar.edit_bones.get(p) if p else None
bpy.ops.object.mode_set(mode='OBJECT'); K = [n for n, _, _ in OS]; FIN = {n: f for n, _, f in OS}
def distance(P, n): A, B = np.array(V(J[n])), np.array(V(J[FIN[n]])); d = B - A; t = np.clip(((P - A) @ d) / (d @ d), 0, 1); return np.linalg.norm(P - A - t[:, None] * d, axis=1)
def lisser(o, W, tours):
    E = np.array([e.vertices for e in o.data.edges]); n = len(W); dg = np.bincount(E.ravel(), minlength=n)[:, None].clip(1)
    for _ in range(tours): Y = np.zeros_like(W); np.add.at(Y, E[:, 0], W[E[:, 1]]); np.add.at(Y, E[:, 1], W[E[:, 0]]); W = .5 * W + .5 * Y / dg
    return W / W.sum(1, keepdims=True).clip(1e-9)
POIDS = {}
for nom, o in L.items():
    if nom == 'cassure': continue
    P = np.array([v.co for v in o.data.vertices]); W = np.zeros((len(P), len(K)))
    for n, r in SUIT[nom].items():
        for c in ('.l', '.r') if '{}' in n else ('',):
            q = n.replace('{}', c); w = (np.maximum(distance(P, q), 1e-3) / r) ** -7.
            if c: w = w * ((P[:, 0] > 0) if c == '.l' else (P[:, 0] <= 0))
            W[:, K.index(q)] = w
    if nom == 'coeur': W[:] = 0; W[:, K.index('chest')] = P[:, 2] < 3.9; W[:, K.index('head')] = P[:, 2] >= 3.9
    if nom == 'waist':  # les tassettes suivent la cuisse à moitié : la ceinture ne se déchire pas
        W /= W.sum(1, keepdims=True); j = [K.index('upperleg.l'), K.index('upperleg.r')]; part = np.clip((2.45 - P[:, 2]) / .5, 0, 1)[:, None] * .6; W[:, K.index('hips')] += (W[:, j] * (1 - part)).sum(1); W[:, j] *= part
    W /= W.sum(1, keepdims=True); POIDS[nom] = (P, lisser(o, W, 3 if nom not in ('sword', 'coeur') else 0))
# Une cassure suit la pièce la plus proche
P0 = np.concatenate([p for n, (p, w) in POIDS.items() if n != 'coeur']); W0 = np.concatenate([w for n, (p, w) in POIDS.items() if n != 'coeur'])
from mathutils.kdtree import KDTree
kd = KDTree(len(P0)); [kd.insert(p, i) for i, p in enumerate(P0)]; kd.balance(); P = np.array([v.co for v in L['cassure'].data.vertices]); POIDS['cassure'] = (P, np.array([W0[kd.find(p)[1]] for p in P]))
# La foudre : des brins, chacun son numéro dans l'image des UV (u : le brin, v : le long du brin), pour que le jeu les anime.
r = random.Random(6)
def brise(p, q, ampl=.16, n=5):
    P = [Vector(p), Vector(q)]
    for _ in range(n):
        Q = [P[0]]
        for x, y in zip(P, P[1:]): d = y - x; Q += [x.lerp(y, r.uniform(.38, .62)) + Vector([r.gauss(0, 1) for _ in range(3)]) * d.length * ampl, y]
        P = Q
    return P
bm = bmesh.new(); uv = bm.loops.layers.uv.new('UVMap'); de = []; brin = 0
def tube(P, ray, os_):
    global brin
    prev = None
    for i, p in enumerate(P):
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized(); u = d.orthogonal().normalized(); v = d.cross(u); R = ray * (1 - .75 * i / (len(P) - 1))
        c = [bm.verts.new(p + (u * math.cos(k * 2.094) + v * math.sin(k * 2.094)) * R) for k in range(3)]; de.extend([os_] * 3)
        if prev:
            for k in range(3):
                f = bm.faces.new((prev[k], prev[(k + 1) % 3], c[(k + 1) % 3], c[k]))
                for l_, y in zip(f.loops, (i - 1, i - 1, i, i)): l_[uv].uv = ((brin + .5) / 32, y / (len(P) - 1))
        prev = c
    brin += 1
cou = V((0, 4.15, -.33))
for i in range(16):
    P = brise(cou + Vector((r.uniform(-.1, .1), r.uniform(-.1, .1), 0)), cou + Vector((r.uniform(-.36, .36), r.uniform(-.34, .3), r.uniform(.35, .95)))); tube(P, r.uniform(.020, .034), 'head')
for s, c in ((-1, '.r'), (1, '.l')):  # un arc le long de chaque avant-bras, un autre sur l'épaule
    e, m, h = V(J['lowerarm' + c]), V(J['hand' + c]), V(J['upperarm' + c]); dehors = Vector((s * .17, -.02, 0))
    tube(brise(e + dehors, m + Vector((s * .1, -.12, .05)), .13), .016, 'lowerarm' + c); tube(brise(h + Vector((s * .2, -.05, .25)), e + dehors * 1.1, .12), .016, 'upperarm' + c)
for x in (-.06, .06): tube(brise(V((x, 2.3, .47)), V((x * .3, .15, .24)), .07, 6), .013, 'arme')
me = bpy.data.meshes.new('eclairs'); bm.to_mesh(me); me.materials.append(mats['eclair']); o = bpy.data.objects.new('eclairs', me); bpy.context.scene.collection.objects.link(o); L['eclairs'] = o; print('BRINS', brin)
W = np.zeros((len(de), len(K))); W[np.arange(len(de)), [K.index(n) for n in de]] = 1; POIDS['eclairs'] = (None, W)
for nom, o in L.items():
    W = POIDS[nom][1]; seuil = np.sort(W, 1)[:, -4][:, None]; W = np.where((W >= seuil) & (W > .01), W, 0); W /= W.sum(1, keepdims=True)
    for q, k in enumerate(K):
        if W[:, q].max() <= 0: continue
        g = o.vertex_groups.new(name=k); [g.add([int(v)], float(W[v, q]), 'REPLACE') for v in np.nonzero(W[:, q])[0]]
bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in L.values()]; bpy.context.view_layer.objects.active = L['torso']; bpy.ops.object.join(); o = bpy.context.view_layer.objects.active; o.name = o.data.name = 'Chevalier'
o.parent = a; o.modifiers.new('os', 'ARMATURE').object = a
print('FAIT triangles', sum(len(p.vertices) - 2 for p in o.data.polygons), 'matieres', [m.name for m in o.data.materials])
bpy.ops.export_scene.gltf(filepath=sys.argv[2], export_format='GLB', export_image_format='JPEG', export_jpeg_quality=88, export_animations=False)
