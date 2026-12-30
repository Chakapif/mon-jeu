"""Le tas d'os que laisse un squelette tombé : les os du squelette archer, défaits et posés au sol.

    blender -b -P outils/squelettes/tas_d_os.py -- <sortie.glb> [image.png]

Un seul maillage, sans image dedans : le jeu lui donne la matière du squelette
(assets/metiers/tas_d_os.tres). Toujours le même résultat.
"""
import math
import sys

import bpy
from mathutils import Matrix, Vector

ENTREE = "assets/creatures/squelettes/squelette-archer.glb"
TRIANGLES = 7000  # au-dessous, les côtes se froissent
TISSU = "archer_troue"  # la matière des haillons : on ne garde que les os
# (maillage, os qui portent la pièce, place au sol x y, tour, quart de tour en plus autour de sa longueur)
PIECES = [
    ("Head", ["head"], (0.16, 0.30), 0.6, 0.9),
    ("Corps", ["chest", "spine"], (-0.06, 0.03), 0.35, 0.0),
    ("Corps", ["hips"], (-0.14, -0.40), 1.9, 0.4),
    ("JambeDroit", ["upperleg.r"], (0.34, -0.14), 1.15, 0.3),
    ("JambeDroit", ["lowerleg.r"], (0.12, -0.30), 2.7, 1.2),
    ("JambeGauche", ["upperleg.l"], (-0.40, 0.10), 1.9, 2.0),
    ("JambeGauche", ["lowerleg.l"], (0.06, 0.42), 0.15, 0.6),
    ("BrasDroit", ["upperarm.r"], (-0.34, -0.22), 0.7, 0.2),
    ("BrasDroit", ["lowerarm.r", "wrist.r", "hand.r"], (0.42, 0.02), 2.2, 0.0),
    ("BrasGauche", ["upperarm.l"], (-0.22, 0.36), 2.6, 0.9),
    ("BrasGauche", ["lowerarm.l", "wrist.l", "hand.l"], (0.02, -0.52), 0.3, 0.0),
]


def piece(source, os_voulus):
    """Une copie de source, réduite aux sommets que portent ces os, au repos."""
    objet = source.copy()
    objet.data = source.data.copy()
    objet.modifiers.clear()
    objet.parent = None
    bpy.context.collection.objects.link(objet)
    noms = {g.index: g.name for g in source.vertex_groups}
    garde = set()
    for s in objet.data.vertices:
        if s.groups and noms[max(s.groups, key=lambda g: g.weight).group] in os_voulus:
            garde.add(s.index)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(objet.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in garde], context="VERTS")
    tissu = [i for i, m in enumerate(objet.data.materials) if m.name.split(".")[0] == TISSU]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in tissu], context="FACES")
    bm.to_mesh(objet.data)
    bm.free()
    objet.data.transform(source.matrix_world)
    objet.matrix_world = Matrix.Identity(4)
    return objet


def coucher(objet, place, tour, roulis):
    """Le plus long suit le sol, puis la pièce est tournée et posée."""
    points = [s.co for s in objet.data.vertices]
    if not points:
        return False
    import numpy
    nuage = numpy.array([tuple(p) for p in points])
    milieu = nuage.mean(axis=0)
    _, _, axes = numpy.linalg.svd(nuage - milieu, full_matrices=False)
    if numpy.linalg.det(axes) < 0:
        axes[2] *= -1
    vers = Matrix([list(a) for a in axes]).to_4x4()
    objet.data.transform(Matrix.Rotation(tour, 4, "Z") @ Matrix.Rotation(roulis, 4, "X") @ vers
                         @ Matrix.Translation(-Vector(milieu)))
    bas = min(s.co.z for s in objet.data.vertices)
    objet.data.transform(Matrix.Translation(Vector((place[0], place[1], -bas - 0.012))))
    return True


arguments = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENTREE)
sources = {o.name.split(".")[0]: o for o in bpy.data.objects if o.type == "MESH"}
for o in bpy.data.objects:  # au repos
    if o.type == "ARMATURE":
        o.data.pose_position = "REST"
bpy.context.view_layer.update()
morceaux = []
for nom, os_voulus, place, tour, roulis in PIECES:
    p = piece(sources[nom], os_voulus)
    if coucher(p, place, tour, roulis):
        morceaux.append(p)
        taille = p.dimensions
        print("PIECE", nom, os_voulus, len(p.data.polygons), "faces, matières", [m.name for m in p.data.materials], tuple(round(t, 2) for t in taille))
    else:
        print("PIECE VIDE", nom, os_voulus)
bpy.ops.object.select_all(action="DESELECT")
for p in morceaux:
    p.select_set(True)
bpy.context.view_layer.objects.active = morceaux[0]
bpy.ops.object.join()
tas = bpy.context.view_layer.objects.active
tas.name = tas.data.name = "TasDOs"
tas.vertex_groups.clear()
faces = sum(len(f.vertices) - 2 for f in tas.data.polygons)
if faces > TRIANGLES:
    allege = tas.modifiers.new("alleger", "DECIMATE")
    allege.ratio = TRIANGLES / faces
    bpy.ops.object.modifier_apply(modifier="alleger")
print("TAS", faces, "->", sum(len(f.vertices) - 2 for f in tas.data.polygons), "triangles, taille", tuple(round(t, 2) for t in tas.dimensions))
bpy.ops.object.select_all(action="DESELECT")
tas.select_set(True)
if len(arguments) > 1:
    for o in list(bpy.data.objects):
        if o is not tas:
            o.hide_render = True
    scene = bpy.context.scene
    camera = bpy.data.objects.new("vue", bpy.data.cameras.new("vue"))
    scene.collection.objects.link(camera)
    camera.data.lens = 60
    camera.location = (1.3, -1.7, 1.5)
    camera.rotation_euler = (Vector((0, 0, 0.05)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    soleil = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
    soleil.data.energy = 3.0
    soleil.rotation_euler = (0.7, 0.3, 0.5)
    scene.collection.objects.link(soleil)
    scene.world = bpy.data.worlds.new("ciel")
    scene.world.color = (0.25, 0.25, 0.28)
    bpy.ops.mesh.primitive_plane_add(size=6)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.device = "CPU"
    scene.render.resolution_x, scene.render.resolution_y = 1100, 760
    scene.render.filepath = arguments[1]
    bpy.ops.render.render(write_still=True)
    camera.location = (-0.6, 0.9, 2.2)
    camera.rotation_euler = (Vector((0, 0, 0.05)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = arguments[1].replace(".png", "_haut.png")
    bpy.ops.render.render(write_still=True)
    bpy.ops.object.select_all(action="DESELECT")
    tas.select_set(True)
bpy.ops.export_scene.gltf(filepath=arguments[0], use_selection=True, export_materials="NONE" if len(arguments) < 3 else "EXPORT",
                          export_animations=False, export_skins=False, export_yup=True, export_texcoords=True, export_normals=True)
