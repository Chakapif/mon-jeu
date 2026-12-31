"""Les cinq matières des métiers, par terre : de vrais os humains de BodyParts3D, un par fichier.

    python3 -I outils/squelettes/prendre_os.py <atelier> outils/squelettes/os_metiers_bp3d.txt
    python3 outils/squelettes/os_des_metiers.py <atelier> <dossier de sortie> [image.png]   (module bpy)

Un maillage par matière, posé au sol (le bas à 0, le milieu au centre), sans image dedans :
les creux sont assombris dans ses couleurs de sommets, et assets/metiers/<matière>.tscn lui
donne la matière de l'os, teintée ou non. La moelle noire : un fémur cassé net, la cassure en
seconde surface. Toujours le même résultat. Licence : assets/metiers/SOURCES.md.
"""
import math
import sys

import bpy
import bmesh  # après bpy : il vient avec lui
from mathutils import Matrix, Vector

CRANE = ["FJ3200", "FJ3274", "FJ3380", "FJ3281", "FJ3386", "FJ3309", "FJ3394", "FJ3269", "FJ3375", "FJ3287",
         "FJ3392", "FJ3272", "FJ3378", "FJ3263", "FJ3369", "FJ3265", "FJ3371", "FJ3273", "FJ3379", "FJ3395",
         "FJ3289"] + ["FJ%d" % n for n in range(1254, 1282)]  # les os de la tête, la mâchoire et les dents
# matière : (fichiers, couché ?, tour (degrés) autour de sa longueur, ou autour de Z s'il est debout, cassé ?)
# Le crâne : 49 morceaux refondus en une seule peau (CUBE, en m), sinon l'allègement déchire les sutures.
OS = {
    "crane_intact": (CRANE, False, 180, False),  # debout, la face vers -Y : vers la caméra des photos
    "os_long": (["FJ3365"], True, 0, False),        # fémur droit
    "os_calcine": (["FJ3387"], True, 180, False),   # tibia droit
    "os_foudroye": (["FJ3368"], True, 0, False),    # humérus droit
    "moelle_noire": (["FJ3259"], True, 0, True),    # fémur gauche, cassé
}
TRIANGLES = {"crane_intact": 14000}  # au plus ; les autres os gardent tout (moins de 4000)
CUBE = 0.0011


def lire(atelier, fichiers):
    """Les fichiers d'os en un seul objet, en mètres, tels que dans le corps."""
    bpy.ops.object.select_all(action="DESELECT")
    morceaux = []
    for f in fichiers:
        bpy.ops.wm.obj_import(filepath="%s/neuf/obj/%s.obj" % (atelier, f), up_axis="Z", forward_axis="NEGATIVE_Y")
        morceaux += bpy.context.selected_objects
    for m in morceaux:
        m.select_set(True)
    bpy.context.view_layer.objects.active = morceaux[0]
    if len(morceaux) > 1:
        bpy.ops.object.join()
    objet = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    objet.data.transform(Matrix.Scale(0.001, 4))
    objet.data.materials.clear()
    objet.data.materials.append(bpy.data.materials.new("os"))
    return objet


def coucher(objet, tour):
    """Le long de l'os suit le sol ; il roule ensuite sur le côté où il tient."""
    points = [s.co for s in objet.data.vertices]
    haut = max(points, key=lambda p: p.z)
    bas = min(points, key=lambda p: p.z)
    long = (haut - bas).normalized()
    objet.data.transform(long.rotation_difference(Vector((1, 0, 0))).to_matrix().to_4x4())
    objet.data.transform(Matrix.Rotation(math.radians(tour), 4, "X"))


