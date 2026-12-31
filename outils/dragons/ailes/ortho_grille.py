"""Vues orthographiques quadrillées (côté gauche, dessus, face) d'un .blend en repère de Cethiel (tête vers -y).
Traits tous les 0.1, plus forts tous les 0.5 ; étiquettes en coordonnées.

    [CENTRE=x,y,z] python3 ortho_grille.py <x.blend> <sortie_prefixe> [largeur]
"""
import bpy, sys, math, os
from PIL import Image, ImageDraw
bpy.ops.wm.open_mainfile(filepath=sys.argv[1]); sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'; sc.display.shading.light = 'STUDIO'; sc.display.shading.color_type = 'SINGLE'
sc.display.shading.single_color = (0.75, 0.75, 0.78)
N = 1000; sc.render.resolution_x = sc.render.resolution_y = N
W = float(sys.argv[3]) if len(sys.argv) > 3 else 3.0
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = W; cam.data.clip_end = 100
C = [float(x) for x in os.environ.get("CENTRE", "0,0,0").split(",")]
# vue : (position, rotation, axe horizontal (indice, signe), axe vertical (indice, signe))
vues = {"cote": ((C[0] + 20, C[1], C[2]), (math.pi / 2, 0, math.pi / 2), (1, 1), (2, 1)),
        "dessus": ((C[0], C[1], C[2] + 20), (0, 0, 0), (0, 1), (1, 1)),
        "face": ((C[0], C[1] - 20, C[2]), (math.pi / 2, 0, 0), (0, 1), (2, 1))}
for nom, (loc, rot, h, v) in vues.items():
    cam.location = loc; cam.rotation_euler = rot
    f = f"{sys.argv[2]}_{nom}.png"; sc.render.filepath = f; bpy.ops.render.render(write_still=True)
    im = Image.open(f).convert("RGB"); dr = ImageDraw.Draw(im); px = N / W
    for k in range(-60, 61):
        g = k * 0.1; fort = k % 5 == 0; col = (200, 60, 60) if fort else (170, 170, 220)
        x = N / 2 + (g - C[h[0]]) * px * h[1]; y = N / 2 - (g - C[v[0]]) * px * v[1]
        if 0 <= x < N: dr.line([(x, 0), (x, N)], fill=col, width=1); fort and dr.text((x + 2, 2), "%.1f" % g, fill=(150, 0, 0))
        if 0 <= y < N: dr.line([(0, y), (N, y)], fill=col, width=1); fort and dr.text((2, y + 2), "%.1f" % g, fill=(150, 0, 0))
    im.save(f)
print("vues", sys.argv[2])
