"""Fait un .blend avec la bête posée (npz : V, F, UV, images) et, à côté ou superposée, la Cethiel du jeu au repos.

    [COULEUR=img] [RELIEF=img] [CETHIEL=0] python3 npz_scene.py <bete.npz> <sortie.blend> [décalage x]
"""
import bpy, sys, os, numpy as np
src, out = sys.argv[1], sys.argv[2]; decal = float(sys.argv[3]) if len(sys.argv) > 3 else 7.0
d = np.load(src)
bpy.ops.wm.read_factory_settings(use_empty=True)
V, F, UV = d["V"], d["F"], d["UV"]
me = bpy.data.meshes.new("bete"); me.vertices.add(len(V)); me.vertices.foreach_set("co", V.ravel())
me.loops.add(F.size); me.loops.foreach_set("vertex_index", F.ravel())
me.polygons.add(len(F)); me.polygons.foreach_set("loop_start", np.arange(0, F.size, 3)); me.polygons.foreach_set("loop_total", np.full(len(F), 3))
me.update(); uvl = me.uv_layers.new(name="UV"); uvl.data.foreach_set("uv", UV.reshape(-1).astype('f4'))
o = bpy.data.objects.new("bete", me); bpy.context.scene.collection.objects.link(o)
m = bpy.data.materials.new("peau"); m.use_nodes = True
nt = m.node_tree; b = nt.nodes["Principled BSDF"]
imgs = [str(x) for x in d["images"]]
coul = os.environ.get("COULEUR") or next((x for x in imgs if "baseColor" in x), None)
if "COL" in d.files:
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER'); ca.data.foreach_set("color", d["COL"].reshape(-1).astype('f4'))
    at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "Col"; nt.links.new(at.outputs[0], b.inputs["Base Color"]); coul = None
if coul:
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(coul); nt.links.new(t.outputs[0], b.inputs["Base Color"])
nor = os.environ.get("RELIEF") or next((x for x in imgs if "normal" in x), None)
if nor:
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(nor); t.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(t.outputs[0], nm.inputs["Color"]); nt.links.new(nm.outputs[0], b.inputs["Normal"])
b.inputs["Roughness"].default_value = 0.55
o.data.materials.append(m)
for p in me.polygons: p.use_smooth = True
if decal is not None and os.environ.get("CETHIEL", "1") == "1":
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.environ.get("CETHIEL_GLB", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../assets/dragons/cethiel/boss_resculpte.glb")))
    for x in set(bpy.data.objects) - avant:
        if x.type == "ARMATURE": x.data.pose_position = "REST"
        if x.parent is None: x.location.x += decal
bpy.ops.wm.save_as_mainfile(filepath=out)
