"""Les trois rochers de Poly Haven, allégés, dans un .glb chacun (bpy). python3 outils/ver/rochers.py"""
import bpy, os
Z = os.path.join(os.environ["ATELIER"], "")
for n, but in (("namaqualand_boulder_03", ("rocher_a", 3200)), ("namaqualand_boulder_04", ("rocher_b", 3200)), ("namaqualand_boulder_05", ("rocher_c", 3000))):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f"{Z}telecharges/{n}/{n}.gltf")
    o = [x for x in bpy.data.objects if x.type == "MESH"][0]; bpy.context.view_layer.objects.active = o; o.select_set(True); o.data.calc_loop_triangles(); t = len(o.data.loop_triangles)
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = but[1] / t; bpy.ops.object.modifier_apply(modifier="d"); o.name = but[0]
    bpy.ops.export_scene.gltf(filepath=f"{Z}sorties/{but[0]}.glb", export_format="GLB", export_image_format="JPEG", export_image_quality=86); print(but[0], t, "->", but[1], os.path.getsize(f"{Z}sorties/{but[0]}.glb") // 1024, "Ko", flush=True)
