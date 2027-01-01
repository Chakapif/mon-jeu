"""regarder.py : l'original de Talos vu de quatre côtés, à 11 m, et ses mesures, avant tout travail.

    python3 outils/talos/regarder.py <dossier de sortie>

Écrit origine-face.jpg, -trois-quarts.jpg, -profil.jpg, -dos.jpg (sans perspective, 12 m de haut dans l'image),
et forme.npz : une copie allégée sans image (150 000 triangles) et le numéro du morceau de chaque triangle,
pour mesurer et chercher les articulations sans rouvrir les deux millions de triangles.
"""
import os
import sys

import bpy
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import commun  # noqa: E402

sortie = sys.argv[-1]
os.makedirs(sortie, exist_ok=True)
talos = commun.ouvrir_l_original()
V = commun.sommets(talos)
T = commun.triangles(talos)

# Les morceaux qui ne se touchent pas : une roue ou un tuyau à part se découpe tout seul.
aretes = np.concatenate([T[:, [0, 1]], T[:, [1, 2]]])
graphe = coo_matrix((np.ones(len(aretes), "i1"), (aretes[:, 0], aretes[:, 1])), shape=(len(V), len(V)))
combien, numero = connected_components(graphe, directed=False)
par_triangle = numero[T[:, 0]]
tailles = np.bincount(par_triangle, minlength=combien)
ordre = np.argsort(-tailles)
commun.dire("%d morceaux séparés ; les vingt plus gros :" % combien)
for n in ordre[:20]:
	s = V[numero == n]
	commun.dire("  %7d triangles, de %s à %s" % (tailles[n], s.min(0).round(2).tolist(), s.max(0).round(2).tolist()))
commun.dire("triangles dans des morceaux de moins de 200 : %d" % tailles[tailles < 200].sum())

# La largeur par tranche de hauteur, un demi-mètre à la fois.
for bas in np.arange(0.0, commun.HAUTEUR_M, 0.5):
	s = V[(V[:, 2] >= bas) & (V[:, 2] < bas + 0.5)]
	if len(s):
		commun.dire("  de %4.1f à %4.1f m : x de %6.2f à %6.2f, y de %6.2f à %6.2f" % (bas, bas + 0.5, s[:, 0].min(), s[:, 0].max(), s[:, 1].min(), s[:, 1].max()))

commun.lumiere()
centre = (0.0, 0.0, commun.HAUTEUR_M / 2)
for nom, angle in (("face", 0), ("trois-quarts", 35), ("profil", 90), ("dos", 180)):
	commun.photographier(os.path.join(sortie, "origine-%s.jpg" % nom), angle, centre, 12.0)
commun.photographier(os.path.join(sortie, "origine-dessus.jpg"), 0, centre, 12.5, 1100, 1100, plongee_deg=89.0)
commun.photographier(os.path.join(sortie, "origine-buste.jpg"), 0, (0.0, 0.0, 8.0), 6.0, 1400, 1400, prises=32)

# La copie allégée pour mesurer : sans image, 150 000 triangles.
bpy.ops.object.select_all(action="DESELECT")
talos.select_set(True)
bpy.context.view_layer.objects.active = talos
reduction = talos.modifiers.new("mesure", "DECIMATE")
reduction.ratio = 150000 / len(T)
reduction.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier="mesure")
np.savez_compressed(os.path.join(sortie, "forme.npz"), sommets=commun.sommets(talos), triangles=commun.triangles(talos),
	tailles_des_morceaux=tailles[ordre[:200]])
commun.dire("forme.npz écrit : %d triangles" % len(talos.data.polygons))
