"""apercu.py : une planche de poses de Talos, pour juger un geste sans lancer le jeu.

    python3 outils/talos/apercu.py leger.glb <dossier des images> planche.jpg vue [vue…]

vue = geste@seconde:angle (0 : de face, 90 : de profil, 180 : de dos), par exemple tombe_a_genoux@0.9:35.
« repos » : le modèle comme il est dans le fichier. Le sol est dessiné ; la lumière est celle de l'atelier.
"""
import os
import sys
import types

import bpy
import numpy as np
from mathutils import Matrix
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import atelier  # noqa: E402
import commun  # noqa: E402
import gestes  # noqa: E402
import mannequin  # noqa: E402


def poser(squelette, homme, pose):
	for os_ in squelette.data.bones:  # les parents d'abord
		R, Q = homme.poser(pose)[os_.name]
		m = np.eye(4)
		m[:3, :3] = R
		m[:3, 3] = Q - R @ homme.p[os_.name]
		squelette.pose.bones[os_.name].matrix = Matrix(m.tolist()) @ os_.matrix_local
		bpy.context.view_layer.update()


def planche(leger, images, sortie, vues, case=(520, 640), hauteur_vue=15.0):
	talos, squelette, pivots = atelier.monter(leger)
	atelier.habiller([talos], images)
	homme = mannequin.Mannequin({nom: np.array(p) for nom, p in pivots.items()})
	tous = gestes.tous_les_gestes(types.SimpleNamespace(mannequin=homme))
	commun.lumiere()
	bpy.ops.mesh.primitive_plane_add(size=80.0, location=(0.0, 0.0, 0.0))
	sol = bpy.context.view_layer.objects.active
	pierre = bpy.data.materials.new("sol")
	pierre.use_nodes = True
	pierre.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.42, 0.38, 0.32, 1.0)
	sol.data.materials.append(pierre)
	# Un homme de 1,80 m pour la taille, à côté de son pied.
	bpy.ops.mesh.primitive_cylinder_add(radius=0.28, depth=1.8, location=(0.0, -3.2, 0.9))
	temoin = bpy.context.view_layer.objects.active
	rouge = bpy.data.materials.new("homme")
	rouge.use_nodes = True
	rouge.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.1, 0.08, 1.0)
	temoin.data.materials.append(rouge)
	cases = []
	for vue in vues:
		quoi, _, angle = vue.partition(":")
		nom, _, seconde = quoi.partition("@")
		if nom == "repos":
			pose = {}
		else:
			suite = mannequin.derouler(tous[nom][0], gestes.PAR_SECONDE)
			pose = min(suite, key=lambda image: abs(image[0] - float(seconde or 0.0)))[1]
		poser(squelette, homme, pose)
		fichier = "%s-%d.jpg" % (os.path.splitext(sortie)[0], len(cases))
		commun.photographier(fichier, float(angle or 0.0), (0.0, -1.0, hauteur_vue / 2 - 1.2), hauteur_vue, case[0], case[1], prises=10, plongee_deg=6.0)
		cases.append(Image.open(fichier).convert("RGB"))
		os.remove(fichier)
	colonnes = min(4, len(cases))
	lignes = (len(cases) + colonnes - 1) // colonnes
	tout = Image.new("RGB", (colonnes * case[0], lignes * case[1]))
	for i, c in enumerate(cases):
		tout.paste(c, ((i % colonnes) * case[0], (i // colonnes) * case[1]))
	tout.save(sortie, quality=88)
	commun.dire("planche", sortie)


if __name__ == "__main__":
	planche(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:])
