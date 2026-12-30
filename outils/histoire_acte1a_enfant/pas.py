# La vitesse au sol de chaque geste de l'enfant : pendant l'appui, le pied le plus bas recule
# de cette vitesse. Joué à cette vitesse (fois l'échelle), il ne glisse pas.
#   python3 outils/histoire_acte1a_enfant/pas.py assets/habitants/enfant.glb marche course
# (le module bpy, pas le binaire blender). Écrit une ligne « PAS geste : … m/s ».
import sys
import bpy

APPUI_M = 0.02  # le pied « posé » : à moins de 2 cm de la plus basse cheville
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[1])
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
sc = bpy.context.scene
fps = sc.render.fps / sc.render.fps_base
for nom in sys.argv[2:]:
    act = bpy.data.actions[nom]
    arm.animation_data.action = act
    a, b = act.frame_range
    n = 400
    pieds = []
    for i in range(n + 1):
        f = a + (b - a) * i / n
        sc.frame_set(int(f), subframe=f - int(f))
        pieds.append([(arm.matrix_world @ arm.pose.bones[o].matrix).translation.copy() for o in ('foot.l', 'foot.r')])
    sol = min(min(p[0].z, p[1].z) for p in pieds)
    dt = (b - a) / n / fps
    recul = []  # m/s du pied posé, vers l'arrière (+y : le modèle regarde vers -y)
    for i in range(n):
        bas = 0 if pieds[i][0].z < pieds[i][1].z else 1
        if pieds[i][bas].z > sol + APPUI_M or pieds[i + 1][bas].z > sol + APPUI_M:
            continue
        recul.append((pieds[i + 1][bas].y - pieds[i][bas].y) / dt)
    # La vitesse au sol où le pied posé glisse le moins : joué à allure / elle, il glisse de
    # |1 - recul / elle| fois l'allure, en moyenne sur l'appui.
    glisse = lambda v: sum(abs(1.0 - r / v) for r in recul) / len(recul)
    mieux = min((k / 100.0 for k in range(50, 1000)), key=glisse)
    print("PAS %s : %.2f m/s au sol, glisse %.0f %% de l'allure (appui %.0f %% du cycle de %.3f s)" % (
        nom, mieux, 100.0 * glisse(mieux), 100.0 * len(recul) / n, (b - a) / fps))
