"""Outils partagés de l'atelier de l'éléphant : pièces, matières calculées, cuisson."""
import bpy, bmesh, math
from mathutils import Vector, Euler
from mathutils.bvhtree import BVHTree

PIECES = []   # chacune a une matière et un os
MATS = {}

def actif(*L):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for x in L:
        x.select_set(True)
    bpy.context.view_layer.objects.active = L[0]

def piece(nom, V, F, mat, os_, lisse=False):
    me = bpy.data.meshes.new(nom)
    me.from_pydata([tuple(v) for v in V], [], F)
    ob = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(ob)
    b = bmesh.new()
    b.from_mesh(me)
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    b.to_mesh(me)
    b.free()
    for p in me.polygons:
        p.use_smooth = lisse
    ob['mat'] = mat
    ob['os'] = os_
    PIECES.append(ob)
    return ob

def pave(nom, c, t, mat, os_, R=None, bis=0.02):
    """Un pavé aux arêtes cassées. R : une matrice, ou des angles."""
    b = bmesh.new()
    bmesh.ops.create_cube(b, size=1.0)
    if R is None or isinstance(R, tuple):
        R = Euler(R or (0, 0, 0)).to_matrix()
    for v in b.verts:
        v.co = Vector((v.co.x * t[0], v.co.y * t[1], v.co.z * t[2]))
    if bis:
        bmesh.ops.bevel(b, geom=b.edges[:], offset=min(bis, min(t) * 0.3), segments=1, affect='EDGES')
    V = [R @ v.co + Vector(c) for v in b.verts]
    b.verts.index_update()
    F = [[v.index for v in f.verts] for f in b.faces]
    b.free()
    return piece(nom, V, F, mat, os_)

def tour(nom, profil, c, axe, mat, os_, n=16, lisse=True):
    """Solide de révolution : profil [(rayon, hauteur)] autour de axe."""
    q = Vector((0, 0, 1)).rotation_difference(Vector(axe))
    V = []
    F = []
    for r, h in profil:
        for i in range(n):
            a = i * 2 * math.pi / n
            V.append(q @ Vector((r * math.cos(a), r * math.sin(a), h)) + Vector(c))
    for j in range(len(profil) - 1):
        for i in range(n):
            F.append([j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i])
    F.append(list(range(n))[::-1])
    F.append([(len(profil) - 1) * n + i for i in range(n)])
    return piece(nom, V, F, mat, os_, lisse)