def casser(objet):
    """Coupé un peu après le milieu ; la cassure : un anneau d'os dur, la moelle noire au milieu."""
    bm = bmesh.new()
    bm.from_mesh(objet.data)
    xs = [v.co.x for v in bm.verts]
    milieu = (min(xs) + max(xs)) / 2 + 0.03
    coupe = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=0.0001,
                                   plane_co=(milieu, 0.0, 0.0), plane_no=(1.0, 0.0, 0.0), clear_outer=True)
    bords = [e for e in coupe["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    # Une cassure, pas une coupe : le bord monte et descend autour de l'os.
    for v in {v for e in bords for v in e.verts}:
        a = math.atan2(v.co.z, v.co.y)
        v.co.x += 0.007 * math.sin(a * 3 + 0.5) + 0.003 * math.sin(a * 7)
    bouche = bmesh.ops.contextual_create(bm, geom=bords)["faces"]
    dedans = bmesh.ops.inset_region(bm, faces=bouche, thickness=0.0045, depth=0.0)["faces"]
    for f in bouche:
        f.material_index = 1
    # La moelle un peu en retrait, et la cassure pas tout à fait plane.
    for v in {v for f in bouche for v in f.verts}:
        v.co.x -= 0.003
    for i, v in enumerate({v for f in dedans for v in f.verts}):
        v.co.x += 0.0025 * math.sin(i * 2.3)
    bmesh.ops.triangulate(bm, faces=bouche)
    bm.to_mesh(objet.data)
    bm.free()
    objet.data.materials.append(bpy.data.materials.new("moelle"))
    print("CASSURE", len(bords), "bords")


def poser(objet):
    """Le milieu au centre, le bas à zéro."""
    points = [s.co for s in objet.data.vertices]
    x = (min(p.x for p in points) + max(p.x for p in points)) / 2
    y = (min(p.y for p in points) + max(p.y for p in points)) / 2
    objet.data.transform(Matrix.Translation(Vector((-x, -y, -min(p.z for p in points)))))


def finir(objet, nom, casse):
    """Allégé, lissé, les creux sombres dans les couleurs de sommets."""
    bpy.ops.object.select_all(action="DESELECT")
    objet.select_set(True)
    bpy.context.view_layer.objects.active = objet
    faces = sum(len(f.vertices) - 2 for f in objet.data.polygons)
    if nom in TRIANGLES:
        refonte = objet.modifiers.new("refondre", "REMESH")
        refonte.mode, refonte.voxel_size = "VOXEL", CUBE
        bpy.ops.object.modifier_apply(modifier="refondre")
        modif = objet.modifiers.new("alleger", "DECIMATE")
        modif.ratio = TRIANGLES[nom] / sum(len(f.vertices) - 2 for f in objet.data.polygons)
        bpy.ops.object.modifier_apply(modifier="alleger")
    if casse:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(50))
    else:
        bpy.ops.object.shade_smooth()
    objet.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    objet.data.color_attributes.active_color = objet.data.color_attributes["Col"]
    bpy.ops.object.mode_set(mode="VERTEX_PAINT")
    bpy.ops.paint.vertex_color_dirt(blur_strength=1.0, blur_iterations=2, clean_angle=math.pi,
                                    dirt_angle=0.0, dirt_only=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return faces


arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
atelier, sortie = arguments[0], arguments[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
faits = {}
for nom, (fichiers, couche, tour, casse) in OS.items():
    p = lire(atelier, fichiers)
    if couche:
        coucher(p, tour)
    else:
        p.data.transform(Matrix.Rotation(math.radians(tour), 4, "Z"))
    if casse:
        casser(p)
    avant = finir(p, nom, casse)
    poser(p)
    p.name = p.data.name = "Os"
    faits[nom] = p
    print("OS", nom, avant, "->", sum(len(f.vertices) - 2 for f in p.data.polygons), "triangles, taille",
          tuple(round(t, 3) for t in p.dimensions))
for nom, p in faits.items():
    bpy.ops.object.select_all(action="DESELECT")
    p.select_set(True)
    bpy.ops.export_scene.gltf(filepath="%s/%s.glb" % (sortie, nom), use_selection=True, export_materials="PLACEHOLDER",
                              export_vertex_color="ACTIVE", export_animations=False, export_skins=False,
                              export_yup=True, export_texcoords=False, export_normals=True)
if len(arguments) > 2:  # une planche des cinq, pour les regarder
    ivoire = bpy.data.materials["os"]
    ivoire.use_nodes = True
    fond = ivoire.node_tree.nodes["Principled BSDF"]
    teinte = ivoire.node_tree.nodes.new("ShaderNodeVertexColor")
    melange = ivoire.node_tree.nodes.new("ShaderNodeMix")
    melange.data_type, melange.blend_type = "RGBA", "MULTIPLY"
    melange.inputs["Factor"].default_value = 1.0
    melange.inputs["A"].default_value = (0.78, 0.71, 0.58, 1)
    ivoire.node_tree.links.new(teinte.outputs["Color"], melange.inputs["B"])
    ivoire.node_tree.links.new(melange.outputs["Result"], fond.inputs["Base Color"])
    fond.inputs["Roughness"].default_value = 0.7
    for p in faits.values():
        p.data.materials[0] = ivoire
    for i, p in enumerate(faits.values()):
        p.location = (i * 0.55 - 1.1, 0, 0)
    scene = bpy.context.scene
    camera = bpy.data.objects.new("vue", bpy.data.cameras.new("vue"))
    scene.collection.objects.link(camera)
    camera.data.lens = 40
    scene.camera = camera
    soleil = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
    soleil.data.energy = 3.0
    soleil.rotation_euler = (0.7, 0.3, 0.5)
    scene.collection.objects.link(soleil)
    scene.world = bpy.data.worlds.new("ciel")
    scene.world.color = (0.25, 0.25, 0.28)
    bpy.ops.mesh.primitive_plane_add(size=8)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.render.resolution_x, scene.render.resolution_y = 1600, 600
    # Les cinq, puis le crâne et la cassure de près.
    for suffixe, vise, depuis in [("", (0, 0, 0.08), (0, -3.4, 1.6)), ("_crane", (-1.1, 0, 0.1), (-0.9, -0.55, 0.3)),
                                  ("_cassure", (1.23, 0, 0.04), (1.6, -0.2, 0.22))]:
        camera.location = depuis
        camera.rotation_euler = (Vector(vise) - camera.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = arguments[2].replace(".png", suffixe + ".png")
        bpy.ops.render.render(write_still=True)
