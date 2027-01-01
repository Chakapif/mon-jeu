"""decouper.py : Talos en pièces rigides sur son squelette, sans geste encore.

    python3 outils/talos/decouper.py leger.glb <dossier des images> sortie.glb [dossier de photos]

leger.glb et les images viennent d'alleger.py puis de matiere.py. Avec un dossier de photos : Talos debout,
puis toutes ses articulations pliées, de face, de trois quarts et de dos, pour chercher les jours aux coupes.
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import atelier  # noqa: E402
import commun  # noqa: E402

## Une pose qui plie tout, pour voir chaque articulation ouverte : (os, degrés autour de X, Y, Z de l'atelier).
PLIE = [("torse", 14, 0, 18), ("epauliere_g", 0, -14, 0), ("epauliere_d", 0, 14, 0), ("bras_g", -55, 0, 0), ("bras_d", 40, -10, 0),
	("avant_bras_g", -50, 0, 0), ("avant_bras_d", -70, 0, 0), ("main_g", 40, 0, 30), ("main_d", -35, 0, 0),
	("cuisse_g", -50, 0, 0), ("cuisse_d", 25, 0, 0), ("jambe_g", 70, 0, 0), ("jambe_d", 35, 0, 0), ("pied_g", -20, 0, 0), ("pied_d", -45, 0, 0)]


def plier(squelette, pose):
	"""Tourne chaque os autour de son pivot, d'angles donnés dans le repère de l'atelier, du parent vers l'enfant."""
	tours = {nom: Euler((math.radians(x), math.radians(y), math.radians(z))).to_matrix().to_4x4() for nom, x, y, z in pose}
	mondes = {}
	for os_ in squelette.data.bones:  # les parents viennent avant leurs enfants
		repos = os_.matrix_local
		parent = mondes[os_.parent.name] @ os_.parent.matrix_local.inverted() if os_.parent else Matrix()
		pivot = Matrix.Translation(repos.to_translation())
		mondes[os_.name] = parent @ pivot @ tours.get(os_.name, Matrix()) @ pivot.inverted() @ repos
	for os_ in squelette.data.bones:
		squelette.pose.bones[os_.name].matrix = mondes[os_.name]
		bpy.context.view_layer.update()


if __name__ == "__main__":
	leger, images, sortie = sys.argv[1:4]
	photos = sys.argv[4] if len(sys.argv) > 4 else ""
	talos, squelette, pivots = atelier.monter(leger)
	loin = atelier.de_loin(talos, squelette, 6000)
	atelier.habiller([talos, loin], images)
	atelier.exporter(sortie, [talos, loin], squelette)
	if photos:
		os.makedirs(photos, exist_ok=True)
		loin.hide_render = True
		commun.lumiere()
		centre = (0.0, 0.0, commun.HAUTEUR_M / 2)
		for nom, angle in (("face", 0), ("trois-quarts", 35), ("dos", 180)):
			commun.photographier(os.path.join(photos, "pieces-%s.jpg" % nom), angle, centre, 12.0)
		plier(squelette, PLIE)
		for nom, angle in (("face", 0), ("trois-quarts", 35), ("profil", 90), ("dos", 180), ("dessous", 20)):
			commun.photographier(os.path.join(photos, "plie-%s.jpg" % nom), angle, (0.0, -1.0, 5.8), 13.5, plongee_deg=-35.0 if nom == "dessous" else 0.0)