def tube(nom, points, rayons, mat, os_, n=8, lisse=True):
    """Un tuyau le long de points."""
    V = []
    F = []
    P = [Vector(p) for p in points]
    haut = Vector((0, 0, 1))
    for i, p in enumerate(P):
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        u = d.cross(haut if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
        w = u.cross(d).normalized()
        for k in range(n):
            a = k * 2 * math.pi / n
            V.append(p + (u * math.cos(a) + w * math.sin(a)) * rayons[i])
    for i in range(len(P) - 1):
        for k in range(n):
            F.append([i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k])
    F.append(list(range(n))[::-1])
    F.append([(len(P) - 1) * n + k for k in range(n)])
    return piece(nom, V, F, mat, os_, lisse)

def lin(h):
    return tuple(((int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)))

class Matiere:
    """Une matière calculée : une couleur et un relief, cuits ensuite dans une image."""
    def __init__(s, nom):
        s.m = bpy.data.materials.new(nom)
        s.m.use_nodes = True
        s.N = s.m.node_tree.nodes
        s.L = s.m.node_tree.links
        s.N.clear()
        s.out = s.N.new('ShaderNodeOutputMaterial')
        s.em = s.N.new('ShaderNodeEmission')
        s.bs = s.N.new('ShaderNodeBsdfPrincipled')
        s.g = s.N.new('ShaderNodeNewGeometry')
        sep = s.N.new('ShaderNodeSeparateXYZ')
        s.L.new(s.g.outputs['Position'], sep.inputs[0])
        s.X, s.Y, s.Z = sep.outputs
        s.ao = s.N.new('ShaderNodeAmbientOcclusion')
        s.ao.inputs['Distance'].default_value = 0.7
        s.ao.samples = 16
        MATS[nom] = s

    def _brancher(s, v, prise):
        if hasattr(v, 'is_output'):
            s.L.new(v, prise)
        elif isinstance(v, str):
            prise.default_value = (*lin(v), 1)
        else:
            prise.default_value = v

    def bruit(s, ech, det=4, ru=0.6, vec=None):
        x = s.N.new('ShaderNodeTexNoise')
        x.inputs['Scale'].default_value = ech
        x.inputs['Detail'].default_value = det
        x.inputs['Roughness'].default_value = ru
        s.L.new(vec or s.g.outputs['Position'], x.inputs['Vector'])
        return x.outputs[0]

    def rampe(s, e, *pts):
        r = s.N.new('ShaderNodeValToRGB')
        c = r.color_ramp
        while len(c.elements) < len(pts):
            c.elements.new(0.5)
        for el, (p, h) in zip(c.elements, pts):
            el.position = p
            el.color = (*lin(h), 1) if isinstance(h, str) else (h, h, h, 1)
        s.L.new(e, r.inputs[0])
        return r.outputs[0]

    def mel(s, a, b, f, mode='MIX'):
        x = s.N.new('ShaderNodeMix')
        x.data_type = 'RGBA'
        x.blend_type = mode
        x.clamp_factor = True
        s._brancher(a, x.inputs[6])
        s._brancher(b, x.inputs[7])
        s._brancher(f, x.inputs[0])
        return x.outputs[2]

    def math(s, op, a, b=0.0):
        x = s.N.new('ShaderNodeMath')
        x.operation = op
        s._brancher(a, x.inputs[0])
        s._brancher(b, x.inputs[1])
        return x.outputs[0]

    def etire(s, x_, y_, z_):
        x = s.N.new('ShaderNodeVectorMath')
        x.operation = 'MULTIPLY'
        s.L.new(s.g.outputs['Position'], x.inputs[0])
        x.inputs[1].default_value = (x_, y_, z_)
        return x.outputs[0]

    def voro(s, ech, vec=None):
        x = s.N.new('ShaderNodeTexVoronoi')
        x.inputs['Scale'].default_value = ech
        x.feature = 'DISTANCE_TO_EDGE'
        s.L.new(vec or s.g.outputs['Position'], x.inputs['Vector'])
        return x.outputs[0]

    def finir(s, couleur, relief, force, dist, normale=None):
        s.L.new(s.mel(couleur, s.rampe(s.ao.outputs[1], (0.15, 0.2), (0.85, 1.0)), 1.0, 'MULTIPLY'), s.em.inputs[0])
        b = s.N.new('ShaderNodeBump')
        b.inputs['Strength'].default_value = force
        b.inputs['Distance'].default_value = dist
        s.L.new(relief, b.inputs['Height'])
        if normale is not None:
            s.L.new(normale, b.inputs['Normal'])
        s.L.new(b.outputs[0], s.bs.inputs['Normal'])

def arbre_de(ob):
    return BVHTree.FromPolygons([v.co for v in ob.data.vertices], [p.vertices for p in ob.data.polygons])

def cuire(img, sorte, entree, objets, fin=None):
    """fin : le maillage détaillé dont on reporte la matière sur le seul objet."""
    for k in MATS.values():
        t = k.N.get('CUIRE') or k.N.new('ShaderNodeTexImage')
        t.name = 'CUIRE'
        t.image = img
        k.N.active = t
        k.L.new(getattr(k, entree).outputs[0], k.out.inputs[0])
    if fin is not None:
        ob = objets[0]
        m = bpy.data.materials.get('REPORT') or bpy.data.materials.new('REPORT')
        m.use_nodes = True
        t = m.node_tree.nodes.get('CUIRE') or m.node_tree.nodes.new('ShaderNodeTexImage')
        t.name = 'CUIRE'
        t.image = img
        m.node_tree.nodes.active = t
        ob.data.materials.clear()
        ob.data.materials.append(m)
        actif(ob, fin)
        bpy.ops.object.bake(type=sorte, use_clear=False, margin=8, use_selected_to_active=True, cage_extrusion=0.08, max_ray_distance=0.25)
        return
    for i, ob in enumerate(objets):
        actif(ob)
        bpy.ops.object.bake(type=sorte, use_clear=i == 0, margin=6)
