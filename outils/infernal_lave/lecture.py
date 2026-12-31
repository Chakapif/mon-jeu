"""Lecture d'un modèle (zip ou glb) : tableaux numpy, à l'endroit, haut de 1,9, pieds à zéro, face à +Z."""
import bpy, glob, json, os, struct, sys, tempfile, zipfile
from pathlib import Path
from urllib.parse import unquote
import numpy as np
def verifier_chemins(f, racine):
    """Tout fichier cité par le modèle doit être dans [racine] : une archive piégée ferait entrer un autre fichier de l'ordinateur."""
    with open(f, "rb") as h:
        b = h.read(20); j = json.loads(h.read(struct.unpack("<I", b[12:16])[0])) if b[:4] == b"glTF" else json.loads(b + h.read())
    racine = Path(racine).resolve()
    for x in j.get("buffers", []) + j.get("images", []):
        u = unquote(x.get("uri", ""))
        if u and not u.startswith("data:") and not (Path(f).resolve().parent / u).resolve().is_relative_to(racine):
            sys.exit(f"chemin refusé, hors du dossier du modèle : {u}")
def charger(f, tour=0, avant=None):
    f = os.path.expandvars(f); racine = os.path.dirname(os.path.abspath(f))
    if f.endswith(".zip"):
        d = racine = tempfile.mkdtemp(); zipfile.ZipFile(f).extractall(d); f = (glob.glob(d + "/**/*.gltf", recursive=True) + glob.glob(d + "/**/*.glb", recursive=True))[0]
    verifier_chemins(f, racine)
    if avant:  # trop lourd pour Blender : gltfpack en garde d'abord une part, sans toucher aux images
        import subprocess
        p = tempfile.mkdtemp() + "/avant.glb"; subprocess.run(["gltfpack", "-i", f, "-o", p, "-si", str(avant), "-noq", "-kn", "-km"], check=True); f = p
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f, merge_vertices=False)
    ms = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    bpy.ops.object.select_all(action="DESELECT")
    for o in ms: o.select_set(True)
    bpy.context.view_layer.objects.active = ms[0]
    if len(ms) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.modifiers.clear(); M = np.array(o.matrix_world); o.parent = None
    x = np.empty(len(o.data.vertices) * 3, "f4"); o.data.vertices.foreach_get("co", x); x = x.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
    x = np.c_[x[:, 0], x[:, 2], -x[:, 1]]  # Blender -> modèle : Y en haut, Z devant
    a = np.radians(tour); x = x @ np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]]).T
    lo, hi = np.percentile(x, .02, 0), np.percentile(x, 99.98, 0); k = 1.9 / (hi[1] - lo[1]); x = (x - [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]) * k
    o.matrix_world = __import__("mathutils").Matrix.Identity(4); o.data.vertices.foreach_set("co", x.astype("f4").ravel()); o.data.update()
    return o, x
def images(o):
    """Les images du matériau : {entrée du nuanceur: image}."""
    r = {}
    for m in o.data.materials:
        for n in (m.node_tree.nodes if m and m.use_nodes else []):
            if n.type == "BSDF_PRINCIPLED":
                for e in ("Base Color", "Emission Color", "Normal", "Roughness", "Metallic"):
                    s = n.inputs[e]
                    while s.is_linked:
                        q = s.links[0].from_node
                        if q.type == "TEX_IMAGE": r.setdefault(e, []).append(q.image); break
                        suite = [i for i in q.inputs if i.is_linked]
                        if not suite: break
                        s = suite[0]
    return r
